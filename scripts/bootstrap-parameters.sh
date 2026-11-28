#!/usr/bin/env bash
set -Eeuo pipefail

# Idempotent, additive-only MongoDB bootstrap. Never use --drop, remove a
# collection, or overwrite a document during application container startup.
check_only=false
inside_container=false

while [ "$#" -gt 0 ]; do
    case "$1" in
        --container) inside_container=true ;;
        --check|--dry-run) check_only=true ;;
        --reapply)
            echo 'ERROR: --reapply was removed: automatic collection replacement is unsafe.' >&2
            exit 2 ;;
        -h|--help)
            echo 'Usage: bootstrap-parameters.sh [--check] [--container]' >&2
            exit 0 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
    shift
done

# Compatibility for existing host-side installation scripts. They can still
# invoke ./scripts/bootstrap-parameters.sh after docker compose up.
if [ "$inside_container" = false ] && [ ! -d /opt/parameter ]; then
    if ! command -v docker >/dev/null 2>&1; then
        echo 'Docker is required for host-side bootstrap; use docker exec genieacs-server ...' >&2
        exit 1
    fi
    cmd=(docker exec genieacs-server /opt/script/bootstrap-parameters.sh --container)
    [ "$check_only" = false ] || cmd+=(--check)
    exec "${cmd[@]}"
fi

parameter_dir="${PARAMETER_DIR:-/opt/parameter}"
[ -d "$parameter_dir" ] || { echo "Parameter directory missing: $parameter_dir" >&2; exit 1; }
command -v mongosh >/dev/null 2>&1 || { echo 'mongosh not installed' >&2; exit 1; }
command -v mongorestore >/dev/null 2>&1 || { echo 'mongorestore not installed' >&2; exit 1; }

mongo=(mongosh --quiet --host 127.0.0.1 --port 27017)
restore=(mongorestore --host 127.0.0.1 --port 27017 --quiet --stopOnError)

echo '[bootstrap] Waiting for MongoDB ping...'
max_wait="${MONGO_INIT_TIMEOUT_SECONDS:-120}"
[[ "$max_wait" =~ ^[0-9]+$ ]] && [ "$max_wait" -ge 1 ] || {
    echo 'MONGO_INIT_TIMEOUT_SECONDS must be a positive integer' >&2; exit 1;
}
ready=false
for ((elapsed=0; elapsed<max_wait; elapsed+=2)); do
    if "${mongo[@]}" --eval 'quit(db.adminCommand({ping:1}).ok === 1 ? 0 : 1)' >/dev/null 2>&1; then
        ready=true
        break
    fi
    # Supervisor may have already declared mongod FATAL. Stop waiting early.
    if command -v supervisorctl >/dev/null 2>&1; then
        mongo_status="$(supervisorctl -c /etc/supervisor/conf.d/supervisord.conf status mongodb 2>/dev/null || true)"
        if [[ "$mongo_status" =~ [[:space:]]FATAL[[:space:]] ]]; then
            echo '[bootstrap] ERROR: Supervisor marked MongoDB FATAL; see /data/logs/mongo.log' >&2
            exit 1
        fi
    fi
    sleep 2
done
[ "$ready" = true ] || { echo '[bootstrap] ERROR: MongoDB not ready; refusing to start GenieACS' >&2; exit 1; }

for collection in config virtualParameters presets provisions; do
    source_file="$parameter_dir/$collection.bson"
    [ -s "$source_file" ] || { echo "[bootstrap] No seed BSON for $collection; skipping"; continue; }

    # This evaluates only a constant, hardcoded collection name, never user input.
    count="$("${mongo[@]}" --eval "print(db.getSiblingDB('genieacs').getCollection('$collection').countDocuments({}))" | tail -n1 | tr -d '\r')" || {
        echo "[bootstrap] ERROR: Cannot inspect $collection; refusing import" >&2; exit 1;
    }
    [[ "$count" =~ ^[0-9]+$ ]] || {
        echo "[bootstrap] ERROR: Invalid MongoDB document count for $collection: $count" >&2; exit 1;
    }
    if [ "$count" -gt 0 ]; then
        echo "[bootstrap] $collection already has $count records; preserving unchanged"
        continue
    fi

    if [ "$check_only" = true ]; then
        echo "[bootstrap] $collection is empty; would import missing seed"
        continue
    fi

    echo "[bootstrap] Importing empty $collection collection (without --drop)..."
    "${restore[@]}" --db genieacs --collection "$collection" "$source_file"
    echo "[bootstrap] $collection restored"
done

echo '[bootstrap] Completed without dropping or replacing existing collections.'
