FROM binwiederhier/ntfy:v2.39.0@sha256:0d9454429e6ae94723076da75068319e9ad6a9a0d1a4cf73004ba9f21a48e16d
RUN apk upgrade --no-cache \
 && adduser -D -u 10001 ntfy \
 && install -d -o ntfy -g ntfy /var/lib/ntfy
COPY server.yml /etc/ntfy/server.yml
USER ntfy
VOLUME ["/var/lib/ntfy"]
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=5 CMD ["sh", "-c", "wget -qO- http://127.0.0.1:8080/v1/health | grep -q '\"healthy\":true'"]
ENTRYPOINT ["ntfy"]
CMD ["serve", "--config", "/etc/ntfy/server.yml"]
