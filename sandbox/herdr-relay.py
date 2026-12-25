#!/usr/bin/env python3
"""Relay Pi's agent state from a container to herdr, and nothing else.

herdr's Pi extension reports working/blocked/idle to herdr's Unix socket. That
socket is herdr's full API (send keys to any pane, split, close, ...), so it is
not mounted into the container. This relay listens on a loopback TCP port and
rebuilds every request from an allowlist before it reaches herdr:

- only `pane.report_agent` is forwarded;
- the pane id is fixed to the pane that started the relay;
- only `state`, `message` and `seq` are taken from the container;
- session references and `resume_argv` are never forwarded, because herdr
  runs `resume_argv` on the host after a restart.

One relay serves one pi-sandbox session and stops with it.
"""
import argparse
import json
import os
import re
import signal
import socket
import socketserver
import sys
import threading
import time

STATES = {"working", "blocked", "idle"}
MAX_LINE = 16 * 1024
MAX_MESSAGE = 200
# herdr applies reports from the official source "herdr:pi" only to a real pi
# process in the pane. Here the pane runs docker, so the relay reports as a
# custom agent.
SOURCE = "custom:pi-sandbox"
AGENT = "pi-sandbox"
VERBOSE = bool(os.environ.get("PI_SANDBOX_RELAY_DEBUG"))
OK = b'{"result":{"type":"ok"}}\n'


def log(*parts):
    print(time.strftime("%H:%M:%S"), *parts, file=sys.stderr, flush=True)


def clean_message(value):
    if not isinstance(value, str):
        return None
    # Printable text only: the message is shown in herdr's sidebar.
    return re.sub(r"[^\x20-\x7e -퟿-�]", " ", value)[:MAX_MESSAGE]


class Relay:
    def __init__(self, herdr_socket, pane_id):
        self.herdr_socket = herdr_socket
        self.pane_id = pane_id
        self.lock = threading.Lock()
        self.counter = 0
        self.last_seq = 0
        self.reported = False

    def call(self, method, params):
        with self.lock:
            self.counter += 1
            request = {"id": f"pi-sandbox:{os.getpid()}:{self.counter}", "method": method, "params": params}
            try:
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                    s.settimeout(2)
                    s.connect(self.herdr_socket)
                    s.sendall(json.dumps(request).encode() + b"\n")
                    reply = s.makefile("rb").readline(MAX_LINE)
            except OSError as e:
                log("herdr unreachable:", e)
                return
        try:
            error = json.loads(reply).get("error")
        except ValueError:
            error = reply[:200]
        if error:
            log(f"herdr rejected {method}:", error)
        elif VERBOSE:
            log("forwarded", method, json.dumps(params))

    def next_seq(self, wanted=None):
        # Keep the container's ordering, but never go backwards.
        if isinstance(wanted, int) and not isinstance(wanted, bool) and self.last_seq < wanted < 2**63:
            self.last_seq = wanted
        else:
            self.last_seq += 1
        return self.last_seq

    def handle(self, line):
        try:
            request = json.loads(line)
            method = request["method"]
            params = request["params"]
            if not isinstance(params, dict):
                raise TypeError
        except (ValueError, KeyError, TypeError):
            log("dropped: not a request")
            return
        if VERBOSE:
            log("received", line.decode(errors="replace").strip()[:400])
        if method == "pane.report_agent_session":
            return  # accepted, not forwarded
        if method != "pane.report_agent":
            log("dropped method:", str(method)[:60])
            return
        state = params.get("state")
        if state not in STATES:
            log("dropped state:", str(state)[:60])
            return
        forward = {
            "pane_id": self.pane_id,
            "source": SOURCE,
            "agent": AGENT,
            "state": state,
            "seq": self.next_seq(params.get("seq")),
        }
        message = clean_message(params.get("message"))
        if message:
            forward["message"] = message
        self.reported = True
        self.call("pane.report_agent", forward)

    def release(self):
        if self.reported:
            self.call(
                "pane.release_agent",
                {"pane_id": self.pane_id, "source": SOURCE, "agent": AGENT, "seq": self.next_seq()},
            )


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--socket", default=os.environ.get("HERDR_SOCKET_PATH"), help="herdr socket (default: $HERDR_SOCKET_PATH)")
    ap.add_argument("--pane", default=os.environ.get("HERDR_PANE_ID"), help="pane to report for (default: $HERDR_PANE_ID)")
    ap.add_argument("--port", type=int, default=0, help="TCP port on 127.0.0.1 (default: any free port)")
    ap.add_argument("--port-file", help="write the chosen port to this file")
    args = ap.parse_args()
    if not args.socket or not args.pane:
        ap.error("need --socket and --pane, or HERDR_SOCKET_PATH and HERDR_PANE_ID")

    relay = Relay(args.socket, args.pane)

    class Handler(socketserver.StreamRequestHandler):
        timeout = 2

        def handle(self):
            try:
                line = self.rfile.readline(MAX_LINE + 1)
            except OSError:
                return
            if line and len(line) <= MAX_LINE:
                relay.handle(line)
            # Always the same answer: nothing from herdr goes back to the container.
            try:
                self.wfile.write(OK)
            except OSError:
                pass

    class Server(socketserver.ThreadingTCPServer):
        allow_reuse_address = True
        daemon_threads = True

    with Server(("127.0.0.1", args.port), Handler) as server:
        port = server.server_address[1]
        if args.port_file:
            with open(args.port_file + ".tmp", "w") as f:
                f.write(str(port))
            os.replace(args.port_file + ".tmp", args.port_file)
        log(f"relay for pane {args.pane} on 127.0.0.1:{port}")

        def stop(*_):
            threading.Thread(target=server.shutdown, daemon=True).start()

        signal.signal(signal.SIGTERM, stop)
        signal.signal(signal.SIGINT, stop)
        signal.signal(signal.SIGHUP, stop)
        server.serve_forever()
    relay.release()


if __name__ == "__main__":
    main()
