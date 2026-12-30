FROM debian:bookworm-slim@sha256:8fc23199a66929a35c183c2592c022cd5a99f07fd512fc0e1b9cee4b7329fe2c AS flutter
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch 3.50.3 https://github.com/flutter/flutter.git /opt/flutter
ENV PATH=/opt/flutter/bin:$PATH \
    PUB_CACHE=/pub-cache \
    TAR_OPTIONS=--no-same-owner
RUN flutter config --no-analytics --no-cli-animations && flutter precache --web
WORKDIR /w/app
COPY app/ ./
ARG PUBLIC_API_URL=https://api-bird.bb-bbb.com
RUN --mount=type=cache,target=/pub-cache \
    tool/build_web.sh --base-href / --dart-define=BUSARD_API_URL="$PUBLIC_API_URL"

FROM caddy:2-builder-alpine AS caddy
# The released Caddy binary embeds x/net, klauspost/compress and a Go runtime with known advisories: rebuild the same modules on patched ones
RUN xcaddy build \
    --replace golang.org/x/net=golang.org/x/net@v0.64.0 \
    --replace github.com/klauspost/compress=github.com/klauspost/compress@v1.20.2 \
    --output /caddy

FROM caddy:2-alpine
RUN apk upgrade --no-cache
COPY --from=caddy /caddy /usr/bin/caddy
RUN adduser -D -u 10001 www && chown -R www /srv
COPY deploy/app/Caddyfile /etc/caddy/Caddyfile
COPY --from=flutter /w/app/build/web/ /srv/
USER www
ENV XDG_DATA_HOME=/tmp/caddy-data \
    XDG_CONFIG_HOME=/tmp/caddy-config
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s CMD ["wget", "-qO-", "http://127.0.0.1:8080/healthz"]
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
