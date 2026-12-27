# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
FROM postgres:18-trixie@sha256:6ffe8a1f493d046f17c6ba72238347d9b9c63bf90d1dd385ecee394942eaf8bc AS postgres
FROM eclipse-temurin:25-jre-noble@sha256:e1f573688f5faf6da5726c0edc3a52bfd8b160f512532ba3aa5a37a79d5c9ffb AS java

FROM mongo:8.0@sha256:a41c17abd625b1417858c7c316906cf295f219a8d2fa19340b96be04b3233908 AS mongo

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS network
ARG UNIFI_VERSION=11.1.65-38186-1
ARG UNIFI_SHA256=33b57f459134cea86f0f5771aeed8ad4a791d828bd397239cbcec0c08100137d
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl jq
RUN set -eu; \
  feed="https://fw-update.ubnt.com/api/firmware?filter=eq~~product~~unifi&filter=eq~~platform~~uos-deb13-amd64&filter=eq~~channel~~release"; \
  url=$(curl -fsS --retry 3 "$feed&filter=eq~~version~~v$UNIFI_VERSION" | jq -er '._embedded.firmware[0]._links.data.href'); \
  curl -fsS --retry 3 -o /unifi.deb "$url"; \
  echo "$UNIFI_SHA256  /unifi.deb" | sha256sum -c -; \
  test "$(dpkg-deb -f /unifi.deb Architecture)" = all; \
  dpkg-deb -x /unifi.deb /out
COPY web/login.html /out/usr/lib/unifi/webapps/ROOT/app-unifi/login.html
RUN set -eu; \
  rules=/out/usr/lib/unifi/webapps/ROOT/WEB-INF/urlrewrite.xml; \
  sed -i '0,/<urlrewrite>/s||<urlrewrite><rule><from>^/manage/account/login$</from><to last="true">/app-unifi/login.html</to></rule>|' "$rules"; \
  grep -q '/app-unifi/login.html' "$rules"

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
RUN apt-get update \
  && apt-get install -y --no-install-recommends ca-certificates curl libcurl4t64 libgssapi-krb5-2 libldap2 liblz4-1 libreadline8t64 libzstd1 \
  && rm -rf /var/lib/apt/lists/*
COPY --from=java /opt/java/openjdk /opt/java/openjdk
COPY --from=postgres /usr/lib/postgresql/18/bin/pg_dump /usr/lib/postgresql/18/bin/pg_isready /usr/lib/postgresql/18/bin/pg_restore /usr/lib/postgresql/18/bin/psql /usr/local/bin/
COPY --from=postgres /usr/lib/*/libpq.so.5 /usr/local/lib/
COPY --from=mongo /usr/bin/mongod /usr/local/bin/
COPY --from=network /out/usr/lib/unifi /usr/lib/unifi
COPY rootfs/ /
RUN ldconfig \
  && pg_dump --version && pg_restore --version && psql --version && mongod --version \
  && useradd --uid 1000 --no-create-home --home-dir /usr/lib/unifi --shell /usr/sbin/nologin unifi \
  && ln -s /usr/local/bin/mongod /usr/lib/unifi/bin/mongod \
  && install -d -o unifi -g unifi /usr/lib/unifi/data /usr/lib/unifi/logs /usr/lib/unifi/run
ENV PATH=/opt/java/openjdk/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    UNIFI_POSTGRESQL_PORT=5432 \
    UNIFI_POSTGRESQL_DB_NAME=unifi-network \
    UNIFI_POSTGRESQL_ADMIN_USER=unifi_network_admin \
    JAVA_OPTS=-Xmx1024M
WORKDIR /usr/lib/unifi
USER 1000:1000
VOLUME /usr/lib/unifi/data
EXPOSE 8080/tcp 8443/tcp 3478/udp 10001/udp
HEALTHCHECK --interval=15s --timeout=6s --start-period=5m --retries=4 CMD ["healthcheck"]
ENTRYPOINT ["entrypoint"]
