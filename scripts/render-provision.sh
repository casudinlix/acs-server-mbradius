#!/bin/sh
set -eu

# Container mode uses environment variables injected by Compose; never touches
# MongoDB. A missing credential simply skips this optional template.
if [ "${1:-}" = '--container' ]; then
    if [ -z "${PROVISION_ACS_URL:-}" ] || [ -z "${PROVISION_ACS_USER:-}" ] || \
       [ -z "${PROVISION_ACS_PASS:-}" ] || [ -z "${PROVISION_CONN_REQ_USER:-}" ] || \
       [ -z "${PROVISION_CONN_REQ_PASS:-}" ]; then
        echo '[provision] Optional template skipped (PROVISION_* variables not fully supplied).'
        exit 0
    fi
    env_file='-'
    template_file=/opt/genieacs-default/Provision_Auto_Ganti_Nama_Wifi.sample.txt
    output_file=/opt/genieacs/runtime/Provision_Auto_Ganti_Nama_Wifi.txt
else
    env_file="${1:-}"
    template_file="${2:-Provision_Auto_Ganti_Nama_Wifi.sample.txt}"
    output_file="${3:-Provision_Auto_Ganti_Nama_Wifi.txt}"
    if [ -z "$env_file" ]; then
        if [ -f ./.env ]; then env_file=./.env; else env_file=./.env.example; fi
    fi
    [ -f "$env_file" ] || { echo "Missing env file: $env_file" >&2; exit 1; }
    # shellcheck disable=SC1090
    set -a
    . "$env_file"
    set +a
fi

[ -f "$template_file" ] || { echo "Missing template file: $template_file" >&2; exit 1; }

# Keep sed delimiters safe, including pipes and backslashes.
escape_sed() { printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g' -e 's/"/\\"/g'; }

acs_url="$(escape_sed "${PROVISION_ACS_URL:-}")"
acs_user="$(escape_sed "${PROVISION_ACS_USER:-}")"
acs_pass="$(escape_sed "${PROVISION_ACS_PASS:-}")"
conn_req_user="$(escape_sed "${PROVISION_CONN_REQ_USER:-}")"
conn_req_pass="$(escape_sed "${PROVISION_CONN_REQ_PASS:-}")"

umask 077
mkdir -p "$(dirname "$output_file")"
sed \
    -e "s|__PROVISION_ACS_URL__|$acs_url|g" \
    -e "s|__PROVISION_ACS_USER__|$acs_user|g" \
    -e "s|__PROVISION_ACS_PASS__|$acs_pass|g" \
    -e "s|__PROVISION_CONN_REQ_USER__|$conn_req_user|g" \
    -e "s|__PROVISION_CONN_REQ_PASS__|$conn_req_pass|g" \
    "$template_file" > "$output_file"
chmod 600 "$output_file"
echo "[provision] Generated $output_file; not imported into MongoDB."
