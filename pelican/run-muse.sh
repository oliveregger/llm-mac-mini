#!/bin/zsh
# Pelican test on Muse Glimmer 1.5 30B (GGUF UD-Q4_K_XL from unsloth) through Ollama on port 11434.
# Needs Ollama 0.40.25 or newer (0.40.16 fails with "unknown pre-tokenizer type: 'inkling2'") and the model:
#   ollama pull hf.co/unsloth/Muse-Glimmer-1.5-30B-GGUF:UD-Q4_K_XL
# Muse does not fit next to Qwen4 in 64 GB: stop the MLX servers first.
# Reasoning cannot be switched off; the levels are "Reasoning strength: 8/32/256/512." in the system text
# (see run.py --profile muse). Memory of the Ollama runner is sampled into <out>-memory.csv (see memwatch.sh).
set -u
cd "$(dirname "$0")"
BASE=hf.co/unsloth/Muse-Glimmer-1.5-30B-GGUF:UD-Q4_K_XL
MODEL=muse-pelican
OUT=${OUT:-results-muse-glimmer-30b}
LEVELS=${LEVELS:-low,medium,high,xhigh}
MAX_TOKENS=${MAX_TOKENS:-32768}
API=http://127.0.0.1:11434

# Same weights with a context that holds the prompt plus the token limit; top_k is set here because
# Ollama's OpenAI endpoint may not take it per request.
mf=$(mktemp)
printf 'FROM %s\nPARAMETER num_ctx %d\nPARAMETER top_k 64\n' $BASE $((MAX_TOKENS + 4096)) > $mf
ollama create $MODEL -f $mf >/dev/null 2>&1 || { echo "ollama create failed"; exit 1; }
echo "== loading $MODEL"
curl -sf $API/api/generate -d "{\"model\":\"$MODEL\",\"keep_alive\":\"2h\"}" >/dev/null || { echo "could not load $MODEL"; exit 1; }
sleep 2; pid=$(pgrep -n -f "llama-server --model")   # the process Ollama runs the model in
[[ -n "$pid" ]] && INTERVAL=${INTERVAL:-5} ./memwatch.sh $pid "$OUT-memory.csv" &
python3 run.py --profile muse --max-tokens $MAX_TOKENS --out "$OUT" --levels "$LEVELS" \
  --runs ${RUNS:-3} --url $API/v1/chat/completions --model $MODEL
echo "== exit $?"
ollama stop $MODEL
~/apertus/.venv/bin/python render.py "$OUT" | grep -c "rendered': True" | sed "s/^/rendered: /"
