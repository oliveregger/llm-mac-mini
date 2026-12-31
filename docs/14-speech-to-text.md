# 14 Speech to text: Parakeet v3 and Swiss German Whisper

Status: **running since 2026-12-25**, served on `http://127.0.0.1:8088/v1`, started at login, and part of the [web demo](13-web-demo.md). Not tested: real meeting recordings, and the microphone button.

| Model | Use for | Download | Licence |
|---|---|---|---|
| [Parakeet TDT 0.6B v3](https://huggingface.co/mlx-community/parakeet-tdt-0.6b-v3) (NVIDIA) | English, Standard German and 23 other European languages, detected automatically | 2.5 GB | CC BY 4.0 |
| [flix-swissgerman-full](https://huggingface.co/Flix-AI/flix-swissgerman-full) (Whisper large-v3, fine-tuned) | Swiss German speech to Standard German text | 3.1 GB | Apache 2.0; see the model card for the training data |

Both run on MLX through [mlx-audio](https://github.com/Blaizzy/mlx-audio) 0.6.13. It reads the Swiss German model's original files, so no conversion is needed.

## Install

```sh
cd ~/apertus
uv venv --python 3.12 .venv-asr
uv pip install --python .venv-asr/bin/python "mlx-audio[all]==0.6.13"
.venv-asr/bin/python -c 'from huggingface_hub import snapshot_download as d; d("mlx-community/parakeet-tdt-0.6b-v3"); d("Flix-AI/flix-swissgerman-full")'
cp ~/apertus-mac-mini/launchd/ch.apertus.asr-server.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/ch.apertus.asr-server.plist
```

The separate environment keeps the patched mlx-vlm of Apertus untouched.

## Call it

Different from Apertus: these models only transcribe. There is no chat and no prompt; the audio is uploaded as a file to OpenAI's transcription endpoint.

| | Apertus | Parakeet, Swiss German Whisper |
|---|---|---|
| Endpoint | `/v1/chat/completions` | `/v1/audio/transcriptions` |
| Request | JSON, audio as base64 `input_audio` plus a text prompt | file upload (multipart form) |
| Can also summarise, translate, answer | yes | no |

```sh
curl http://127.0.0.1:8088/v1/audio/transcriptions \
  -F file=@meeting.m4a \
  -F model=mlx-community/parakeet-tdt-0.6b-v3 \
  -F chunk_duration=120 \
  -F response_format=json          # or text, verbose_json

# Swiss German: other model, and set the language
#  -F model=Flix-AI/flix-swissgerman-full -F language=de
```

- From the tailnet: `https://<machine>.<tailnet>.ts.net/demo/asr/v1/audio/transcriptions`. `serve.py` forwards only this endpoint and `/v1/models`.
- Always pass `response_format`; mlx-audio's default is line-delimited JSON, which OpenAI clients do not expect.
- WAV, M4A, MP4 and WebM/Opus (what phones record) were tested. Everything except WAV needs `ffmpeg`, and launchd's default `PATH` does not include Homebrew, so the LaunchAgent sets `PATH`. Without it those uploads fail with HTTP 500 and "ffmpeg not found" in the log.
- `/v1/models` lists only models already loaded, so it is empty after a restart. A model loads on its first request.

## Measured on 2026-12-25

Long recordings: about 9.5 minutes of synthetic speech (macOS `say`), so easier than a real meeting.

| Model | Clip | Time | Speed |
|---|---|---|---|
| Parakeet v3 | English, 577 s | 3.6 s | ~160x real time |
| Parakeet v3 | German, 565 s | 3.2 s | ~170x real time |
| Swiss German Whisper | Standard German, 565 s | 104 s | ~5x real time |

Parakeet's chunk length matters. Wrong places, ignoring numbers, by `chunk_duration`:

| Clip | 30 s (default) | 60 s | 120 s | 300 s | 600 s |
|---|---|---|---|---|---|
| English | 1 | 0 | 0 | 0 | 0 |
| German | 4 | 2 | 1 | 3 | 4 |

The page uses 120 s. With 600 s chunks the server's memory also grew to 15 GB.

The eight Swiss German sample clips are short sentences built around place names, which both models mostly got wrong. Apart from the names, the Swiss German model was better on Bern ("Meine Freundin lebt in ..." where Parakeet wrote "Meine Freundin lag dem ...") and on Zürich, where Parakeet's output was unusable. On the others they were close. Eight sentences are too few for a ranking.

## Memory

The server uses about 6 GB with both models loaded. Next to Apertus (10 GB) and Qwen4 (30 GB) that fits, but other software on the machine pushes it into swap: a model that has not been used for a while can then be slow on its next answer (Qwen4 once took 72 s to its first word, usually under 4 s).
