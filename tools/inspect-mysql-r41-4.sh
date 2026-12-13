#!/usr/bin/env bash
# Inspect a BlueG MySQL R41-4 Linux archive without executing any binary.
set -euo pipefail

usage() {
  echo "Usage: $0 /path/to/mysql-R41-4-linux-archive.(tar.gz|zip)" >&2
  exit 2
}
[[ $# -eq 1 ]] || usage
archive=$1
[[ -f "$archive" ]] || { echo "FAIL: archive not found: $archive" >&2; exit 1; }

command -v file >/dev/null || { echo "FAIL: install 'file' first" >&2; exit 1; }
command -v readelf >/dev/null || { echo "FAIL: install binutils (readelf) first" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

case "$archive" in
  *.tar.gz|*.tgz)
    listing="$tmp/archive-list.txt"
    tar -tzf "$archive" > "$listing"
    while IFS= read -r entry; do
      case "$entry" in
        /*|..|../*|*/../*|*/..)
          echo "FAIL: unsafe archive path: $entry" >&2
          exit 1
          ;;
      esac
    done < "$listing"
    tar --no-same-owner --no-same-permissions -xzf "$archive" -C "$tmp"
    ;;
  *.zip)
    listing="$tmp/archive-list.txt"
    unzip -t "$archive" >/dev/null
    unzip -Z1 "$archive" > "$listing"
    while IFS= read -r entry; do
      case "$entry" in
        /*|..|../*|*/../*|*/..)
          echo "FAIL: unsafe archive path: $entry" >&2
          exit 1
          ;;
      esac
    done < "$listing"
    unzip -q "$archive" -d "$tmp"
    ;;
  *) echo "FAIL: unsupported archive extension (expected .tar.gz, .tgz, or .zip)" >&2; exit 1 ;;
esac

echo "Archive: $archive"
sha256sum "$archive"
echo
echo "Candidate shared libraries:"
find "$tmp" -type f \( -name 'mysql.so' -o -name 'mysql_static.so' -o -name 'log-core.so' \) -print

mapfile -t plugins < <(find "$tmp" -type f \( -name 'mysql.so' -o -name 'mysql_static.so' \) -print)
(("${#plugins[@]}" > 0)) || { echo "FAIL: no MySQL Linux plugin .so found" >&2; exit 1; }

failed=0
for plugin in "${plugins[@]}"; do
  echo
  echo "=== $plugin ==="
  file "$plugin"
  if ! readelf -h "$plugin" | grep -Eq 'Class:[[:space:]]+ELF32'; then
    echo "FAIL: expected ELF32 plugin binary"
    failed=1
  fi
  if ! readelf -h "$plugin" | grep -Eq 'Machine:[[:space:]]+Intel 80386'; then
    echo "FAIL: expected Intel 80386 (x86) machine"
    failed=1
  fi
  echo "Dynamic dependencies (NEEDED):"
  readelf -d "$plugin" 2>/dev/null | grep 'NEEDED' || true
done

echo
echo "=== Companion runtime files ==="
find "$tmp" -type f \( -name 'log-core.so' -o -name 'libmariadb.so*' \) -print
if (("${failed}" != 0)); then
  echo "RESULT: REJECT for an open.mp Linux x86 test package; investigate the ELF mismatch."
  exit 1
fi

echo "RESULT: ELF format is consistent with Linux x86. This is NOT proof of ABI, dependency, plugin-load, or database compatibility."
