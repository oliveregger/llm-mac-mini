#!/usr/bin/env python3
"""Serve the demo page, and pass /asr/* on to the local speech-to-text server (mlx-audio).

Only the model list and the transcription endpoint are forwarded; mlx-audio's other endpoints
(speech synthesis, loading and removing models) stay local. Standard library only; listens on
127.0.0.1.
"""
import http.client
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8791
WEB = Path(__file__).resolve().parent / "web"
ASR = ("127.0.0.1", 8088)
PREFIX = "/asr/"
ALLOWED = {("GET", "/asr/v1/models"), ("POST", "/asr/v1/audio/transcriptions")}
DROP = {"host", "origin", "referer", "connection", "accept-encoding", "content-length"}


class Handler(SimpleHTTPRequestHandler):
    def _proxy(self):
        if (self.command, self.path.split("?")[0]) not in ALLOWED:
            self.close_connection = True  # the request body, if any, is not read
            self.send_error(404)
            return
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        headers = {k: v for k, v in self.headers.items() if k.lower() not in DROP}
        upstream = http.client.HTTPConnection(*ASR, timeout=1800)
        try:
            upstream.request(self.command, self.path[len(PREFIX) - 1:], body=body, headers=headers)
            answer = upstream.getresponse()
            self.send_response(answer.status)
            for key, value in answer.getheaders():
                if key.lower() not in ("transfer-encoding", "content-length", "connection"):
                    self.send_header(key, value)
            self.send_header("Connection", "close")
            self.end_headers()
            while True:
                chunk = answer.read1(65536)
                if not chunk:
                    break
                self.wfile.write(chunk)
                self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass  # the browser stopped the request
        except OSError as error:
            try:
                self.send_error(502, f"The speech-to-text server is not reachable: {error}")
            except OSError:
                pass
        finally:
            upstream.close()
            self.close_connection = True

    def do_GET(self):
        self._proxy() if self.path.startswith(PREFIX) else super().do_GET()

    def do_POST(self):
        self._proxy() if self.path.startswith(PREFIX) else self.send_error(405)

    def end_headers(self):
        if not self.path.startswith(PREFIX):
            self.send_header("Cache-Control", "no-cache")  # always show the current page
        super().end_headers()


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), partial(Handler, directory=str(WEB))).serve_forever()
