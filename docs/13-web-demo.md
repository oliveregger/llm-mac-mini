# 13 Web demo page, tailnet access and start at login

Status: **built on 2026-12-24**; on 2026-12-25 Muse was removed and two speech-to-text models were added. Tested in headless Chrome and from a second Mac on the tailnet. Not tested: the microphone button, and an actual reboot.

A single web page that shows the local models side by side: [`web-demo/web/index.html`](../web-demo/web/index.html), served by [`web-demo/serve.py`](../web-demo/serve.py).

## What the page does

- **Compare:** one prompt to the selected models, answers streamed next to each other with time to first word, tokens and tokens/s. A Thinking switch and a max-tokens field apply to all.
- **Voice:** record, choose an audio file or pick a sample clip, and send it to the selected models that take audio. Apertus gets a task (transcribe, Standard German, summarise, which dialect, English); [Parakeet and Swiss German Whisper](14-speech-to-text.md) always transcribe. The browser converts any audio to 24 kHz mono WAV first.
- **Image:** drop a picture, scaled to at most 1280 px, and ask Apertus to describe or read it.
- Only Apertus takes images. Model pills at the top show which servers are reachable.

## Models behind it

| Model | Server | Port | Path on the page's origin |
|---|---|---|---|
| Apertus 1.5 8B, MLX 8-bit | `mlx_vlm.server` (mlx-vlm 0.8.0) | 8080 | `/v1` |
| Qwen4 35B-A3B, MLX 4-bit, text | `mlx_lm.server` from `.venv-qwen4` | 8086 | `/qwen4/v1` |
| Parakeet v3 and Swiss German Whisper, MLX | `mlx_audio.server` from `.venv-asr` | 8088 | `/demo/asr/v1` (through `serve.py`) |

`serve.py` forwards only the model list and the transcription endpoint of the speech server.

**Muse Glimmer 1.5 30B was removed on 2026-12-25**: at about 17 tokens/s it was too slow, and it did not fit in memory next to the others. Ollama is stopped and no longer starts at login; the weights (18 GB) are still on disk. The version of the page with Muse is in commit `6d8d755`; `brew services start ollama` brings the server back.

## Run it

```sh
python3 web-demo/serve.py 8791      # standard library only, listens on 127.0.0.1
```

Opened directly on port 8791 only the speech-to-text models are reachable, because the Apertus and Qwen4 paths are added by Tailscale (next section).

## Tailnet access

`tailscale serve` publishes the servers under one HTTPS name inside the tailnet. Nothing is public; `tailscale funnel` is not used. Serve has to be enabled once in the tailnet admin console.

```sh
tailscale serve --bg 8080                               # /      -> Apertus
tailscale serve --bg --set-path /qwen4 8086             # /qwen4 -> Qwen4
tailscale serve --bg --set-path /demo 8791              # /demo  -> the page and speech to text
```

- The page is then at `https://<machine>.<tailnet>.ts.net/demo`, and Apertus is an OpenAI-compatible endpoint at `https://<machine>.<tailnet>.ts.net/v1` for other machines on the tailnet. The first request takes a few seconds while the certificate is issued.
- Serving a folder directly with `tailscale serve` needs root, hence the small Python server.
- `mlx_vlm.server` answers the browser's CORS preflight, so the page can also be opened from another origin.

## Start at login

Four services come back after a restart, all LaunchAgents in `~/Library/LaunchAgents`. The machine logs in automatically, FileVault is off and `tailscaled` runs as a system daemon, so the Tailscale paths return too.

| Service | Label | File |
|---|---|---|
| Apertus | `ch.apertus.mlx-server` | [`launchd/ch.apertus.mlx-server.plist`](../launchd/ch.apertus.mlx-server.plist) |
| Qwen4 | `ch.apertus.qwen4-server` | [`launchd/ch.apertus.qwen4-server.plist`](../launchd/ch.apertus.qwen4-server.plist) |
| Demo page | `ch.apertus.demo-web` | [`launchd/ch.apertus.demo-web.plist`](../launchd/ch.apertus.demo-web.plist) |
| Speech to text | `ch.apertus.asr-server` | [`launchd/ch.apertus.asr-server.plist`](../launchd/ch.apertus.asr-server.plist) |

```sh
cp launchd/*.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/ch.apertus.qwen4-server.plist   # start
launchctl kickstart -k gui/$(id -u)/ch.apertus.qwen4-server                             # restart
launchctl bootout gui/$(id -u)/ch.apertus.qwen4-server                                  # stop, e.g. for a benchmark
```

The demo plist starts `~/apertus/demo/serve.py`, the working copy on this machine; change the path to `web-demo/serve.py` of this repository when installing from here.

## Sample clips

The repository contains one clip, `de.wav`, Standard German spoken by the macOS `say` command. On the machine the page also offers eight Swiss German clips (Basel, Aargau, Bern, Zürich, Wallis, Graubünden, Luzern, St. Gallen) from the Hugging Face dataset `i4ds/swiss-german-city-sentences_val`. They are left out here because the dataset states no licence. To add clips, put WAV files next to [`samples.json`](../web-demo/web/samples/samples.json) and list them with `file`, `label`, `ch` (what is said) and `de` (Standard German reference).

## What was checked

- Page renders without script errors; the pills show the right state.
- Compare: Apertus about 34 tokens/s, Qwen4 about 62 tokens/s.
- Voice: the Standard German sample is transcribed by Apertus in 1.6 s and shown with its reference. On 2026-12-25 a dialect sample through all three audio models and a 577 s M4A file through Parakeet (4.5 s) worked in headless Chrome.
- Image input was checked through the API only, not through the page.
- Streaming and Thinking on/off work for Apertus and Qwen4 through the tailnet name.
