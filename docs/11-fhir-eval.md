# 11. Flexpa LLM FHIR eval: Apertus and Qwen

Status: **done on 2026-11-27** (extraction), generation suite on 2026-12-01, Qwen4 added on 2026-12-10, Muse Glimmer 1.5 30B added on 2026-12-24.

[Flexpa's LLM FHIR eval](https://www.flexpa.com/eval) ([code](https://github.com/flexpa/llm-fhir-eval)) tests whether a model can answer questions from FHIR resources. This runs its v1 **extraction** suite against the two local models:

- Apertus 1.5 8B, 8-bit
- Qwen3.6 35B-A3B, 4-bit

## What was run

- **Cases:** 72 extraction cases. 62 use small FHIR resources (Patient, Condition, Observation, ExplanationOfBenefit, MedicationRequest). 10 use one large patient record of about 87,000–93,000 tokens.
- **Prompts:** Flexpa's two prompts:
  - *Specialist*: detailed rules, "return only the value".
  - *Minimalist*: one terse instruction.
- **Scoring:** pass/fail, one attempt each.
  - 43 cases compare the answer exactly.
  - 15 check that it contains given strings.
  - 14 are graded by GPT-4.1 ("factuality"), as on Flexpa's leaderboard.
- **Models:** thinking off, same sampling as in Pi.
  - Apertus: temperature 0.8, top_p 0.9.
  - Qwen: 0.7, 0.8, top_k 20, presence_penalty 1.5.
- **Context:** full context. Flexpa's own runs of open models used a 32k-token limit, which made the 10 large-record cases fail for them.
- **Generation suite:** run later, see [Qwen4](#qwen4-35b-a3b-2026-12-10) for the results and [below](#generation-suite-prepared) for the setup.
- **Not run:** v2 (its harness does not seem to be public).

## Results

| Model | Specialist | Minimalist | 62 small cases (Specialist) | 10 large-record cases (Specialist) |
|---|---:|---:|---:|---:|
| Qwen3.6 35B-A3B 4-bit | **63/72 (87.5%)** | 62/72 (86.1%) | 54 | 9 |
| Apertus 1.5 8B 8-bit | 55/72 (76.4%) | 52/72 (72.2%) | 51 | 4 |

For comparison, Flexpa's leaderboard (Nov 2026, Specialist / Minimalist):

| Model | Specialist | Minimalist |
|---|---:|---:|
| Claude Fable 5.2 | 100.0% | 41.7% |
| Claude Haiku 5.5 | 97.2% | 36.1% |
| GPT-6 Luna | 93.1% | 75.0% |
| Gemini 3.8 Flash | 88.9% | 47.2% |
| MedGemma-27B-text-it | 76.4% | 58.3% |
| II-Medical-8B-1706 | 70.8% | 25.0% |

The leaderboard numbers come from Flexpa's page and were not reproduced here.

- **Qwen3.6 lands between Gemini 3.8 Flash and MedGemma-27B.** It is also steady across both prompts. Most frontier models drop sharply with the Minimalist prompt, because they answer in full sentences and fail the exact-match checks.
- **Apertus ties MedGemma-27B on Specialist (76.4%), but gets there differently.**
  - Apertus wins 4 of the 10 large-record cases, which MedGemma could not attempt at 32k context.
  - MedGemma did better on the small cases: its 55 must all come from them, against 51 for Apertus.
- **Many Apertus misses are formatting, not reading errors:**
  - "Yes" instead of "True";
  - "7.0 × 10^3/uL" instead of "7.0 10^3/uL";
  - a narrow no-break space in "6.1 %";
  - an en dash in "180–200";
  - leaving out "Dr." and "Jr." from the full name.
- **Apertus's real failures are on the large record.** It gave a wrong first coverage date, a wrong age calculation, and listed the wrong screenings. Qwen got 9 of those 10 right.
- **Qwen's misses with the Minimalist prompt are mostly full sentences** ("The patient's date of birth is 1990-01-15."). It is wrong on content in only a few cases, e.g. it picked the wrong glucose value as the most recent.

The per-case answers are in [`fhir/results/summary.csv`](../fhir/results/summary.csv).

## Time and memory

| Model | Time for 72 cases | Server peak | Lowest system free memory |
|---|---:|---:|---:|
| Qwen3.6 | 13–15 min | 30.3 GB | 18% |
| Apertus | 27–28 min | 35.6 GB | 17% |

- Almost all the time goes into the 10 large-record cases. Reading about 90,000 tokens takes Qwen about 75 seconds and Apertus about 2.5 minutes.
- Apertus needs much more memory for long prompts, because every layer keeps a cache that grows with the prompt. Qwen's hybrid layers keep most of theirs at a fixed size.
- **The first attempt ran two requests at a time and pushed the Mac into 13 GB of swap.** Claude Code stopped it.
  - Apertus had reached 34 GB and the old Qwen server, with its 10 prompt caches, 26 GB.
  - That run also produced HTTP 404s from the Qwen server, which did not come back after a restart.
- **The working run used four safeguards:**
  - one request at a time;
  - Qwen restarted with `--prompt-cache-size 1`;
  - both servers restarted beforehand;
  - a guard in `run.sh` that stops the eval if free memory falls below 15%. It never triggered.

## Qwen4 35B-A3B (2026-12-10)

Qwen4 35B-A3B (`mlx-community/Qwen4-35B-A3B-4bit-text`, set up as in [08](08-pelican.md#follow-up-qwen4-35b-a3b)) ran both suites on port 8086 with thinking off and the same sampling as Qwen3.6. Apertus and Qwen3.6 were stopped. `MODELS=qwen4 fhir/run.sh` and `MODELS=qwen4 fhir/generation/run.sh` run only this model.

### Extraction

| Model | Specialist | Minimalist | 62 small (Specialist / Minimalist) | 10 large (Specialist / Minimalist) |
|---|---:|---:|---:|---:|
| Qwen4 35B-A3B 4-bit | **69/72 (95.8%)** | 25/72 (34.7%) | 60 / 18 | 9 / 7 |
| Qwen3.6 35B-A3B 4-bit | 63/72 (87.5%) | 62/72 (86.1%) | 54 / 54 | 9 / 8 |

- **With the Specialist prompt Qwen4 is the best local model**, between GPT-6 Luna (93.1%) and Claude Haiku 5.5 (97.2%) on Flexpa's leaderboard. Its three misses are two "most recent glucose value" cases and the age calculation on the large record.
- **With the Minimalist prompt it drops to 25/72**, like the frontier models on the leaderboard. It answers in Markdown sentences ("The patient's date of birth is **1990-01-15**…") and fails the exact-match checks; the content is mostly right. The 7 large-record passes are all cases graded for factuality. Qwen3.6 stays terse and keeps its score.
- **Time:** 1.5 min (Specialist) and 3 min (Minimalist) for the 62 small cases, about 11 min for the 10 large-record cases.
- **Memory:** the server grows from 32 GB to 44 GB on the ~90,000-token prompts. Free system memory fell to 14% during the second large-record run and the guard in `run.sh` stopped it; about 1.6 GB of swap was used. The 10 Minimalist large-record cases were rerun on a freshly started server (lowest free memory 16%). Restart the server between the two large-record runs.

### Generation (all three models, matchbox 5.0.0)

The Qwen3.6 and Apertus runs are from 2026-12-01.

| Model | Zero-shot | Multi-turn tool use |
|---|---:|---:|
| Qwen4 35B-A3B 4-bit | 2/14 | **4/14** |
| Qwen3.6 35B-A3B 4-bit | 1/14 | 1/14 |
| Apertus 1.5 8B 8-bit | 0/14 | 0/14 |

- **Qwen4 uses the validation tool**: one to three calls on 12 of the 14 notes. Qwen3.6 made no tool call on any note, so its tool-use run is effectively a second zero-shot run. Whether that is the model or our chat-completions tool loop was not checked.
- **Qwen4's remaining validation errors are mostly Bundle mechanics**: a `fullUrl` that is not absolute and references that do not resolve within the Bundle, then missing required elements and unknown codes.
- **Qwen3.6's errors are about half terminology** (unknown codes and wrong displays via tx.fhir.org), then missing required elements, invalid UUIDs and unrecognized properties. Wrong displays count as errors because of `displayIssuesAreWarnings: false`.
- **Apertus never returned a Bundle** (no `resourceType: Bundle`). With the tool it emitted 303 tool calls in one turn on every note and then answered in XML or broken JSON; that run took 1 h 6 min, the others 2 to 6 min.

## Muse Glimmer 1.5 30B (2026-12-24)

Meta's Muse Glimmer 1.5 30B (GGUF `UD-Q4_K_XL` from `unsloth/Muse-Glimmer-1.5-30B-GGUF`, 19 GB with the vision projector) ran both suites through Ollama 0.40.25 on port 11434. Apertus and Qwen4 were stopped.

- **Reasoning at the lowest level, not off.** Muse cannot switch reasoning off and Ollama rejects `reasoning_effort` for it. Its chat template reads the level from the system text, so the Ollama variant used here sets `Reasoning strength: 8.` (the default is 512). The other models ran with thinking off, so this is not a like-for-like comparison.
- **Context 131,072 tokens** in the same variant; the large record is about 76,000 tokens for Muse's tokenizer.

  ```sh
  ollama pull hf.co/unsloth/Muse-Glimmer-1.5-30B-GGUF:UD-Q4_K_XL
  printf 'FROM hf.co/unsloth/Muse-Glimmer-1.5-30B-GGUF:UD-Q4_K_XL\nPARAMETER num_ctx 131072\nSYSTEM "Reasoning strength: 8."\n' > Modelfile.eval
  ollama create muse-eval -f Modelfile.eval
  ```

- **Sampling:** temperature 1.0, top_p 0.95, top_k 64, as Meta recommends. `top_k` is sent in the request; whether Ollama's OpenAI endpoint applies it was not checked.
- **A provider of our own:** promptfoo 0.113.3's `openai:chat` provider returns `message.reasoning` instead of the answer whenever that field is set, so correct answers failed. [`fhir/config/ChatCompletionsContentOnly.mjs`](../fhir/config/ChatCompletionsContentOnly.mjs) returns only `message.content`; the run scripts copy it to `evals/` in the clone.
- **Ollama 0.40.16 could not load the model** ("unknown pre-tokenizer type: 'inkling2'"); 0.40.25 does.

### Extraction

| Model | Specialist | Minimalist | 62 small (Specialist / Minimalist) | 10 large (Specialist / Minimalist) |
|---|---:|---:|---:|---:|
| Muse Glimmer 1.5 30B Q4 | **69/72 (95.8%)** | **69/72 (95.8%)** | 60 / 59 | 9 / 10 |
| Qwen4 35B-A3B 4-bit | **69/72 (95.8%)** | 25/72 (34.7%) | 60 / 18 | 9 / 7 |
| Qwen3.6 35B-A3B 4-bit | 63/72 (87.5%) | 62/72 (86.1%) | 54 / 54 | 9 / 8 |
| Apertus 1.5 8B 8-bit | 55/72 (76.4%) | 52/72 (72.2%) | 51 / 47 | 4 / 5 |

- **Muse ties Qwen4 with the Specialist prompt and keeps its score with the Minimalist prompt**, where Qwen4 drops to 25. It stays terse without being told to.
- **Specialist misses:** a diastolic value written differently from the expected "82 mmHg", the claim reconciliation equation, and two condition durations on the large record.
- **Minimalist misses:** "Yes" instead of "true", a sentence instead of "N/A" for a missing severity, and one list of severities.
- **Time:** about 8 min for the 62 small cases with either prompt (7.6 s per case), 7.5 min (Specialist) and 11.5 min (Minimalist) for the 10 large-record cases.
- **Memory was not sampled** for this run. Before it started, with the model loaded at 131,072 context and the MLX servers stopped, free system memory was 61%. No run was stopped and there were no errors.

### Generation

| Model | Zero-shot | Multi-turn tool use |
|---|---:|---:|
| Muse Glimmer 1.5 30B Q4 | 2/14 | **9/14** |
| Qwen4 35B-A3B 4-bit | 2/14 | 4/14 |
| Qwen3.6 35B-A3B 4-bit | 1/14 | 1/14 |
| Apertus 1.5 8B 8-bit | 0/14 | 0/14 |

- **Muse uses the validation tool on every note**: 1 to 7 calls, 48 in total, and 9 Bundles end up valid and complete.
- **The 5 tool-use failures:** four Bundles lack a resource or value the note asks for, one answer is invalid JSON.
- **Zero-shot:** 5 of the 12 failures are answers the validator assertion could not parse, each with one closing brace too many after the Patient resource. The others are validator errors: unknown codes and wrong displays, missing required elements in the blood pressure profile, unrecognized properties, and a `fullUrl` that is not absolute.
- **Time:** 11 min for zero-shot, 41 min for tool use (about 3 min per note, up to 7 min).

The results are from one run at temperature 1.0, so a rerun can differ by a case or two.

## Cost

The GPT-4.1 grader read about 2.3 million tokens, roughly USD 4.60. That is more than expected: the factuality check sends the whole prompt, including the large patient record, to the grader.

## How to run it again

1. Clone the eval next to the project. It is kept out of this repo because it states no licence.

   ```sh
   git clone https://github.com/flexpa/llm-fhir-eval ~/apertus/llm-fhir-eval
   cd ~/apertus/llm-fhir-eval && git checkout 6d8d63d
   cp .env.template .env      # then set OPENAI_API_KEY for the grader
   ```

2. Install promptfoo 0.113.3 (the version the eval pins) under Node 22. It does not build under Node 26, and the repo's own Yarn setup did not install cleanly.

   ```sh
   mkdir -p ~/apertus/promptfoo && cd ~/apertus/promptfoo
   mise exec node@22 -- npm install promptfoo@0.113.3
   ```

3. Make sure Apertus (8080) and Qwen (8081, preferably with `--prompt-cache-size 1`) are running, then:

   ```sh
   ~/apertus-mac-mini/fhir/run.sh
   python3 ~/apertus-mac-mini/fhir/summarize.py
   ```

For Muse: create the `muse-eval` variant as shown [above](#muse-glimmer-15-30b-2026-12-24), stop the MLX servers, then `MODELS=muse fhir/run.sh` and `MODELS=muse fhir/generation/run.sh`. The run of 2026-12-24 called promptfoo directly with the same configs and options, before `muse` was added to the two scripts; the scripts themselves have not been run for Muse yet.

Both run scripts copy our files into the clone before they start, so nothing has to be copied by hand: `fhir/run.sh` puts the configs from `fhir/config/` into `evals/extraction/` and the Muse provider into `evals/`, `fhir/generation/run.sh` puts its files into `evals/generation/`. They show up as untracked files in the clone.

`fhir/config/` holds our providers file and the configs: `-local` runs all cases, `-local-small` the 62 small ones, `-local-large` the 10 large-record ones. The raw `results/*.json` and `*.log` files contain Flexpa's test data and are not committed.

## Generation suite (prepared)

The generation suite gives the model 14 clinical notes and asks for a FHIR R4 Bundle. Each answer must be JSON, a Bundle, have no `meta`, pass the HL7 validator with no errors against FHIR 4.0.1 and US Core 4.0.0, and contain the facts of the note. It comes in two variants: *zero-shot*, and *multi-turn tool use*, where the model can call a `validate_fhir_bundle` tool up to 10 rounds to fix its errors.

Flexpa's code calls a local [validator wrapper](https://github.com/hapifhir/org.hl7.fhir.validator-wrapper) at `POST http://localhost:8082/validate`. Matchbox 5.0.0 (released 2026-11-30) has the same API at `POST [server]/core/validate` ([ahdis/matchbox#702](https://github.com/ahdis/matchbox/issues/702), [reference](https://github.com/ahdis/matchbox/blob/v5.0.0/docs/reference/core-api.md)), so the eval talks to matchbox directly. Only the address differs from Flexpa's code. [`fhir/generation/`](../fhir/generation/) holds:

| File | Purpose |
|---|---|
| `validate-local.mjs`, `validateFhirBundle-local.mjs` | Flexpa's assertion and tool callback with the URL taken from `VALIDATOR_URL` (default: matchbox on 8095; 8082 is taken by Docker here). The request body is unchanged. |
| `ChatCompletionsWithRecursiveToolCalls.mjs` | Tool loop over the chat-completions API. Flexpa's tool-use providers need OpenAI's Responses API or Anthropic's, which the local servers do not have. |
| `config-zero-shot-bundle-local.yaml`, `config-multi-turn-tool-use-local.js`, `providers-local-generation.yaml` | Flexpa's configs with the local models, same sampling as extraction, `max_tokens` 8192. Code fences are stripped, as Flexpa does for its Claude 4 models. |
| `run.sh` | Checks the model servers and the validator, copies the files into the clone and runs both variants for both models. `N=1 ./run.sh` runs one note. |

Matchbox 5.0.0 runs natively from the jar (Java 21) on port 8095. The jar comes from the release's Docker image:

```sh
mkdir -p ~/apertus/matchbox && cd ~/apertus/matchbox
id=$(docker create ghcr.io/ahdis/matchbox:v5.0.0) && docker cp $id:/matchbox.jar matchbox.jar && docker rm $id
```

`~/apertus/matchbox/application.yaml`:

```yaml
server:
  port: 8095
  servlet:
    context-path: /matchboxv3
hapi:
  fhir:
    implementationguides:
      uscore:
        name: hl7.fhir.us.core
        version: 4.0.0
matchbox:
  fhir:
    context:
      fhirVersion: 4.0.1
      txServer: http://tx.fhir.org
      onlyOneEngine: false
      displayIssuesAreWarnings: false
```

- `displayIssuesAreWarnings: false` makes a wrong display an error, as in the HL7 validator. Matchbox's default is a warning, and `/core/validate` takes every parameter the request does not send from the server configuration.
- Matchbox still checks the references within a Bundle itself (`disableDefaultResourceFetcher`, default `true`), which differs from the HL7 validator.

```sh
cd ~/apertus/matchbox && java -Xmx4g -Dspring.config.additional-location=optional:file:./application.yaml -jar matchbox.jar
~/apertus-mac-mini/fhir/generation/run.sh
```

Matchbox starts in about 7 seconds. The first validation builds the engine for US Core 4.0.0; all later requests with the same IGs share it.

A one-note smoke test on 2026-12-01 ran all four combinations against matchbox 5.0.0 without errors in the harness. The validator was called for every answer and for each tool call. Until 2026-11-30 the same test ran through a small shim that translated the wrapper API to `$validate` on 5.0.0-rc5; it is no longer needed and was removed.

Notes from the one-note smoke tests (2026-11-28 and 2026-12-01; Marie Curie, name and birth date):

- Qwen's Bundles were valid, but it tends to write the name as `name.text` instead of `given`/`family` and then fails the content check: with the tool on both days (without calling it), zero-shot on the second day only.
- Apertus zero-shot returned an `entry` list without `resourceType: Bundle`. With the tool it emitted 303 tool calls in one turn and then answered in XML.
- Flexpa's assertion counts only `ERROR` issues, so a `FATAL` (matchbox: "The resource type could not be determined, set the parameter 'profiles'") passes the validator check. The other assertions still catch such output. This is the eval's behaviour against the real wrapper as well.
