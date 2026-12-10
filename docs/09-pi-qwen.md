# 9. Qwen3.6 in Pi, compared with Apertus

Status: **done on 2026-11-27**.

Qwen3.6 35B-A3B (4-bit) is added to Pi as a second provider, next to Apertus. It then ran the same prompts as the Apertus tests: the `read` test from [03](03-serving-and-herdr.md#35-pi) and the two prompts of the [demo](07-demo.md).

## Setup

1. Start the server on port 8081 (8082 and 8083 are taken by Docker containers on this machine):

   ```sh
   HF_HUB_OFFLINE=1 ~/apertus/.venv/bin/mlx_lm.server \
     --model mlx-community/Qwen3.6-35B-A3B-4bit --host 127.0.0.1 --port 8081
   ```

   It uses about 21 GB, next to Apertus's 10 GB. It is started by hand; there is no login service for it.
2. [`pi/models.json`](../pi/models.json) has a second provider, `qwen-local`. It uses the same thinking switch as Apertus (`chat_template_kwargs.enable_thinking`), Qwen's recommended sampling for thinking mode (temperature 0.6, top_p 0.95, top_k 20), a context of 32,768 and at most 16,384 output tokens. Copy it to `~/.pi/agent/`. Apertus stays the default.
3. In Pi, `/model` switches between them, or start Pi with `--model qwen-local/mlx-community/Qwen3.6-35B-A3B-4bit`.

Tool calls worked without a patch: mlx-lm parses Qwen's tool-call format natively.

## Test

[`pitest/run.sh`](../pitest/run.sh) runs each prompt through `pi -p --mode json` on both models, thinking off and on (`--thinking medium`), three times each: 36 runs. [`pitest/summary.py`](../pitest/summary.py) reads the event streams. `notiz.txt` was recreated for this test, since the original was not kept.

| Prompt | Tools enabled |
|---|---|
| read: "Lies die Datei notiz.txt und sag mir, was der Hauptort ist." | `read` |
| chat: "Grüezi! Erkläre mir in zwei Sätzen, was das Matterhorn ist." | `web_search` |
| search: "Search the web: who developed the Apertus language model, and when was it first released?" | `web_search` |

## Results

Average time per run, in seconds, from Pi's start to its exit:

| Prompt | Apertus off | Apertus on | Qwen off | Qwen on |
|---|---:|---:|---:|---:|
| read | 3.2 | 2.9 | 1.0 | 2.1 |
| chat | 2.1 | 6.7 | 0.9 | 5.6 |
| search | 4.8 | 4.8 | 2.5 | 5.7 |

- **All answers were correct.** Every run named Bern from the file and found that the Swiss AI Initiative (EPFL, ETH Zurich, CSCS) released Apertus on 2 September 2025.
- **Qwen was faster and cleaner.** It used the tools only where needed, never searched for the Matterhorn, always answered in German when asked in German, and never leaked a tool call as text. Its search answers are longer and use Markdown lists.
- **Apertus with thinking on failed the chat prompt in all three runs.** It searched the web for a knowledge question, answered in English, and printed a second call in its native format (`<|tools_prefix|>[…]`) as text. This is the same weakness noted in [07-demo](07-demo.md#what-it-took-to-get-a-clean-take).
- **The three Apertus runs were byte-identical**, because of the fixed seed in mlx-vlm ([08](08-pelican.md#fixed-seed-in-mlx-vlm)). Pi does not send a seed, so each Apertus row is effectively one sample. Qwen's runs varied.

## Apertus does not think when tools are present

With thinking on, Apertus produced no reasoning in any Pi run, and its read and search answers were identical to thinking off. The cause is in its chat template: `enable_thinking` changes the prompt only when it is false. When true, the model decides for itself, and with tools in the request it goes straight to the tool call. A direct request with the same tool and `enable_thinking: true` reproduced this; the same request without tools does reason. So in Pi, "thinking on" for Apertus mostly means "the model may think", and in these tests it did not.

Qwen did reason with thinking on, before the tool call and before the answer, which is where its extra seconds go.

## Qwen4 35B-A3B in Pi (2026-12-10)

Qwen4 35B-A3B (4-bit, text only; setup in [08](08-pelican.md#follow-up-qwen4-35b-a3b)) is the third provider in [`pi/models.json`](../pi/models.json), `qwen4-local`, on port 8086:

```sh
~/apertus/.venv-qwen4/bin/mlx_lm.server --model mlx-community/Qwen4-35B-A3B-4bit-text \
  --host 127.0.0.1 --port 8086 --prompt-cache-size 1
pi --model qwen4-local/mlx-community/Qwen4-35B-A3B-4bit-text
```

- **Thinking levels:** Pi's level is passed to the chat template as `reasoning_effort`. Qwen4 knows low, high and xhigh, so Pi's minimal and low map to low, medium and high to high, xhigh to xhigh.
- **Sampling by level**, as the model card recommends: thinking off uses temperature 0.7, top_p 0.8, top_k 20, presence_penalty 1.5; thinking on uses 1.0, 0.95, top_k 20.
- **Preserved thinking works.** Qwen4 expects its earlier reasoning back in later turns. Pi replays it in the `reasoning` field of the assistant message, which Qwen4's chat template reads (checked with a logging proxy between Pi and the server).
- **Context** is set to 65,536 tokens with at most 16,384 output tokens. The server grows from 32 GB to 44 GB at about 90,000 tokens ([11](11-fhir-eval.md#qwen4-35b-a3b-2026-12-10)).

The same 18 runs as above (`ONLY=qwen4 pitest/run.sh`), with Apertus and Qwen3.6 stopped. Average seconds per run:

| Prompt | Qwen4 off | Qwen4 on | Qwen3.6 off | Qwen3.6 on |
|---|---:|---:|---:|---:|
| read | 1.4 | 2.0 | 1.0 | 2.1 |
| chat | 2.0 | 2.2 | 0.9 | 5.6 |
| search | 6.5 | 4.4 | 2.5 | 5.7 |

- **All 18 answers were correct**, in German where asked in German, with no tool call leaked as text.
- **One unnecessary tool call:** in one of the three chat runs with thinking off, Qwen4 searched the web for the Matterhorn. Qwen3.6 never did.
- **Qwen4 thinks briefly on easy prompts**: 40 to 90 characters of reasoning here, so thinking on costs under a second. Qwen3.6 took 5 to 6 seconds on chat and search with thinking on.
- **`pi -p` waits for standard input** when it is not a terminal. Started from another tool, it needs `</dev/null`, otherwise it hangs before sending the request.

## Not tested

- A longer coding task over many turns. These prompts only check tool round trips and language; the [tutorial](10-tutorial-pi-qwen.md) adds a short `write`, `bash` and `edit` session in a herdr pane.

## Decision: no forced reasoning for Apertus

Reasoning could be forced by ending the prompt with `<think>` when thinking is on (a small template patch; mlx-vlm already handles a prompt that ends with an open `<think>`). This was not pursued on 2026-11-27: Apertus is not built for coding, and in the [pelican test](08-pelican.md) thinking made it slower without making it better. Coding goes to Qwen; Apertus stays the general-purpose model with thinking off.
