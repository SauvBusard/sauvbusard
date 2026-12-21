FROM node:lts-alpine AS site
WORKDIR /w/web
RUN apk add --no-cache git
COPY web/package.json web/pnpm-lock.yaml ./
RUN npm install -g "pnpm@$(node -p "require('./package.json').packageManager.split('@')[1]")"
RUN --mount=type=cache,target=/root/.local/share/pnpm/store \
    pnpm install --frozen-lockfile
COPY web/ ./
COPY brand/partners/lpo-54-55-88.png ./public/partners/lpo-54-55-88.png
ARG PUBLIC_API_URL=https://api-bird.bb-bbb.com
ARG PUBLIC_SNAPSHOT_URL=
RUN VITE_BASE=/ VITE_SNAPSHOT_URL="${PUBLIC_SNAPSHOT_URL:-$PUBLIC_API_URL/snapshot/}" pnpm build

FROM debian:trixie-slim AS flutter
ARG FLUTTER_REF=stable
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/* \
 && useradd -m -u 1000 flutter \
 && install -d -o flutter -g flutter /pub-cache /w
USER flutter
RUN git clone --depth 1 --branch "$FLUTTER_REF" https://github.com/flutter/flutter.git /home/flutter/sdk
ENV PATH=/home/flutter/sdk/bin:$PATH \
    PUB_CACHE=/pub-cache \
    CI=true
RUN flutter config --no-analytics --no-cli-animations >/dev/null \
 && flutter precache --web --no-android --no-ios --no-linux --no-windows --no-macos --no-fuchsia
WORKDIR /w/app
COPY --chown=flutter app/pubspec.yaml app/pubspec.lock ./
RUN --mount=type=cache,target=/pub-cache,uid=1000 flutter pub get
COPY --chown=flutter app/ ./
COPY --chown=flutter brand/partners/lpo-54-55-88.png ./assets/partners/lpo-54-55-88.png
ARG PUBLIC_API_URL=https://api-bird.bb-bbb.com
RUN --mount=type=cache,target=/pub-cache,uid=1000 \
    ./tool/gen.sh \
 && flutter build web --release --base-href /app/ --dart-define=BUSARD_API_URL="$PUBLIC_API_URL"

FROM caddy:2-alpine
RUN adduser -D -u 10001 www && mkdir -p /srv/app && chown -R www /srv
COPY deploy/web/Caddyfile /etc/caddy/Caddyfile
COPY --from=site /w/web/dist/ /srv/
COPY --from=flutter /w/app/build/web/ /srv/app/
USER www
ENV XDG_DATA_HOME=/tmp/caddy-data \
    XDG_CONFIG_HOME=/tmp/caddy-config
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s CMD ["wget", "-qO-", "http://127.0.0.1:8080/healthz"]
CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
