#!/bin/zsh
# Flexpa LLM FHIR eval (v1 extraction) against the local Apertus (:8080), Qwen3.6 (:8081) and Qwen4 (:8086) servers.
#   MODELS="qwen4" ./run.sh   only these models (default: qwen apertus)
#   MODELS="muse" ./run.sh    Muse Glimmer 1.5 through Ollama (:11434, variant muse-eval, see docs/11-fhir-eval.md)
# Copies config/ into the clone first: the configs to evals/extraction/, the Muse provider to evals/.
#   ./run.sh            needs the clone in $EVAL (see docs/11-fhir-eval.md) with OPENAI_API_KEY in its .env
# One model and one request at a time. Small cases first, then the 10 large-record cases.
# Server memory is sampled into results/<server>-memory.csv. If system free memory falls below
# $MIN_FREE % the running eval is stopped, so a long prompt cannot push the Mac into heavy swapping.
set -u
cd "$(dirname "$0")"
EVAL=${EVAL:-$HOME/apertus/llm-fhir-eval}
PF=${PF:-$HOME/apertus/promptfoo/node_modules/.bin/promptfoo}
MIN_FREE=${MIN_FREE:-15}
OUT=results; mkdir -p $OUT; RES=$PWD/$OUT
export REQUEST_TIMEOUT_MS=1800000 PROMPTFOO_DISABLE_TELEMETRY=1

MODELS=(${=MODELS:-qwen apertus})   # MODELS="qwen4" runs only Qwen4
typeset -A PORT=(apertus 8080 qwen 8081 qwen4 8086 muse 11434) FILTER=(apertus apertus qwen qwen3 qwen4 qwen4 muse muse)
for m in $MODELS; do
  p=$PORT[$m]
  pid=$(lsof -tiTCP:$p -sTCP:LISTEN) || { echo "no server on $p"; exit 1; }
  if [[ $m == muse ]]; then  # Ollama runs the model in a child process: load it, then watch that one
    curl -sf http://127.0.0.1:$p/api/generate -d '{"model":"muse-eval","keep_alive":"3h"}' >/dev/null || { echo "could not load muse-eval"; exit 1; }
    sleep 2; pid=$(pgrep -n -f "llama-server --model")
  fi
  INTERVAL=5 ../pelican/memwatch.sh $pid $OUT/server-$p-memory.csv &
done

[[ -d $EVAL/evals/extraction ]] || { echo "no eval clone in $EVAL"; exit 1; }
cp config/*.yaml $EVAL/evals/extraction/
cp config/ChatCompletionsContentOnly.mjs $EVAL/evals/

run() {  # config provider-regex name
  echo "== $3 $(date +%T)"
  (cd $EVAL && mise exec node@22 -- $PF eval -c evals/extraction/$1.yaml --no-cache -j 1 \
     --filter-providers "$2" --no-progress-bar -o $RES/$3.json) > $OUT/$3.log 2>&1 &
  local pid=$!
  while kill -0 $pid 2>/dev/null; do
    free=$(memory_pressure -Q | sed -n 's/.*percentage: \([0-9]*\)%.*/\1/p')
    if (( free < MIN_FREE )); then
      echo "   free memory $free% < $MIN_FREE%: stopping $3"; pkill -f "promptfoo eval -c evals/extraction/$1"; break
    fi
    sleep 5
  done
  wait $pid 2>/dev/null
  grep -E "Successes|Failures|Errors|Pass Rate|Duration" $OUT/$3.log | tr '\n' ' '; echo
}

for model in $MODELS; do
  for prompt in specialist minimalist; do
    run config-$prompt-local-small $FILTER[$model] $model-$prompt-small
  done
done
for model in $MODELS; do
  for prompt in specialist minimalist; do
    run config-$prompt-local-large $FILTER[$model] $model-$prompt-large
  done
done
echo "== done $(date +%T)"
