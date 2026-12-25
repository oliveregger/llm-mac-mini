#!/bin/sh
# Start Pi. With HERDR_RELAY_PORT set, give herdr's Pi extension a local Unix
# socket that forwards to the relay on the host (see herdr-relay.py).
if [ -n "$HERDR_RELAY_PORT" ]; then
  SOCK=/run/herdr-relay.sock
  socat "UNIX-LISTEN:$SOCK,fork" "TCP:${HERDR_RELAY_HOST:-host.docker.internal}:$HERDR_RELAY_PORT" &
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -S "$SOCK" ] && break; sleep 0.1; done
  # The pane id is a placeholder: the relay replaces it with the real one.
  export HERDR_ENV=1 HERDR_SOCKET_PATH="$SOCK" HERDR_PANE_ID=sandbox
fi
exec pi "$@"
