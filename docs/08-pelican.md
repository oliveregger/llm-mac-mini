# 08 Pelican on a bicycle

Status: **done on 2026-11-26**, including follow-ups with temperature 0.2, Qwen3 8B, and the larger Qwen3.6 35B-A3B and Qwen3.8 27B with memory measurements. Qwen4 35B-A3B added on 2026-12-10, Muse Glimmer 1.5 30B on 2026-12-25. Gallery: [pelican/gallery.html](../pelican/gallery.html).

Simon Willison's informal test: `Generate an SVG of a pelican riding a bicycle`. Nine runs against the local server, three per thinking level, temperature 0.8, top_p 0.9, seeds 1001 to 1003.

Apertus has only an on/off thinking switch (`chat_template_kwargs.enable_thinking`), with no effort or budget setting, so the three levels are:

| Level | Setting | Avg time | Avg tokens | Valid SVG |
|---|---|---:|---:|---:|
| off | thinking off | 24 s | 780 | 2 of 3 |
| on | thinking on | 116 s | 3,677 | 1 of 3 |
| deep | thinking on + system prompt asking to plan parts and coordinates first | 163 s | 5,069 | 0 of 3 |

## Findings

- No run drew a recognisable pelican riding a bicycle. Thinking costs 4 to 7 times the tokens and does not improve the picture.
- The SVG follows the reasoning: every coordinate in the final SVG also appears in the plan. The plan itself is spatially wrong. In `deep-1` the head goes "above" the body at a larger y, which in SVG is lower, and the handlebars end up below the wheel hubs.
- More thinking gave more invalid XML. The recurring error is `<line x= y= x= y=>` instead of `x1 y1 x2 y2`; runs also leave quotes unclosed and omit fill and stroke colours. `render.py` repairs the XML the way a browser would (first attribute wins) so it can be rendered.
- Speed was 31 to 33 tokens/s at every level.
- A custom system prompt replaces the built-in "You are Apertus 1.5 Omni…" prompt instead of being added to it.

## Follow-up: lower temperature and Qwen3 8B

To separate the causes, the same nine prompts were run twice more (2026-11-25):

- **Apertus at temperature 0.2**, to test whether sampling noise causes the bad syntax.
- **Qwen3 8B** (`mlx-community/Qwen3-8B-8bit`, same size and quantization) via `mlx_lm.server` on port 8081, at Qwen's recommended temperature 0.6 and top_p 0.95, to test whether the problem is Apertus or 8B models in general.

| Experiment | Level | Avg time | Avg tokens | SVG produced | Valid SVG |
|---|---|---:|---:|---:|---:|
| Apertus, t=0.8 | off | 24 s | 780 | 3 of 3 | 2 of 3 |
| Apertus, t=0.8 | on | 116 s | 3,677 | 3 of 3 | 1 of 3 |
| Apertus, t=0.8 | deep | 163 s | 5,069 | 3 of 3 | 0 of 3 |
| Apertus, t=0.2 | off | 17 s | 570 | 1 of 3 | 0 of 3 |
| Apertus, t=0.2 | on | 175 s | 5,423 | 2 of 3 | 0 of 3 |
| Apertus, t=0.2 | deep | 219 s | 6,803 | 1 of 3 | 0 of 3 |
| Qwen3 8B, t=0.6 | off | 27 s | 859 | 3 of 3 | 3 of 3 |
| Qwen3 8B, t=0.6 | on | 57 s | 1,807 | 3 of 3 | 3 of 3 |
| Qwen3 8B, t=0.6 | deep | 91 s | 2,807 | 3 of 3 | 3 of 3 |

- **Lower temperature made Apertus worse.** Two answers without thinking said SVG cannot be created in a text interface and gave drawing instructions instead. Three thinking runs looped (for example, one `<rect>` row after another) until the 8,192-token limit. None of the four SVGs produced was valid. Sampling noise is not the cause.
- **Qwen3 8B is clearly better at the same size and speed.** All 9 answers are valid, coloured SVG, and several put a bird-like figure on the bike. It still does not draw a convincing pelican. It thinks for about half as many tokens as Apertus.
- **Conclusion:** the main gap is Apertus itself, mainly SVG and code knowledge, not the 8B size, the quantization or the sampling settings. Spatial layout is hard for both 8B models.

## Follow-up: larger Qwen models

Tested 2026-11-26 with the two largest Qwen models that fit in 64 GB, both served with `mlx_lm.server` on port 8081 by [`pelican/run-qwen-big.sh`](../pelican/run-qwen-big.sh). Sampling follows the Qwen model cards: thinking runs temperature 0.6, top_p 0.95, top_k 20; non-thinking runs 0.7, 0.8, top_k 20, presence_penalty 1.5. Token limit 16,384.

Qwen3.8's chat template has `reasoning_effort` (`low`, `medium`, `xhigh`, default `xhigh`), passed in `chat_template_kwargs`. Its levels are therefore off, low, medium and xhigh rather than on and deep.

| Model | Level | Avg time | Avg tokens | Valid SVG | Tokens/s |
|---|---|---:|---:|---:|---:|
| Qwen3.6 35B-A3B 4-bit | off | 19 s | 1,647 | 3 of 3 | 86 |
| Qwen3.6 35B-A3B 4-bit | on | 41 s | 3,605 | 3 of 3 | 88 |
| Qwen3.6 35B-A3B 4-bit | deep | 117 s | 9,967 | 3 of 3 | 85 |
| Qwen3.8 27B 8-bit | off | 304 s | 2,935 | 3 of 3 | 9.6 |
| Qwen3.8 27B 8-bit | low | 366 s | 3,540 | 3 of 3 | 9.7 |
| Qwen3.8 27B 8-bit | medium | 376 s | 3,641 | 3 of 3 | 9.7 |
| Qwen3.8 27B 8-bit | xhigh | 1,719 s | 16,384 | 0 of 3 | 9.5 |

- **Both draw a pelican riding a bicycle** in every finished run: a pelican with its beak pouch on a diamond-frame bike, legs to the pedals, often wings on the handlebars, plus sky, sun and road.
- **Qwen3.6 35B-A3B is the practical choice.** It has 3B active parameters per token, so it runs at about 85 tokens/s, more than twice as fast as the 8B models, and needs about 20 GB.
- **Qwen3.8 27B draws slightly cleaner pelicans** and medium effort gives the best poses, but at 9.5 tokens/s one drawing takes 5 to 6 minutes.
- **Qwen3.8 at xhigh ran out of tokens** in all three runs after about 29 minutes. Its reasoning was productive rather than looping (it checked, for example, whether the body hides the saddle by comparing y values), but it never reached the SVG. xhigh needs a much larger limit for this task.

### Memory

Measured with [`pelican/memwatch.sh`](../pelican/memwatch.sh), which samples the server's `footprint` (including MLX's GPU buffers), its RSS and the system free-memory percentage every 2 to 5 seconds. The Apertus server stayed loaded alongside at a steady 10 GB.

| Model | Loaded | Peak, one run | Peak, whole batch |
|---|---:|---:|---:|
| Qwen3.6 35B-A3B 4-bit | 20.2 GB | 20.7 GB at 11.5k tokens | not measured (rerun of 2 runs only) |
| Qwen3.8 27B 8-bit | 29.4 GB | about 31.6 GB at 16k tokens (load plus 2.2 GB growth) | 37.1 GB after 12 runs |

- Within one run, memory grows with length: about 0.4 GB for 3,500 tokens and 2.2 GB for 16,384 tokens on Qwen3.8. In both models three of every four layers use linear attention, which keeps a fixed-size state instead of a growing cache, so the cache stays small.
- The batch peak is higher because `mlx_lm.server` keeps the caches of the last 10 conversations by default (`--prompt-cache-size 10`). Set `--prompt-cache-size` or `--prompt-cache-bytes` to cap it.
- Free system memory never fell below 21% and swap stayed unused. Both models fit next to Apertus without stopping it.
- The Qwen3.6 numbers come from a rerun of off-1 and deep-1 on a fresh server. With the same seeds both reproduced the original SVGs byte for byte.

Port 8082 is taken by a Docker container on this machine; the batch script checks the port and refuses to start on a busy one.

## Follow-up: Qwen4 35B-A3B

Tested 2026-12-10 with `mlx-community/Qwen4-35B-A3B-4bit-text` (text only, 31 GB), the successor of Qwen3.6 35B-A3B, released 2026-12-03. Run by [`pelican/run-qwen4.sh`](../pelican/run-qwen4.sh) on port 8086.

- **mlx-lm does not support Qwen4 in a release yet.** The run used the open pull request [ml-explore/mlx-lm#2140](https://github.com/ml-explore/mlx-lm/pull/2140) at commit `7b35ab5` with MLX 0.32.5, in its own venv `~/apertus/.venv-qwen4`, so the Apertus venv is unchanged.
- **Levels:** Qwen4's `reasoning_effort` is `off`, `low`, `high` (the default) or `xhigh`.
- **Sampling** follows the model card: thinking runs temperature 1.0, top_p 0.95, top_k 20; non-thinking runs 0.7, 0.8, top_k 20, presence_penalty 1.5.
- **Token limit:** 32,768, twice that of the other Qwen runs, to give xhigh room.
- **Apertus and Qwen3.6 were stopped** for this run, so Qwen4 was the only model loaded.

| Level | Avg time | Avg tokens | SVG produced | Valid SVG | Tokens/s |
|---|---:|---:|---:|---:|---:|
| off | 67 s | 4,140 | 3 of 3 | 3 of 3 | 62 |
| low | 70 s | 4,572 | 3 of 3 | 3 of 3 | 66 |
| high | 163 s | 10,498 | 3 of 3 | 3 of 3 | 64 |
| xhigh | 506 s | 31,795 | 1 of 3 | 1 of 3 | 63 |

- **Every finished run draws a pelican riding a bicycle**, and the drawings are more detailed than Qwen3.6's: a diamond frame with spokes, chain and pedals, legs on the pedals, a wing on the handlebars from low upwards, and extras such as a helmet, a fish in the pouch or motion lines.
- **Thinking off is already good.** Higher effort mainly improves the pose: at high and xhigh the wing reaches the handlebars and the feet meet the pedals in every drawing.
- **xhigh ran out of tokens in 2 of 3 runs**, even at 32,768. The one that finished used 29,850 tokens and is not clearly better than the high runs, which take a third of the time.
- **Qwen4 writes much more than Qwen3.6**: 4,140 tokens without thinking against 1,647. At 63 tokens/s against 86, a drawing without thinking takes 67 s instead of 19 s.
- **Memory:** 31.7 GB loaded, 34.1 GB peak over the batch (server started with `--prompt-cache-size 1`). Free system memory never fell below 32%. The size comes from a 20B n-gram embedding table next to the 35B weights; it does not fit next to both Apertus and Qwen3.6 in 64 GB.

## Follow-up: Muse Glimmer 1.5 30B

Tested 2026-12-25 with Meta's Muse Glimmer 1.5 30B, a dense model (Apache 2.0, not gated), as GGUF `UD-Q4_K_XL` from `unsloth/Muse-Glimmer-1.5-30B-GGUF` (19 GB with the vision projector) through Ollama 0.40.25. Run by [`pelican/run-muse.sh`](../pelican/run-muse.sh).

- **Not MLX:** this is the only model here served by Ollama (llama.cpp). Ollama 0.40.16 could not load it ("unknown pre-tokenizer type: 'inkling2'").
- **Levels:** reasoning cannot be switched off, and Ollama rejects `reasoning_effort` for this model. The chat template reads the level from the system text, so the levels are `Reasoning strength: 8.` (low), `32.` (medium), `256.` (high) and `512.` (xhigh, the default). There is no off level.
- **Sampling** follows Meta: temperature 1.0, top_p 0.95, top_k 64. `top_k` is set in the Ollama model variant.
- **Token limit:** 32,768, as for Qwen4, with a 36,864-token context.
- **Apertus and Qwen4 were stopped** for this run.

| Level | Avg time | Avg tokens | SVG produced | Valid SVG | Tokens/s |
|---|---:|---:|---:|---:|---:|
| low (8) | 158 s | 2,632 | 3 of 3 | 2 of 3 | 16.7 |
| medium (32) | 269 s | 4,488 | 3 of 3 | 3 of 3 | 16.7 |
| high (256) | 674 s | 10,963 | 3 of 3 | 3 of 3 | 16.3 |
| xhigh (512) | 738 s | 12,403 | 3 of 3 | 3 of 3 | 16.8 |

- **All 12 runs draw a pelican riding a bicycle**: a white pelican with an orange pouch beak on a red diamond-frame bike with spokes, legs to the pedals, sky, sun, clouds and ground. Most add a basket on the handlebars, several a fish in it, two a caption, two a cap or helmet.
- **The lowest level is already good.** From medium upwards a wing reaches the handlebars in most drawings. High and xhigh are not clearly better than medium and take 2.5 times as long.
- **High and xhigh are nearly the same**: 11,000 against 12,400 tokens, with 18,000 to 32,000 characters of reasoning each. No run came near the token limit, unlike Qwen4 at xhigh.
- **One invalid SVG**: `low-1` repeats an attribute on one element; `render.py` repairs it.
- **Slow next to Qwen4**: about 17 tokens/s against 63. A drawing at the lowest level takes 2.6 minutes; Qwen4 without thinking takes 67 s for more tokens.
- **Memory:** the Ollama model process holds 20.0 GB (RSS) after loading and 21.1 GB at its peak; free system memory never fell below 62%. `footprint` reports only 4.5 to 5.6 GB for it, because the weights are a memory-mapped file, so the RSS column of [`results-muse-glimmer-30b-memory.csv`](../pelican/results-muse-glimmer-30b-memory.csv) is the one to read. Sampling started about a minute after loading, during the first run.

## Fixed seed in mlx-vlm

mlx-vlm 0.8.0 derives the sampling key from a fixed default seed (`DEFAULT_SEED` in `mlx_vlm/server/generation.py`). Identical requests therefore return byte-identical answers even at temperature 0.8. This also applies to Pi. Pass `"seed"` in the request to get different samples.

## Rerun

```sh
cd pelican
~/apertus/.venv/bin/python run.py                                   # Apertus t=0.8 -> results/
~/apertus/.venv/bin/python run.py --temp 0.2 --out results-apertus-t02
~/apertus/.venv/bin/mlx_lm.server --model mlx-community/Qwen3-8B-8bit --port 8081 &
~/apertus/.venv/bin/python run.py --temp 0.6 --top-p 0.95 --out results-qwen3 \
  --url http://127.0.0.1:8081/v1/chat/completions --model mlx-community/Qwen3-8B-8bit
~/apertus/.venv/bin/python render.py <dir>   # PNGs via rsvg-convert, records XML validity
python3 gallery.py                           # builds gallery.html from all three folders
```

The Qwen weights are kept in the Hugging Face cache so the comparison servers start without a new download: Qwen3-8B 8.1 GB, Qwen3.6-35B-A3B-4bit 19 GB, Qwen3.8-27B-8bit 28 GB, Qwen4-35B-A3B-4bit-text 31 GB.

The larger models: `./run-qwen-big.sh` (set `PORT` if 8081 is busy). Qwen4: `./run-qwen4.sh`. Muse: `./run-muse.sh` (needs Ollama running and the MLX servers stopped), then `python3 gallery.py`.
