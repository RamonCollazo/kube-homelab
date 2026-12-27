#!/usr/bin/env python3
"""Single-port front for the local speech servers.

POST /v1/audio/speech        -> TTS server, with `language` set to en or es when the client sent none
everything else              -> STT server, passed through unchanged

Both upstreams check the bearer key themselves; this proxy only forwards it.
"""
import http.client
import json
import os
import re
import shutil
import signal
import subprocess
import sys
from urllib.parse import urlsplit
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LISTEN = (os.environ.get("PROXY_HOST", "0.0.0.0"), int(os.environ.get("PROXY_PORT", "8081")))
STT = (os.environ.get("STT_HOST", "127.0.0.1"), int(os.environ.get("STT_PORT", "8082")))
TTS = (os.environ.get("TTS_HOST", "127.0.0.1"), int(os.environ.get("TTS_PORT", "8084")))
TIMEOUT = 120
HOP = {"content-length", "connection", "keep-alive", "transfer-encoding", "te", "trailer", "upgrade", "proxy-connection", "host"}

ES_WORDS = set("""
el la los las un una unos unas de del al que y o pero porque como para por con sin sobre entre
es son está están estoy estás fue era ser estar hay tiene tengo tienes hace hizo ya muy más menos
también todo todos nada algo esto eso este esta estos estas aquí allí cuando donde qué cómo cuál
quién sí no lo le les se mi mis tu tus su sus nuestro nuestra yo tú él ella nosotros ustedes
listo hola gracias bueno buenos días noches tarde mañana hoy ayer ahora después antes
""".split())
EN_WORDS = set("""
the a an of and or but because as for by with without about between is are was were be been
being am has have had do does did will would can could should this that these those here there
when where what how which who yes no it its i you he she we they my your his her our their
done ready hello thanks good morning night today yesterday now after before to in on at from
hey hi so just say again please like know think get go all not one some if then than also only very
really okay ok sure sound new same old call voice let us me any into over up out
""".split())
WORD = re.compile(r"[a-záéíóúüñ]+", re.IGNORECASE)


def language_scores(text: str) -> tuple:
    raw = WORD.findall(text)
    words = [w.lower() for w in raw]
    es = sum(w in ES_WORDS for w in words) + 2 * len(re.findall(r"[ñ¿¡]", text))
    es += sum(1 for w in raw if w[0].islower() and re.search(r"[áéíóú]", w))
    en = sum(w in EN_WORDS for w in words) + len(re.findall(r"\b\w+'(s|re|ll|ve|d|m|t)\b", text.lower()))
    return es, en


def detect_language(text: str) -> str:
    es, en = language_scores(text)
    return "es" if es > en else "en"


PCM_RATE = 44100
FFMPEG = shutil.which("ffmpeg")
ENCODE = {
    "pcm": ([], "audio/pcm"),
    "wav": (["-f", "wav"], "audio/wav"),
    "mp3": (["-c:a", "libmp3lame", "-b:a", "128k", "-f", "mp3"], "audio/mpeg"),
    "opus": (["-c:a", "libopus", "-b:a", "48k", "-f", "ogg"], "audio/ogg"),
    "aac": (["-c:a", "aac", "-b:a", "128k", "-f", "adts"], "audio/aac"),
}
SENTENCE = re.compile(r"(?<=[.!?…])\s+")
CLAUSE = re.compile(r"(?<=[,;:])\s+")


def language_groups(text: str) -> list:
    """Consecutive clauses grouped by language, e.g. [("en", "Hi. Done,"), ("es", "¿qué tal?")]."""
    groups = []
    for sentence in (c.strip() for s in SENTENCE.split(text) for c in CLAUSE.split(s)):
        if not sentence:
            continue
        es, en = language_scores(sentence)
        lang = groups[-1][0] if groups and es == en else ("es" if es > en else "en")
        if groups and groups[-1][0] == lang:
            groups[-1] = (lang, groups[-1][1] + " " + sentence)
        else:
            groups.append((lang, sentence))
    return groups


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def _forward(self, upstream, body):
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP}
        headers["Content-Length"] = str(len(body))
        conn = http.client.HTTPConnection(*upstream, timeout=TIMEOUT)
        try:
            conn.request(self.command, self.path, body=body, headers=headers)
            resp = conn.getresponse()
            data = resp.read()
        except OSError as exc:
            msg = json.dumps({"error": f"upstream unavailable: {exc.__class__.__name__}"}).encode()
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            self.wfile.write(msg)
            return
        finally:
            conn.close()
        self.send_response(resp.status)
        for k, v in resp.getheaders():
            if k.lower() not in HOP and k.lower() != "content-length":
                self.send_header(k, v)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length) if length else b""

    def _send(self, status, ctype, data):
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _synth_pcm(self, req, text, lang):
        part = dict(req, input=text, language=lang, response_format="pcm", stream=False)
        body = json.dumps(part).encode()
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP}
        headers["Content-Length"] = str(len(body))
        conn = http.client.HTTPConnection(*TTS, timeout=TIMEOUT)
        try:
            conn.request("POST", "/v1/audio/speech", body=body, headers=headers)
            resp = conn.getresponse()
            return resp.status, resp.getheader("Content-Type", "application/json"), resp.read()
        finally:
            conn.close()

    def _mixed_speech(self, req, groups):
        fmt = str(req.get("response_format") or "mp3").lower()
        if fmt not in ENCODE or (fmt != "pcm" and not FFMPEG):
            return False
        pcm = bytearray()
        for lang, text in groups:
            status, ctype, data = self._synth_pcm(req, text, lang)
            if status != 200:
                self._send(status, ctype, data)
                return True
            pcm += data + b"\x00\x00" * int(PCM_RATE * 0.15)
        if fmt == "pcm":
            self._send(200, "audio/pcm", bytes(pcm))
            return True
        args, ctype = ENCODE[fmt]
        out = subprocess.run([FFMPEG, "-loglevel", "error", "-f", "s16le", "-ar", str(PCM_RATE), "-ac", "1",
                              "-i", "pipe:0", *args, "pipe:1"], input=bytes(pcm), capture_output=True, timeout=TIMEOUT)
        if out.returncode != 0 or not out.stdout:
            return False
        self._send(200, ctype, out.stdout)
        return True

    def _handle(self):
        body = self._body()
        path = re.sub(r"/+", "/", urlsplit(self.path).path).rstrip("/")
        if self.command == "POST" and path.endswith("/v1/audio/speech"):
            try:
                req = json.loads(body or b"{}")
                if isinstance(req, dict) and not (req.get("language") or req.get("target_lang")):
                    fixed = req.pop("lang_code", None)
                    text = str(req.get("input", ""))
                    groups = [] if fixed or req.get("stream") else language_groups(text)
                    if len(groups) > 1 and self._mixed_speech(req, groups):
                        return
                    req["language"] = fixed or detect_language(text)
                    body = json.dumps(req).encode()
            except ValueError:
                pass
            self._forward(TTS, body)
        else:
            self._forward(STT, body)

    do_GET = do_POST = do_PUT = do_DELETE = _handle


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    ThreadingHTTPServer(LISTEN, Handler).serve_forever()
