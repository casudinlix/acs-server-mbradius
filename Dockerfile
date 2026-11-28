FROM mongo:9.0.8

ENV DEBIAN_FRONTEND=noninteractive \
    TZ=Asia/Jakarta

RUN apt-get update && apt-get install -y --no-install-recommends \
        bash ca-certificates curl gnupg iproute2 supervisor tzdata util-linux \
    && rm -rf /var/lib/apt/lists/*

# GenieACS runtime
RUN curl -fsSL https://deb.nodesource.com/setup_26.x | bash - \
    && apt-get install -y --no-install-recommends nodejs \
    && rm -rf /var/lib/apt/lists/*

RUN HOME=/root npm install --global genieacs@1.2.16 \
    && HOME=/root npm cache clean --force \
    && rm -rf /data/db/.npm

RUN useradd --system --no-create-home --user-group genieacs \
    && mkdir -p /data/db /data/logs /opt/script \
        /opt/genieacs/ext /opt/genieacs/config /opt/genieacs/runtime \
        /opt/genieacs-default /var/log/genieacs /var/log/supervisor \
    && chown -R genieacs:genieacs \
        /opt/genieacs /var/log/genieacs /data/logs \
    && chown mongodb:mongodb /data/db

COPY config/ /opt/genieacs-default/
COPY Provision_Auto_Ganti_Nama_Wifi.sample.txt /opt/genieacs-default/Provision_Auto_Ganti_Nama_Wifi.sample.txt
COPY parameter/ /opt/parameter/
COPY scripts/ /opt/script/
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY entrypoint.sh /entrypoint.sh

RUN chmod 0755 /entrypoint.sh /opt/script/*.sh

EXPOSE 7547 7557 7567 3000

# A healthy UI alone is not enough: MongoDB must also be reachable.
HEALTHCHECK --interval=30s --timeout=10s --start-period=120s --retries=3 \
    CMD mongosh --quiet --host 127.0.0.1 --port 27017 --eval 'quit(db.adminCommand({ping:1}).ok === 1 ? 0 : 1)' >/dev/null 2>&1 \
        && curl -fsS http://127.0.0.1:3000/ >/dev/null || exit 1

ENTRYPOINT ["/entrypoint.sh"]
