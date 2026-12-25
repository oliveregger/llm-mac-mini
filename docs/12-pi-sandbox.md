# 12. Pi in a container, with herdr status

Pi has no permission prompts. Every `bash` call the model makes runs with the rights of the user who started Pi, so a wrong command or a prompt injection from a web page can reach SSH keys, `.env` files and git credentials. Pi's own docs (`security.md`, `containerization.md` in the Pi package) recommend running it inside a container.

This doc describes that setup on the Mac mini, built and tried on 2026-12-11 with Qwen4 35B-A3B:

- **Pi runs in a Docker container** on Colima, after the "plain Docker" recipe in Pi's `containerization.md`.
- **The model stays on the host.** MLX needs Metal, so `mlx_lm.server` keeps running on macOS and the container reaches it over HTTP.
- **herdr still shows the agent state**, through a small relay that forwards only state reports.

```text
herdr pane -> pi-sandbox -> docker run -> Pi (Linux container)
                  |                         |  HTTP: host.docker.internal:8086 -> mlx_lm.server (Qwen4)
                  +-> herdr-relay.py <------+  state: Unix socket -> socat -> TCP on host loopback
                          |
                          +-> herdr socket (pane.report_agent only)
```

The files are in [`sandbox/`](../sandbox):

| File | Purpose |
|---|---|
| `Dockerfile` | Node 24, git, ripgrep, socat and Pi 1.5.2 (pinned). Image size 816 MB. |
| `entrypoint.sh` | Starts the socket forwarder when a relay port is given, then Pi. |
| `pi-sandbox` | The command to run. Prepares the config, starts the relay and the container. |
| `herdr-relay.py` | The relay on the host. Python standard library only. |
| `settings.json` | Pi settings for the container: Qwen4 as the default model. |

## Use

Build the image once (also done automatically at the first start):

```sh
~/apertus-mac-mini/sandbox/pi-sandbox --build
```

Then, in a herdr pane or any terminal, from the project directory:

```sh
cd ~/some-project
~/apertus-mac-mini/sandbox/pi-sandbox            # interactive
~/apertus-mac-mini/sandbox/pi-sandbox -c         # continue the last session of this directory
~/apertus-mac-mini/sandbox/pi-sandbox -p "..."   # one prompt, print the answer
```

All arguments go to Pi. The Qwen4 server from [09-pi-qwen](09-pi-qwen.md#qwen4-35b-a3b-in-pi-2026-12-10) has to run on port 8086. Other models from `models.json` work with `--model`, if their server runs.

## What the container can reach

| Resource | Access |
|---|---|
| Current directory | Read and write, mounted at `/workspace`. Files it creates belong to the Mac user. |
| Rest of the home directory | None. No SSH keys, no git credentials, no `.env` files outside the project. |
| Pi config (`models.json`, `settings.json`, extensions) | Read-only copies, written fresh at every start. |
| Pi sessions | Read and write, one directory per project under `~/.pi/sandbox/sessions/`. |
| Internet | Open. `web_search` and `apt-get install` work. |
| Host ports on loopback | Open through `host.docker.internal`. This is how it reaches the model, but it also reaches every other local service, such as matchbox on 8095. |
| herdr | Only through the relay, see below. |
| Environment variables | None from the host, except those named in `PI_SANDBOX_ENV`. |

`pi-sandbox` refuses to start in `/`, `/Users`, the home directory or `/tmp`, so that not everything is mounted by accident.

Limits of this setup:

- **The project directory is not protected.** The model can delete or rewrite anything in it, including `.git`. Commit before a session. Review and push from the host, since the container has no credentials.
- **Outbound network is open.** With no secrets in the container there is little to send out, apart from the mounted project itself.
- **Local services are reachable.** A service on the Mac that trusts every local caller is exposed to the container. Colima offers no simple switch to allow only port 8086.
- **Pi runs as root inside the container.** This is the plain recipe from the Pi docs. The boundary is the Colima VM, not the user inside the container.

## How the config gets in

At every start `pi-sandbox` writes a fresh config to `~/.pi/sandbox/run/<pid>/` and mounts it read-only:

- **`models.json`** is the host's `~/.pi/agent/models.json` with `127.0.0.1` replaced by `host.docker.internal`. Under Colima this name reaches services that listen on the Mac's loopback, so the model servers do not need to bind to another address.
- **`settings.json`** comes from `sandbox/settings.json`.
- **Extensions** are copies of the host's `~/.pi/agent/extensions/*.ts`: the `web_search` tool and herdr's unmodified `herdr-agent-state.ts`.

A session can therefore not change the config or the extensions of the next one. The directory is removed when Pi exits.

To pass a variable into the container, name it: `PI_SANDBOX_ENV="BRAVE_API_KEY" pi-sandbox`. The key is then readable by everything the model runs.

## The herdr relay

### Why a relay

herdr's Pi integration is a Pi extension. It reports `working`, `blocked` and `idle` to herdr's Unix socket, which it finds through `HERDR_SOCKET_PATH`. That socket is herdr's full API. It can send keystrokes to any pane, so mounting it into the container would give the model a way out of the sandbox. The state report itself also has a field, `resume_argv`, that herdr runs as a command on the host after a restart.

### How it works

1. `pi-sandbox` sees that it runs in a herdr pane (`HERDR_ENV`, `HERDR_SOCKET_PATH`, `HERDR_PANE_ID`) and starts `herdr-relay.py` for this pane. The relay listens on a free port on `127.0.0.1`.
2. The container gets only the port number. `entrypoint.sh` starts `socat`, which offers a Unix socket inside the container and forwards it to that port on the host.
3. herdr's extension runs unchanged in the container and writes its reports to that socket.
4. The relay builds a new request for herdr from each report and takes only three values from the container: `state` (must be `working`, `blocked` or `idle`), `message` (printable characters, 200 at most) and `seq`.
5. When Pi exits, `pi-sandbox` stops the relay, and the relay tells herdr to release the agent.

What the relay never forwards:

- **Any other method**, such as `pane.send_text` or `pane.split`.
- **The pane id** from the container. The relay always uses the pane it was started in.
- **`resume_argv` and session references.** Session reports (`pane.report_agent_session`) are answered but not sent on.
- **herdr's answers.** The container always gets the same fixed reply.

The relay reports as the custom agent `pi-sandbox` with source `custom:pi-sandbox`. herdr accepts reports from the official source `herdr:pi` but only applies them when a real `pi` process runs in the pane; here the pane runs `docker`. The sidebar therefore shows `pi-sandbox`, which also tells the two kinds of Pi panes apart.

### Tested

In a herdr pane next to this session, on 2026-12-11:

| Check | Result |
|---|---|
| Start `pi-sandbox` | Pane shows agent `pi-sandbox`, state `idle` |
| Prompt with a 5 second `bash` call | `working` after 0.3 s, `done` when Pi finished |
| `herdr agent wait <pane> --until idle --until done` | Returns when Pi is finished |
| Quit Pi | Agent released, relay stopped, container and run directory removed |
| `pi-sandbox -c` | Continues the session saved under `~/.pi/sandbox/sessions/` |
| `pane.send_text` sent from inside the container | Dropped by the relay |
| State report for another pane, with `resume_argv` and a session path | Applied to the sandbox's own pane only, without the extra fields |
| Writing to `models.json` or the extensions from inside | Read-only file system |
| Headless run: write a file, `apt-get install python3`, run it, `web_search` | Worked, file owned by the Mac user |
| Headless read prompt against Qwen4 | 7.8 s including container start |

### What does not work

- **`herdr agent prompt`** refuses a custom agent ("not an active named agent"). Use `herdr pane send-text` and `herdr pane send-keys <pane> Enter` instead, then `herdr agent wait`.
- **Session resume after a herdr restart.** The relay drops session references on purpose, so herdr does not restart Pi in the pane. Start `pi-sandbox -c` by hand.
- **The model can fake its own state.** A hostile process in the container can report `blocked` or `idle` for its own pane. It cannot affect other panes.
- **Relay port is not authenticated.** Any local process that finds the port can set the state of that one pane. Local processes can reach the herdr socket directly anyway.

Set `PI_SANDBOX_RELAY_DEBUG=1` to log every received and forwarded report to `~/.pi/sandbox/relay.log`. Without it the log only has start lines and dropped requests.

## Notes

- **Linux tools, not macOS.** The container is Debian on ARM64. Work on MLX, the model servers or the launchd service has to stay on the host, as do scripts that read macOS memory statistics, such as [`fhir/run.sh`](../fhir/run.sh).
- **Packages do not persist.** The container is removed on exit, so `apt-get install` has to be repeated, or the package added to the `Dockerfile`.
- **Pi version.** The image pins Pi 1.5.2, the version on the host. To change it: `docker build --build-arg PI_VERSION=<version> -t pi-sandbox sandbox/`.
- **Other ways to isolate Pi** are in Pi's `containerization.md`: Docker Sandboxes (`sbx`), NVIDIA OpenShell and the Gondolin micro-VM extension. Not tried here.
