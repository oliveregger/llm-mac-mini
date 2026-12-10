#!/bin/zsh
# Pelican test on Qwen4 35B-A3B (4-bit, text only) on $PORT (default 8086).
# Needs mlx-lm with Qwen4 support (ml-explore/mlx-lm#2140, not yet released), installed in its own venv:
#   uv venv --python 3.12 ~/apertus/.venv-qwen4
#   uv pip install --python ~/apertus/.venv-qwen4/bin/python \
#     "mlx-lm @ git+https://github.com/ml-explore/mlx-lm.git@7b35ab57159442082a64f0a8282ea61b4940cd17"
# The model needs about 32 GB: stop the Qwen3.6 server on 8081 first.
# Server memory is sampled into <out>-memory.csv (see memwatch.sh).
set -u
cd "$(dirname "$0")"
VENV=${VENV:-$HOME/apertus/.venv-qwen4}
MODEL=mlx-community/Qwen4-35B-A3B-4bit-text
OUT=${OUT:-results-qwen4-35b-a3b}
LEVELS=${LEVELS:-off,low,high,xhigh}
PORT=${PORT:-8086}
LOG=${LOG_DIR:-/tmp}/qwen4-server.log

if lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null; then
  echo "port $PORT is already in use; set PORT to a free one"; exit 1
fi
echo "== starting $MODEL"
$VENV/bin/mlx_lm.server --model $MODEL --port $PORT --host 127.0.0.1 --prompt-cache-size 1 > "$LOG" 2>&1 &
pid=$!
INTERVAL=${INTERVAL:-5} ./memwatch.sh $pid "$OUT-memory.csv" &
until grep -q "Starting httpd" "$LOG"; do
  kill -0 $pid 2>/dev/null || { echo "server exited:"; tail -5 "$LOG"; exit 1; }
  sleep 2
done
$VENV/bin/python run.py --profile qwen4 --max-tokens ${MAX_TOKENS:-32768} --out "$OUT" --levels "$LEVELS" \
  --runs ${RUNS:-3} --url http://127.0.0.1:$PORT/v1/chat/completions --model $MODEL
echo "== exit $?"
kill $pid; wait $pid 2>/dev/null
~/apertus/.venv/bin/python render.py "$OUT" | grep -c "rendered': True" | sed "s/^/rendered: /"
