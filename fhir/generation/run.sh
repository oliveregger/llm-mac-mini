#!/bin/zsh
# Flexpa LLM FHIR eval, generation suite, against the local Apertus (:8080), Qwen3.6 (:8081) and Qwen4 (:8086) servers.
#   ./run.sh              all 14 notes: zero-shot and multi-turn tool use, each model
#   MODELS="qwen4" ./run.sh   only these models (default: qwen apertus)
#   N=1 ./run.sh          only the first N notes (smoke test)
#   VALIDATOR_URL=...     HL7 validator API (POST /validate of the validator wrapper); default is the local
#                         matchbox 5.0.0 on 8095, which has it under /core/validate (ahdis/matchbox#702).
set -u
cd "$(dirname "$0")"
EVAL=${EVAL:-$HOME/apertus/llm-fhir-eval}
PF=${PF:-$HOME/apertus/promptfoo/node_modules/.bin/promptfoo}
export VALIDATOR_URL=${VALIDATOR_URL:-http://localhost:8095/matchboxv3/core/validate}
export REQUEST_TIMEOUT_MS=1800000 PROMPTFOO_DISABLE_TELEMETRY=1
OUT=results; mkdir -p $OUT; RES=$PWD/$OUT
FIRST=${N:+--filter-first-n $N}

MODELS=(${=MODELS:-qwen apertus})   # MODELS="qwen4" runs only Qwen4
typeset -A PORT=(apertus 8080 qwen 8081 qwen4 8086 muse 11434) FILTER=(apertus apertus qwen qwen3 qwen4 qwen4 muse muse)
for m in $MODELS; do lsof -tiTCP:$PORT[$m] -sTCP:LISTEN >/dev/null || { echo "no model server on $PORT[$m]"; exit 1; }; done
curl -s -m 600 -X POST $VALIDATOR_URL -H 'Content-Type: application/json' \
  -d '{"cliContext":{"sv":"4.0.1","ig":["hl7.fhir.us.core#4.0.0"]},"filesToValidate":[{"fileName":"p.json","fileContent":"{\"resourceType\":\"Patient\"}","fileType":"json"}]}' \
  | grep -q outcomes || { echo "no validator at $VALIDATOR_URL"; exit 1; }

cp validate-local.mjs validateFhirBundle-local.mjs providers-local-generation.yaml ChatCompletionsWithRecursiveToolCalls.mjs \
   config-zero-shot-bundle-local.yaml config-multi-turn-tool-use-local.js $EVAL/evals/generation/
cp ../config/ChatCompletionsContentOnly.mjs $EVAL/evals/   # provider for Muse (MODELS="muse")

run() {  # config provider-regex name
  echo "== $3 $(date +%T)"
  (cd $EVAL && mise exec node@22 -- $PF eval -c evals/generation/$1 --no-cache -j 1 $=FIRST \
     --filter-providers "$2" --no-progress-bar -o $RES/$3.json) > $OUT/$3.log 2>&1
  grep -E "Successes|Failures|Errors|Pass Rate|Duration" $OUT/$3.log | tr '\n' ' '; echo
}
for model in $MODELS; do
  run config-zero-shot-bundle-local.yaml $FILTER[$model] $model-zero-shot
  run config-multi-turn-tool-use-local.js $FILTER[$model] $model-tool-use
done
echo "== done $(date +%T)"
