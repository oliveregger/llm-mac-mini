# Pi in a container, after "Run Pi in plain Docker" in Pi's containerization.md.
# Added: a pinned Pi version, socat and an entrypoint for the herdr state relay.
FROM node:24-bookworm-slim

ARG PI_VERSION=1.5.2

RUN apt-get update \
  && apt-get install -y --no-install-recommends bash ca-certificates git ripgrep socat \
  && rm -rf /var/lib/apt/lists/*
RUN npm install -g --ignore-scripts @earendil-works/pi-coding-agent@${PI_VERSION}

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

WORKDIR /workspace
ENTRYPOINT ["entrypoint.sh"]
