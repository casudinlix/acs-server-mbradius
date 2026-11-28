#!/usr/bin/env bash
set -Eeuo pipefail

# Container mode runs at every startup. Host mode keeps the existing CLI:
# ./scripts/render-runtime-config.sh .env [install-dir]
if [ "${1:-}" = '--container' ]; then
    runtime_file=/opt/genieacs/config/genieacs.env
    defaults_file=/opt/genieacs-default/genieacs.env
else
    install_dir="${2:-$(pwd)}"
    env_file="${1:-$install_dir/.env}"
    [ -f "$env_file" ] || { echo "Missing environment file: $env_file" >&2; exit 1; }
    # shellcheck disable=SC1090
    set -a
    . "$env_file"
    set +a
    runtime_file="$install_dir/config/genieacs.env"
    defaults_file="$install_dir/config/genieacs.env"
fi

mkdir -p "$(dirname "$runtime_file")"
if [ ! -f "$runtime_file" ]; then
    if [ -f "$defaults_file" ]; then
        cp "$defaults_file" "$runtime_file"
    else
        : > "$runtime_file"
    fi
fi

# Upgrade only two known, repository-shipped legacy URIs. Arbitrary external
# MongoDB URLs are not rewritten, because switching them could hide live data.
legacy_uris=(
    'mongodb://root:rootpassword@mongodb:27017/genieacs?authSource=admin'
    'mongodb://root:rootpassword@127.0.0.1:27017/genieacs?authSource=admin'
)
old_url="$(sed -n 's/^GENIEACS_MONGODB_CONNECTION_URL=//p' "$runtime_file" | head -n1)"
for url in "${legacy_uris[@]}"; do
    if [ "$old_url" = "$url" ]; then
        sed -i 's|^GENIEACS_MONGODB_CONNECTION_URL=.*$|GENIEACS_MONGODB_CONNECTION_URL=mongodb://127.0.0.1:27017/genieacs|' "$runtime_file"
        echo '[runtime] Migrated known legacy MongoDB URL to local embedded MongoDB.'
        old_url='mongodb://127.0.0.1:27017/genieacs'
        break
    fi
done

if [ -n "$old_url" ] && [ "$old_url" != 'mongodb://127.0.0.1:27017/genieacs' ] && [ "$old_url" != 'mongodb://localhost:27017/genieacs' ]; then
    echo '[runtime] ERROR: An external/custom MongoDB URL exists in persisted config.' >&2
    echo '[runtime] Migrate the data first, then change GENIEACS_MONGODB_CONNECTION_URL to mongodb://127.0.0.1:27017/genieacs.' >&2
    exit 1
fi

# Set only missing entries. Do not truncate or replace a populated config file.
add_missing() {
    local key="$1" value="$2"
    if ! grep -q "^${key}=" "$runtime_file"; then
        printf '%s=%s\n' "$key" "$value" >> "$runtime_file"
    fi
}
add_missing GENIEACS_MONGODB_CONNECTION_URL 'mongodb://127.0.0.1:27017/genieacs'
add_missing GENIEACS_CWMP_ACCESS_LOG_FILE /var/log/genieacs/genieacs-cwmp-access.log
add_missing GENIEACS_NBI_ACCESS_LOG_FILE /var/log/genieacs/genieacs-nbi-access.log
add_missing GENIEACS_FS_ACCESS_LOG_FILE /var/log/genieacs/genieacs-fs-access.log
add_missing GENIEACS_UI_ACCESS_LOG_FILE /var/log/genieacs/genieacs-ui-access.log
add_missing GENIEACS_DEBUG_FILE /var/log/genieacs/genieacs-debug.yaml
add_missing GENIEACS_EXT_DIR /opt/genieacs/ext
add_missing NODE_OPTIONS --enable-source-maps
for key in \
    GENIEACS_CWMP_INTERFACE GENIEACS_NBI_INTERFACE GENIEACS_FS_INTERFACE GENIEACS_UI_INTERFACE \
    GENIEACS_TIMEOUT GENIEACS_CONNECT_TIMEOUT GENIEACS_RETRY_TIMES GENIEACS_RETRY_SLEEP_MS \
    GENIEACS_REBOOT_CONNECTION_REQUEST GENIEACS_CONNECTION_REQUEST_TIMEOUT_MS \
    GENIEACS_BULK_MAX_DEVICES GENIEACS_BULK_QUEUE \
    ACS_MONGO_ENABLED ACS_MONGO_CONNECTION ACS_MONGO_DATABASE \
    ACS_MONGO_TENANT_AUTH_COLLECTION ACS_MONGO_STORE_PLAIN_PASSWORD; do
    if [ -n "${!key:-}" ]; then
        add_missing "$key" "${!key}"
    fi
done

# One-command setup: on first boot, create a 256-bit CSPRNG secret and store it
# in the persistent config volume. Never rotate an existing non-empty secret.
# Keep the secret out of logs and the Docker image.
existing_jwt="$(sed -n 's/^GENIEACS_UI_JWT_SECRET=//p' "$runtime_file" | head -n1)"
if [ -z "$existing_jwt" ]; then
    if [ -n "${GENIEACS_UI_JWT_SECRET:-}" ]; then
        jwt_secret="$GENIEACS_UI_JWT_SECRET"
    elif command -v node >/dev/null 2>&1; then
        jwt_secret="$(node -e "process.stdout.write(require('crypto').randomBytes(32).toString('hex'))")"
    elif command -v openssl >/dev/null 2>&1; then
        jwt_secret="$(openssl rand -hex 32)"
    else
        echo '[runtime] ERROR: Cannot create secure JWT secret (need Node.js or openssl).' >&2
        exit 1
    fi
    [ -n "$jwt_secret" ] || { echo '[runtime] ERROR: JWT secret generation failed.' >&2; exit 1; }
    # Remove only empty keys. Do not rotate an existing, non-empty secret.
    sed -i '/^GENIEACS_UI_JWT_SECRET=$/d' "$runtime_file"
    add_missing GENIEACS_UI_JWT_SECRET "$jwt_secret"
    echo '[runtime] Generated and saved missing UI JWT secret in persistent config.'
else
    echo '[runtime] Existing UI JWT secret retained (no rotation).'
fi

if [ "${1:-}" = '--container' ]; then
    chown genieacs:genieacs "$runtime_file"
fi
chmod 600 "$runtime_file"
echo '[runtime] Persistent GenieACS config is ready (existing values retained).'
