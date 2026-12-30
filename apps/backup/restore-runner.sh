#!/usr/bin/env bash
set -euo pipefail

SVC="${1:?usage: $0 <service> [snapshot]}"
SNAP="${2:-latest}"
MANIFEST="${RESTORE_MANIFEST:-./restore.yml}"
LOCK="/tmp/restore-${SVC}.lock"

exec 9>"$LOCK"
flock -n 9 || { echo "Restore already running for $SVC" >&2; exit 1; }

eval "$(python3 - "$MANIFEST" "$SVC" <<'PY'
import shlex, sys, yaml
cfg = yaml.safe_load(open(sys.argv[1]))["services"][sys.argv[2]]
for k in ("container", "volume", "restore_dir", "db_snapshot_rel", "uid", "gid", "stop_timeout"):
    print(f"CFG_{k.upper()}={shlex.quote(str(cfg[k]))}")
print(f"CFG_HEALTH_CMD={shlex.quote(cfg.get('health_cmd', ''))}")
PY
)"

# 1. Pull snapshot into staging restore_dir via resticprofile
docker compose exec -T backup resticprofile --config /resticprofile/profiles.yaml \
  --name "$SVC" restore "$SNAP"

# Locate restored tree inside CFG_RESTORE_DIR
SRC_TREE="$(find "$CFG_RESTORE_DIR" -type d -path "*/src/${SVC}" | head -n 1)"
DB_SNAP="$(find "$CFG_RESTORE_DIR" -type f -path "*/${CFG_DB_SNAPSHOT_REL}" | head -n 1)"
[ -d "$SRC_TREE" ] && [ -s "$DB_SNAP" ] || { echo "Restored payload incomplete" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# 2. Stop container
docker stop --time "$CFG_STOP_TIMEOUT" "$CFG_CONTAINER"

# 3. Pre-restore rollback archive
docker run --rm -v "${CFG_VOLUME}:/vol:ro" -v "${STAGE}:/out:rw" \
  alpine:3.20 tar -czf /out/rollback.tar.gz -C /vol .

# 4. Inject restored files into the volume
if ! docker run --rm \
  -v "${CFG_VOLUME}:/target:rw" \
  -v "${SRC_TREE}:/src_tree:ro" \
  -v "${DB_SNAP}:/snap/db.sqlite3:ro" \
  -e "UID_GID=${CFG_UID}:${CFG_GID}" \
  -e "DB_REL=${CFG_DB_SNAPSHOT_REL#*/}" \
  alpine:3.20 sh -eu -c '
    find /target -mindepth 1 -maxdepth 1 ! -name "log" -exec rm -rf {} +
    cp -a /src_tree/. /target/
    rm -f "/target/${DB_REL}" "/target/${DB_REL}-wal" "/target/${DB_REL}-shm"
    mkdir -p "$(dirname "/target/${DB_REL}")"
    cp -f /snap/db.sqlite3 "/target/${DB_REL}"
    chown -R "$UID_GID" /target
  '; then
  echo "Inject failed; rolling back $CFG_VOLUME" >&2
  docker run --rm -v "${CFG_VOLUME}:/target:rw" -v "${STAGE}/rollback.tar.gz:/bak.tar.gz:ro" \
    alpine:3.20 sh -eu -c 'rm -rf /target/* && tar -xzf /bak.tar.gz -C /target'
  docker start "$CFG_CONTAINER"
  exit 1
fi

# 5. Start container and verify
docker start "$CFG_CONTAINER"
sleep 3
if [ -n "$CFG_HEALTH_CMD" ]; then
  if ! docker exec "$CFG_CONTAINER" sh -c "$CFG_HEALTH_CMD"; then
    echo "Health check failed; rolling back $CFG_VOLUME" >&2
    docker stop --time "$CFG_STOP_TIMEOUT" "$CFG_CONTAINER"
    docker run --rm -v "${CFG_VOLUME}:/target:rw" -v "${STAGE}/rollback.tar.gz:/bak.tar.gz:ro" \
      alpine:3.20 sh -eu -c 'rm -rf /target/* && tar -xzf /bak.tar.gz -C /target'
    docker start "$CFG_CONTAINER"
    exit 1
  fi
fi

echo "Restored and started $CFG_CONTAINER from snapshot $SNAP"