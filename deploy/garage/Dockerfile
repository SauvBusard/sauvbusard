ARG GARAGE_VERSION=v2.6.0
FROM dxflrs/garage:${GARAGE_VERSION} AS garage

FROM alpine:3
RUN apk upgrade --no-cache
COPY --from=garage /garage /usr/local/bin/garage
RUN adduser -D -u 10001 garage \
 && install -d -o garage -g garage /var/lib/garage/meta /var/lib/garage/data
COPY garage.toml /etc/garage.toml
COPY --chmod=755 init.sh /usr/local/bin/s3-init
USER garage
ENV RUST_LOG=garage=warn
VOLUME ["/var/lib/garage"]
EXPOSE 3900
HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=10 CMD ["nc", "-z", "127.0.0.1", "3900"]
ENTRYPOINT ["garage"]
CMD ["server"]
