#!/usr/bin/env bash
set -Eeuo pipefail

case "${1:-}" in
    genieacs-cwmp|genieacs-nbi|genieacs-fs|genieacs-ui) ;;
    *) echo 'Usage: run-genieacs.sh genieacs-{cwmp,nbi,fs,ui}' >&2; exit 2 ;;
esac

config_file=/opt/genieacs/config/genieacs.env
[ -r "$config_file" ] || { echo "Cannot read $config_file" >&2; exit 1; }

# Capture explicitly supplied Docker variables before loading the persisted file.
# They may adjust service tuning, but never override the local MongoDB URL or
# silently rotate the persisted JWT signing secret.
keys=(
    GENIEACS_CWMP_INTERFACE GENIEACS_NBI_INTERFACE GENIEACS_FS_INTERFACE GENIEACS_UI_INTERFACE
    GENIEACS_TIMEOUT GENIEACS_CONNECT_TIMEOUT GENIEACS_RETRY_TIMES GENIEACS_RETRY_SLEEP_MS
    GENIEACS_REBOOT_CONNECTION_REQUEST GENIEACS_CONNECTION_REQUEST_TIMEOUT_MS
    GENIEACS_BULK_MAX_DEVICES GENIEACS_BULK_QUEUE
)
declare -A overrides=()
for key in "${keys[@]}"; do
    if [ -n "${!key:-}" ]; then
        overrides["$key"]="${!key}"
    fi
done

# Parse KEY=VALUE literally (do not source arbitrary config text as shell code).
while IFS= read -r line || [ -n "$line" ]; do
    [[ "$line" =~ ^([a-zA-Z_][a-zA-Z0-9_]*)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"
    value="${BASH_REMATCH[2]}"
    case "$key" in
        GENIEACS_*|NODE_OPTIONS|ACS_MONGO_*) export "$key=$value" ;;
    esac
done < "$config_file"

for key in "${!overrides[@]}"; do
    export "$key=${overrides[$key]}"
done

# MongoDB is embedded and bound to loopback. Do not use any stale legacy
# mongodb:27017 URL stored in an old .env or a persistent config volume.
export GENIEACS_MONGODB_CONNECTION_URL='mongodb://127.0.0.1:27017/genieacs'

# The entrypoint normally guarantees this value exists in the persistent
# config. Fail explicitly (without revealing secrets) if an older/broken image
# skips rendering, rather than leaving a cryptic genieacs-ui spawn error.
if [ "$1" = genieacs-ui ] && [ -z "${GENIEACS_UI_JWT_SECRET:-}" ]; then
    echo '[genieacs-ui] ERROR: GENIEACS_UI_JWT_SECRET missing; expected an auto-generated value in /opt/genieacs/config/genieacs.env' >&2
    exit 1
fi

exec "$1"
