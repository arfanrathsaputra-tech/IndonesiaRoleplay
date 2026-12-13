#!/usr/bin/env bash
# Isolated Linux x86 runtime smoke test. Executes only inside disposable GitHub Actions runner.
# Never connects to, uploads to, or modifies BR9LO/Lemehost.
set -euo pipefail

ROOT="${1:-$RUNNER_TEMP/indonesiaroleplay-linux-x86-smoke}"
mkdir -p "$ROOT"
ROOT="$(cd "$ROOT" && pwd)"
OPENMP_URL="https://github.com/openmultiplayer/open.mp/releases/download/v1.6.7.3218/open.mp-linux-x86.tar.gz"
OPENMP_SHA256="0f7bfe70bb68ea780fe24a910b69412046e53d10feb65a9d4a9de8ff1f7f1329"
BCRYPT_URL="https://github.com/Sreyas-Sreelal/samp-bcrypt/releases/download/0.4.2/samp-bcrypt-linux-x86.zip"
BCRYPT_SHA256="c966a29bb6fd18f9e07d0e77d7f5281d4fa011ba5b858ad59bdf85cfbac7823f"
MYSQL_URL="https://github.com/pBlueG/SA-MP-MySQL/releases/download/R41-4/mysql-R41-4-Debian-static.tar.gz"

for cmd in curl sha256sum tar unzip file readelf find python3 timeout grep; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing required command: $cmd" >&2; exit 2; }
done

safe_tar_extract() {
  local archive="$1" dest="$2" listing="$ROOT/archive-paths.txt" entry
  tar -tzf "$archive" > "$listing"
  while IFS= read -r entry; do
    case "$entry" in
      /*|..|../*|*/../*|*/..) echo "Unsafe tar path: $entry" >&2; return 1 ;;
    esac
  done < "$listing"
  mkdir -p "$dest"
  tar --no-same-owner --no-same-permissions -xzf "$archive" -C "$dest"
}

safe_zip_extract() {
  local archive="$1" dest="$2" listing="$ROOT/archive-paths.txt" entry
  unzip -t "$archive" >/dev/null
  unzip -Z1 "$archive" > "$listing"
  while IFS= read -r entry; do
    case "$entry" in
      /*|..|../*|*/../*|*/..) echo "Unsafe zip path: $entry" >&2; return 1 ;;
    esac
  done < "$listing"
  mkdir -p "$dest"
  unzip -q "$archive" -d "$dest"
}

curl --fail --location --retry 3 "$OPENMP_URL" -o "$ROOT/open.mp-linux-x86.tar.gz"
echo "$OPENMP_SHA256  $ROOT/open.mp-linux-x86.tar.gz" | sha256sum --check
curl --fail --location --retry 3 "$BCRYPT_URL" -o "$ROOT/samp-bcrypt-linux-x86.zip"
echo "$BCRYPT_SHA256  $ROOT/samp-bcrypt-linux-x86.zip" | sha256sum --check
curl --fail --location --retry 3 "$MYSQL_URL" -o "$ROOT/mysql-R41-4-Debian-static.tar.gz"
echo "MySQL R41-4 release metadata publishes no upstream SHA-256 digest; recording local digest only."
sha256sum "$ROOT/mysql-R41-4-Debian-static.tar.gz"

safe_tar_extract "$ROOT/open.mp-linux-x86.tar.gz" "$ROOT/openmp"
safe_zip_extract "$ROOT/samp-bcrypt-linux-x86.zip" "$ROOT/bcrypt"
safe_tar_extract "$ROOT/mysql-R41-4-Debian-static.tar.gz" "$ROOT/mysql"

SERVER_BIN="$(find "$ROOT/openmp" -type f -name omp-server -print -quit)"
BCRYPT_SO="$(find "$ROOT/bcrypt" -type f -name samp_bcrypt.so -print -quit)"
MYSQL_SO="$(find "$ROOT/mysql" -type f -name mysql.so -print -quit)"
LOG_CORE="$(find "$ROOT/mysql" -type f -name log-core.so -print -quit)"
test -n "$SERVER_BIN" && test -n "$BCRYPT_SO" && test -n "$MYSQL_SO" && test -n "$LOG_CORE"
SERVER_DIR="$(dirname "$SERVER_BIN")"
PLUGIN_DIR="$SERVER_DIR/plugins"
mkdir -p "$PLUGIN_DIR" "$SERVER_DIR/gamemodes"
cp "$BCRYPT_SO" "$PLUGIN_DIR/samp_bcrypt.so"
cp "$MYSQL_SO" "$PLUGIN_DIR/mysql.so"
cp "$LOG_CORE" "$SERVER_DIR/log-core.so"
cp gamemodes/IndonesiaRoleplay.amx "$SERVER_DIR/gamemodes/IndonesiaRoleplay.amx"

file "$SERVER_BIN" "$PLUGIN_DIR/samp_bcrypt.so" "$PLUGIN_DIR/mysql.so"
for elf in "$SERVER_BIN" "$PLUGIN_DIR/samp_bcrypt.so" "$PLUGIN_DIR/mysql.so"; do
  readelf -h "$elf" | grep -Eq 'Class:[[:space:]]+ELF32'
  readelf -h "$elf" | grep -Eq 'Machine:[[:space:]]+Intel 80386'
done

test -s "$SERVER_DIR/config.json"
python3 - "$SERVER_DIR/config.json" <<'PY'
import json, sys
path = sys.argv[1]
with open(path, encoding="utf-8") as stream:
    config = json.load(stream)
pawn = config.get("pawn")
if not isinstance(pawn, dict):
    raise SystemExit("open.mp config.json has no valid pawn object")
pawn["main_scripts"] = ["IndonesiaRoleplay 1"]
pawn["legacy_plugins"] = ["mysql", "samp_bcrypt"]
network = config.setdefault("network", {})
if not isinstance(network, dict):
    raise SystemExit("open.mp config.json has no valid network object")
network["use_omp_encryption"] = False
with open(path, "w", encoding="utf-8") as stream:
    json.dump(config, stream, indent=4)
    stream.write("\n")
PY

# No mysql.ini is supplied: the gamemode must fail closed without attempting any database connection.
LOG="$ROOT/openmp-runtime-smoke.log"
set +e
start=$SECONDS
(
  cd "$SERVER_DIR"
  LD_LIBRARY_PATH="$SERVER_DIR:$PLUGIN_DIR:${LD_LIBRARY_PATH:-}" \
    timeout --signal=INT --kill-after=5s 12s ./omp-server
) >"$LOG" 2>&1
status=$?
elapsed=$((SECONDS - start))
set -e
cat "$LOG"

if (( elapsed < 8 )); then
  echo "FAIL: open.mp exited before the smoke-test observation window (status $status)." >&2
  exit 1
fi
if grep -Eiq 'error while loading shared libraries|undefined symbol|Failed \(plugins/|could not load plugin|failed to load.*plugin' "$LOG"; then
  echo "FAIL: runtime loader or plugin error detected." >&2
  exit 1
fi
grep -Fq "samp_bcrypt" "$LOG" || { echo "FAIL: BCrypt plugin not mentioned in startup log." >&2; exit 1; }
grep -Eiq "mysql(\.so)?" "$LOG" || { echo "FAIL: MySQL plugin not mentioned in startup log." >&2; exit 1; }
grep -Fq "[IndonesiaRoleplay] FATAL: MySQL unavailable" "$LOG" || {
  echo "FAIL: gamemode did not reach its expected fail-closed no-config path." >&2
  exit 1
}

echo "PASS: open.mp stayed alive, both legacy plugin names appeared in logs, and the gamemode reached its no-database fail-closed path."
echo "LIMIT: this is plugin-load/startup smoke evidence only; no MySQL connection, TLS, BCrypt callback, or in-game auth test was performed."
