#!/data/data/com.termux/files/usr/bin/bash
# Download official BlueG R41-4 Linux archives and run local format inspection.
# GitHub release metadata has no published SHA-256 digest for these assets.
# This script does not execute binaries, install plugins, or access production.
set -euo pipefail

OUT_DIR="${1:-$HOME/IndonesiaRoleplay-mysql-r41-4-audit}"
BASE="https://github.com/pBlueG/SA-MP-MySQL/releases/download/R41-4"
STATIC="$OUT_DIR/mysql-R41-4-Debian-static.tar.gz"
DYNAMIC="$OUT_DIR/mysql-R41-4-Debian.tar.gz"
INSPECTOR="${MYSQL_INSPECTOR:-}"

for cmd in curl sha256sum bash; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "Missing $cmd. Install with: pkg install curl coreutils bash" >&2
    exit 2
  }
done
if [[ -z "$INSPECTOR" ]]; then
  echo "Set MYSQL_INSPECTOR to the path of tools/inspect-mysql-r41-4.sh" >&2
  echo "Example: MYSQL_INSPECTOR=./tools/inspect-mysql-r41-4.sh bash $0" >&2
  exit 2
fi
[[ -s "$INSPECTOR" ]] || { echo "Inspector not found: $INSPECTOR" >&2; exit 2; }
bash -n "$INSPECTOR"

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
STATIC="$OUT_DIR/mysql-R41-4-Debian-static.tar.gz"
DYNAMIC="$OUT_DIR/mysql-R41-4-Debian.tar.gz"

download() {
  local name="$1" url="$2" target="$3"
  if [[ -s "$target" ]]; then
    echo "Keeping existing file: $target"
  else
    echo "Downloading official release asset: $name"
    curl --fail --location --retry 3 --connect-timeout 20 --max-time 300 "$url" -o "$target"
  fi
  echo "Local SHA-256 (no upstream digest published):"
  sha256sum "$target"
}

download "mysql-R41-4-Debian-static.tar.gz" "$BASE/mysql-R41-4-Debian-static.tar.gz" "$STATIC"
download "mysql-R41-4-Debian.tar.gz" "$BASE/mysql-R41-4-Debian.tar.gz" "$DYNAMIC"

echo
echo "=== Debian static package ==="
bash "$INSPECTOR" "$STATIC"
echo
echo "=== Debian dynamic package ==="
bash "$INSPECTOR" "$DYNAMIC"

echo
echo "Audit complete. Preserve both local SHA-256 values with the archive files."
echo "No downloaded ELF was executed; ELF format is not runtime compatibility proof."
