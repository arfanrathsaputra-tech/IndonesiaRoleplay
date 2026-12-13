#!/usr/bin/env bash
# Runs a Pawn-level MySQL R41-4 connectivity/query probe against a disposable CI database.
# Requires the extracted open.mp server tree from linux-x86-runtime-smoke.sh.
set -euo pipefail

ROOT="${1:?usage: linux-x86-mysql-connect-smoke.sh <smoke-root>}"
ROOT="$(cd "$ROOT" && pwd)"
SERVER_BIN="$(find "$ROOT/openmp" -type f -name omp-server -print -quit)"
PROBE_AMX="gamemodes/DatabaseProbe.amx"

for name in IRP_MYSQL_HOST IRP_MYSQL_PORT IRP_MYSQL_USER IRP_MYSQL_PASSWORD IRP_MYSQL_DATABASE; do
  if [[ -z "${!name:-}" ]]; then
    echo "Missing required disposable DB environment variable: $name" >&2
    exit 2
  fi
done

test -n "$SERVER_BIN"
test -s "$PROBE_AMX"
SERVER_DIR="$(dirname "$SERVER_BIN")"
PLUGIN_DIR="$SERVER_DIR/plugins"
mkdir -p "$SERVER_DIR/gamemodes"
cp "$PROBE_AMX" "$SERVER_DIR/gamemodes/DatabaseProbe.amx"

# This file contains CI-only credentials and is never uploaded as an artifact.
cat > "$SERVER_DIR/mysql.ini" <<EOF
hostname = $IRP_MYSQL_HOST
username = $IRP_MYSQL_USER
password = $IRP_MYSQL_PASSWORD
database = $IRP_MYSQL_DATABASE
server_port = $IRP_MYSQL_PORT
EOF
chmod 600 "$SERVER_DIR/mysql.ini"

python3 - "$SERVER_DIR/config.json" <<'PY'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as stream:
    config = json.load(stream)
pawn = config.get("pawn")
if not isinstance(pawn, dict):
    raise SystemExit("open.mp config.json has no valid pawn object")
pawn["main_scripts"] = ["DatabaseProbe 1"]
pawn["legacy_plugins"] = ["mysql"]
with open(path, "w", encoding="utf-8") as stream:
    json.dump(config, stream, indent=4)
    stream.write("\n")
PY

LOG="$ROOT/openmp-mysql-connect-smoke.log"
set +e
(
  cd "$SERVER_DIR"
  LD_LIBRARY_PATH="$SERVER_DIR:$PLUGIN_DIR:${LD_LIBRARY_PATH:-}" \
    timeout --signal=INT --kill-after=5s 18s ./omp-server
) >"$LOG" 2>&1
status=$?
set -e
cat "$LOG"

if grep -Fq "[MYSQL_PROBE] FAIL:" "$LOG"; then
  echo "FAIL: Pawn MySQL connectivity probe reported a failure (server status $status)." >&2
  exit 1
fi
grep -Fq "[MYSQL_PROBE] CONNECTED:" "$LOG" || {
  echo "FAIL: the R41-4 plugin did not establish a database connection." >&2
  exit 1
}
grep -Fq "[MYSQL_PROBE] PASS: SELECT 1 returned 1" "$LOG" || {
  echo "FAIL: the asynchronous SELECT 1 callback did not return the expected value." >&2
  exit 1
}

echo "PASS: R41-4 connected to the disposable database and completed an asynchronous SELECT 1."
echo "LIMIT: this does not test the IndonesiaRoleplay player authentication callbacks, TLS, or production database compatibility."
