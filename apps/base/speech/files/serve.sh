#!/bin/bash
set -u
bin=/models/crispasr
export LD_LIBRARY_PATH=$bin
trap 'kill $(jobs -p) 2>/dev/null; exit 0' TERM INT
"$bin/crispasr" --server -m /models/cohere-transcribe-2-nano-q8_0.gguf \
  --host 127.0.0.1 --port 8082 -t 2 &
"$bin/crispasr" --server --backend supertonic -m /models/supertonic3-f16.gguf --voice F2 -l en \
  --host 127.0.0.1 --port 8084 -t 2 &
wait -n
exit 1
