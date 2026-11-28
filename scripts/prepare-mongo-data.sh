#!/usr/bin/env bash
set -Eeuo pipefail

# Run BEFORE supervisord/mongod. Fix only Unix ownership/mode metadata on
# MongoDB's persistent storage; never modify or delete database contents.
log() { printf '[mongo-preflight] %s\n' "$*"; }
fail() { log "ERROR: $*" >&2; exit 1; }

data_dir="${MONGO_DATA_DIR:-/data/db}"
mongo_user="${MONGO_SERVICE_USER:-mongodb}"
auto_fix="${MONGO_AUTO_FIX_PERMISSIONS:-true}"
case "$auto_fix" in
    true|false) ;;
    *) fail "MONGO_AUTO_FIX_PERMISSIONS must be true or false (got '$auto_fix')." ;;
esac

id -u "$mongo_user" >/dev/null 2>&1 || fail "MongoDB service user '$mongo_user' not found."
command -v runuser >/dev/null 2>&1 || fail 'runuser is required for MongoDB permissions checks.'
[ ! -L "$data_dir" ] || fail "MongoDB data path is a symbolic link: $data_dir"
[ -d "$data_dir" ] || fail "MongoDB data directory does not exist: $data_dir"

mongo_uid="$(id -u "$mongo_user")"
mongo_gid="$(id -g "$mongo_user")"
log "Inspecting $data_dir for MongoDB UID:GID $mongo_uid:$mongo_gid"

# Never traverse symlinks or nested mounts when changing ownership. Unexpected
# symlinks are a stop condition, because this is supposed to be MongoDB storage.
link="$(find "$data_dir" -xdev -type l -print -quit)"
[ -z "$link" ] || fail "Unexpected symbolic link in MongoDB data: $link. Inspect manually; no changes made."

metadata="$data_dir/storage.bson"
if [ -e "$metadata" ]; then
    [ -f "$metadata" ] || fail "MongoDB metadata is not a regular file: $metadata"
    [ -s "$metadata" ] || fail "MongoDB metadata is empty: $metadata. Refusing startup to protect existing data."
else
    # In an empty directory, mongod may create storage.bson for the first time.
    # An occupied directory without metadata could be an incorrect bind mount,
    # partially copied files, or a damaged database. Never initialize over it.
    existing_entry="$(find "$data_dir" -mindepth 1 -maxdepth 1 -print -quit)"
    if [ -n "$existing_entry" ]; then
        fail "storage.bson is missing but $data_dir is not empty ($existing_entry). Refusing to create a new database over existing files. Verify the host bind mount and backup."
    fi
    log 'Empty data directory: safe for MongoDB first-run initialization.'
fi

# Image-build ownership is hidden by a host bind mount. Only change entries
# whose UID/GID is wrong, and only when requested. MongoDB may have thousands
# of data/index/journal files; do not chown -R blindly on every container boot.
mismatch="$(find "$data_dir" -xdev \( ! -uid "$mongo_uid" -o ! -gid "$mongo_gid" \) -print -quit)"
if [ -n "$mismatch" ]; then
    [ "$auto_fix" = true ] || fail "Wrong owner/group in $data_dir ($mismatch). Auto-fix disabled; expected UID:GID $mongo_uid:$mongo_gid."
    log "Repairing mismatched UID/GID (metadata only, preserving BSON/WiredTiger bytes)..."
    find "$data_dir" -xdev \( ! -uid "$mongo_uid" -o ! -gid "$mongo_gid" \) \
        -exec chown --no-dereference "$mongo_uid:$mongo_gid" {} +
fi

# MongoDB needs owner rwx on directories and rw on storage files. Add only
# owner bits where missing; never broaden group/other permissions.
missing_dir_perms="$(find "$data_dir" -xdev -type d ! -perm -u+rwx -print -quit)"
missing_file_perms="$(find "$data_dir" -xdev -type f ! -perm -u+rw -print -quit)"
if [ -n "$missing_dir_perms" ] || [ -n "$missing_file_perms" ]; then
    [ "$auto_fix" = true ] || fail 'MongoDB storage has inaccessible owner permissions; auto-fix is disabled.'
    log 'Restoring required owner-only read/write/traverse permission bits...'
    find "$data_dir" -xdev -type d ! -perm -u+rwx -exec chmod u+rwx {} +
    find "$data_dir" -xdev -type f ! -perm -u+rw -exec chmod u+rw {} +
fi

runuser -u "$mongo_user" -- test -r "$data_dir" || fail "$mongo_user cannot read $data_dir"
runuser -u "$mongo_user" -- test -w "$data_dir" || fail "$mongo_user cannot write $data_dir"
runuser -u "$mongo_user" -- test -x "$data_dir" || fail "$mongo_user cannot traverse $data_dir"
if [ -f "$metadata" ]; then
    runuser -u "$mongo_user" -- test -r "$metadata" || fail "$mongo_user cannot read $metadata; check ACLs or storage permissions"
    runuser -u "$mongo_user" -- test -w "$metadata" || fail "$mongo_user cannot write $metadata; check ACLs or storage permissions"
    log 'Existing storage.bson is readable and writable by MongoDB.'
fi
log 'Storage preflight passed. No data files were reset, replaced, or deleted.'
