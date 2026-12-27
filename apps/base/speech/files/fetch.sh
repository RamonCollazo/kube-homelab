#!/bin/sh
set -eu
cd /models
get() {
  url=$1 file=$2 sum=$3
  if [ -f "$file" ] && echo "$sum  $file" | sha256sum -c >/dev/null 2>&1; then
    return
  fi
  curl -fsSL --retry 3 -o "$file.part" "$url"
  echo "$sum  $file.part" | sha256sum -c >/dev/null
  mv "$file.part" "$file"
}
get https://github.com/CrispStrobe/CrispASR/releases/download/v0.8.61/crispasr-linux-x86_64-cuda.tar.gz \
  crispasr-0.8.61-cuda.tar.gz 52f59ba938dffcf8283b050ab70e3c8825115ea0836395adce8754d528bb050d
get https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/resolve/main/cohere-transcribe-2-nano-q8_0.gguf \
  cohere-transcribe-2-nano-q8_0.gguf 190d17c4cc5eb57cea55d4b8dae41ec1c033c6f7e8a7bd1efcd526d0cc4e9037
get https://huggingface.co/cstr/supertonic-3-GGUF/resolve/main/supertonic3-f16.gguf \
  supertonic3-f16.gguf 46d3fed1cfd60bd631cdd9f618426c5c072f92b8fed3b0c3fdedf6e43869ceff
rm -rf crispasr
mkdir crispasr
tar xzf crispasr-0.8.61-cuda.tar.gz -C crispasr --strip-components=1
