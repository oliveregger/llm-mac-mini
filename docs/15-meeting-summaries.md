# 15 Meeting summaries: Anarlog with Qwen4 or Apertus

Status: **server side tested on 2026-12-28**. The settings in Anarlog come from its documentation and source (2.0); the app itself was not tested against the server.

[Anarlog](https://github.com/fastrepl/anarlog) records and transcribes on the MacBook (Settings → Voice → Soniqo, which is Parakeet v3). Summaries can come from this Mac mini:

Settings → Intelligence → Add model → **Custom**, API key empty:

| Model | Base URL | Model name |
|---|---|---|
| Qwen4 (recommended) | `https://<machine>.<tailnet>.ts.net/qwen4/v1` | `mlx-community/Qwen4-35B-A3B-4bit-text` |
| Apertus | `https://<machine>.<tailnet>.ts.net/v1` | `m1rkocasu/Apertus-v1.5-8B-MLX-8bit` |

Pick exactly these names: both servers also list other models from the download cache.

## Server defaults for Qwen4

Anarlog sends neither an output limit nor a thinking setting, so the server's defaults apply. `mlx_lm.server` stops after 512 tokens by default, reasoning included. The [LaunchAgent](../launchd/ch.apertus.qwen4-server.plist) now sets:

- `--max-tokens 8192`
- `--chat-template-args '{"enable_thinking": false}'`

A request that sets `max_tokens` or `chat_template_kwargs` itself still overrides both. After changing the file, `bootout` and `bootstrap` the service; `kickstart` does not read it again. Apertus's server (mlx-vlm) stops at 2,048 tokens by default and was left as is.

## Test

A synthetic meeting of 10,738 words, over an hour of speech: six topics, each with one decision and one action item hidden in repetitive filler. One run per model.

| | Qwen4 | Apertus |
|---|---|---|
| First word / total | 9 s / 16 s | 13 s / 22 s |
| Decisions correct | 6 of 6 | 3 of 6 |
| Action items correct | 6 of 6 | 3 of 6; one under the wrong topic, two missing |

- A transcript of 600 random, contradictory remarks made both models run into their limit in some runs; for Qwen4 that took 172 s.
- Anarlog gives up if a server at a public-looking address (which includes `ts.net`) sends nothing for 60 s. Qwen4 once needed 72 s when it had been swapped out, so free memory matters here.
