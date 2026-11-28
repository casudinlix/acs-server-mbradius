#!/usr/bin/env bash
set -Eeuo pipefail

log() { printf '[startup] %s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }

umask 027
mkdir -p /data/db /data/logs /var/log/genieacs /var/log/supervisor /opt/genieacs/config /opt/genieacs/runtime

# Do not recursively chown a potentially large, pre-existing MongoDB data directory.
log 'Checking MongoDB persistent storage (no DB reset)...'
/opt/script/prepare-mongo-data.sh
chown genieacs:genieacs /data/logs /var/log/genieacs /opt/genieacs/config /opt/genieacs/runtime

# These steps are safe to repeat: preserve existing runtime settings and render only
# an optional provision template. Nothing here writes to MongoDB.
log 'Preparing persistent runtime configuration...'
/opt/script/render-runtime-config.sh --container
/opt/script/render-provision.sh --container

# Supervisor owns MongoDB AND the four GenieACS services. GenieACS services have
# autostart=false, so none can run until MongoDB is ready and bootstrap succeeds.
log 'Starting supervisor (MongoDB first)...'
/usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf &
supervisor_pid=$!

stop_supervisor() {
    trap - EXIT TERM INT
    if kill -0 "$supervisor_pid" 2>/dev/null; then
        kill -TERM "$supervisor_pid" 2>/dev/null || true
    fi
    wait "$supervisor_pid" 2>/dev/null || true
}
trap 'stop_supervisor; exit 143' TERM
trap 'stop_supervisor; exit 130' INT
trap stop_supervisor EXIT

if [ "${MONGO_MIGRATION_MODE:-false}" = true ]; then
    log 'Migration mode: MongoDB only. Parameter import and GenieACS services are intentionally disabled.'
    wait "$supervisor_pid"
    exit $?
fi

log 'Waiting for MongoDB and importing only missing parameter collections...'
if ! /opt/script/bootstrap-parameters.sh --container; then
    log 'ERROR: MongoDB bootstrap failed; GenieACS will not start with partial initialization.'
    if [ -r /data/logs/mongo.log ]; then
        log 'Most recent MongoDB log entries:'
        tail -n 40 /data/logs/mongo.log || true
    fi
    exit 1
fi

# Explicit startup barrier: supervisor priorities alone do not wait for MongoDB
# readiness or bootstrap completion.
for service in genieacs-cwmp genieacs-nbi genieacs-fs genieacs-ui; do
    log "Starting ${service}..."
    if ! startup_result="$(/usr/bin/supervisorctl -c /etc/supervisor/conf.d/supervisord.conf start "$service" 2>&1)"; then
        log "ERROR: ${service} failed to start: ${startup_result}"
        log "Last 80 lines from /data/logs/${service}.log:"
        if [ -r "/data/logs/${service}.log" ]; then
            tail -n 80 "/data/logs/${service}.log" || true
        else
            log 'Service log is not readable; check Docker volume permissions.'
        fi
        exit 1
    fi
    log "$startup_result"
done

log 'MongoDB and GenieACS services started. Existing MongoDB data was preserved.'
wait "$supervisor_pid"
