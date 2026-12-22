FROM golang:1-bookworm AS litestream
ARG LITESTREAM_COMMIT=e641bf355a6d0242970f55a5cb60677f890e85a1
ARG LITESTREAM_VERSION=v0.5.21
ARG GO_JOSE_VERSION=v4.1.9
ADD https://github.com/benbjohnson/litestream.git#${LITESTREAM_COMMIT} /src
WORKDIR /src
# Upstream v0.5.21 ships go-jose v4.1.4 (known advisories, fixed upstream on main but unreleased): same build as upstream's Dockerfile with the module bumped
RUN --mount=type=cache,target=/go/pkg/mod \
    go get github.com/go-jose/go-jose/v4@${GO_JOSE_VERSION} && go mod download
RUN --mount=type=cache,target=/root/.cache/go-build \
    --mount=type=cache,target=/go/pkg/mod \
    go build -ldflags "-s -w -X 'main.Version=${LITESTREAM_VERSION}' -extldflags '-static'" -tags osusergo,netgo,sqlite_omit_load_extension -o /litestream ./cmd/litestream

FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get -y upgrade \
 && apt-get install -y --no-install-recommends ca-certificates sqlite3 \
 && rm -rf /var/lib/apt/lists/* \
 && install -d -o 65532 -g 65532 /data
COPY --from=litestream /litestream /usr/local/bin/litestream
COPY litestream.yml /etc/litestream.yml
COPY --chmod=755 entrypoint.sh /usr/local/bin/entrypoint.sh
USER 65532:65532
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["replicate"]
