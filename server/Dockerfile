# syntax=docker/dockerfile:1
FROM rust:1.100-slim-trixie AS build
RUN apt-get update && apt-get install -y --no-install-recommends build-essential pkg-config && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY Cargo.toml Cargo.lock build.rs ./
RUN mkdir -p src migrations && touch src/lib.rs && echo 'fn main() {}' > src/main.rs && SQLX_OFFLINE=true cargo build --release --locked && rm -rf src
COPY migrations ./migrations
COPY assets ./assets
COPY .sqlx ./.sqlx
COPY src ./src
ARG SAUVBUSARD_GIT_SHA=unknown
ENV SQLX_OFFLINE=true SAUVBUSARD_GIT_SHA=${SAUVBUSARD_GIT_SHA}
RUN touch src/lib.rs src/main.rs build.rs && cargo build --release --locked && cp target/release/sauvbusard-server /sauvbusard-server && mkdir -p /data && chown 65532:65532 /data

FROM gcr.io/distroless/cc-debian13:nonroot
COPY --from=build --chown=65532:65532 /data /data
COPY --from=build /sauvbusard-server /usr/local/bin/sauvbusard-server
ENV BIND_ADDR=0.0.0.0:8787 \
    DATABASE_URL=sqlite:///data/busard.db \
    PHOTO_DIR=/data/photos \
    SNAPSHOT_DIR=/data/snapshot
VOLUME ["/data"]
EXPOSE 8787
USER nonroot
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD ["/usr/local/bin/sauvbusard-server", "healthcheck"]
ENTRYPOINT ["/usr/local/bin/sauvbusard-server"]
CMD ["serve"]
