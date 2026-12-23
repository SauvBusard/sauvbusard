FROM emscripten/emsdk:7.0.5@sha256:b65cf3fb6a6737d45401458342164e1e5a1f20b5917bc4dc6c445bae6a0f10c1 AS jpegli
WORKDIR /w
COPY web/wasm/jpegli/build.sh web/wasm/jpegli/glue.cc ./
RUN --mount=type=cache,target=/tmp/jpegli-wasm/dl JOBS=2 ./build.sh /out

FROM node:lts-alpine AS site
WORKDIR /w/web
RUN apk add --no-cache git
COPY web/package.json web/pnpm-lock.yaml ./
RUN npm install -g "pnpm@$(node -p "require('./package.json').packageManager.split('@')[1]")"
RUN --mount=type=cache,target=/root/.local/share/pnpm/store \
    pnpm install --frozen-lockfile
COPY web/ ./
RUN rm -rf public/sample-snapshot
COPY docs/api/openapi.yaml /w/docs/api/openapi.yaml
COPY docs/ai/sql-guide.md /w/docs/ai/sql-guide.md
COPY mcp/clients.json mcp/package.json /w/mcp/
COPY --from=jpegli /out/ ./public/jpegli/
COPY brand/partners/lpo-54-55-88.png ./public/partners/lpo-54-55-88.png
ARG PUBLIC_API_URL=https://api-bird.bb-bbb.com
ARG PUBLIC_SNAPSHOT_URL=
RUN VITE_BASE=/ VITE_API_URL="$PUBLIC_API_URL/api/v1" VITE_SNAPSHOT_URL="${PUBLIC_SNAPSHOT_URL:-$PUBLIC_API_URL/snapshot/}" pnpm build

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
COPY deploy/web/Caddyfile /etc/caddy/Caddyfile
COPY deploy/web/well-known.sh /usr/local/bin/well-known
COPY --from=site /w/web/dist/ /srv/
RUN install -d -o www /srv/.well-known
USER www
ENV XDG_DATA_HOME=/tmp/caddy-data \
    XDG_CONFIG_HOME=/tmp/caddy-config
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s CMD ["wget", "-qO-", "http://127.0.0.1:8080/healthz"]
ENTRYPOINT ["well-known"]
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
