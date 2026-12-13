#!/data/data/com.termux/files/usr/bin/bash
# Download, checksum-verify, and inspect official Linux x86 archives.
# This script NEVER executes the downloaded binaries and NEVER contacts Lemehost.
set -euo pipefail

WORK_DIR="${1:-$HOME/IndonesiaRoleplay-artifact-audit}"
OPENMP_URL="https://github.com/openmultiplayer/open.mp/releases/download/v1.6.7.3218/open.mp-linux-x86.tar.gz"
OPENMP_SHA256="0f7bfe70bb68ea780fe24a910b69412046e53d10feb65a9d4a9de8ff1f7f1329"
BCRYPT_URL="https://github.com/Sreyas-Sreelal/samp-bcrypt/releases/download/0.4.2/samp-bcrypt-linux-x86.zip"
BCRYPT_SHA256="c966a29bb6fd18f9e07d0e77d7f5281d4fa011ba5b858ad59bdf85cfbac7823f"

for cmd in curl sha256sum tar unzip file readelf find awk grep; do
  command -v "$cmd" >/dev/null 2>&1 || {
    printf 'Missing command: %s\nInstall with: pkg install curl coreutils tar unzip file binutils findutils gawk\n' "$cmd" >&2
    exit 2
  }
done

mkdir -p "$WORK_DIR"
WORK_DIR="$(cd "$WORK_DIR" && pwd)"
printf 'Workspace: %s\n' "$WORK_DIR"
printf 'Device architecture (informational): %s\n' "$(uname -m)"
printf 'No downloaded executable or shared object will be run.\n\n'

download_verified() {
  local url="$1" expected="$2" output="$3"
  printf 'Downloading %s\n' "$(basename "$output")"
  curl --fail --location --retry 2 --connect-timeout 20 --max-time 300 "$url" -o "$output"
  printf '%s  %s\n' "$expected" "$output" | sha256sum --check -
}

safe_archive_paths() {
  local listing="$1" entry
  while IFS= read -r entry; do
    case "$entry" in
      /*|..|../*|*/../*|*/..) 
        printf 'Unsafe archive path rejected: %s\n' "$entry" >&2
        return 1
        ;;
    esac
  done < "$listing"
}

extract_checked() {
  local archive="$1" dest="$2" listing="$3"
  mkdir -p "$dest"
  case "$archive" in
    *.tar.gz)
      tar -tzf "$archive" > "$listing"
      safe_archive_paths "$listing"
      tar --no-same-owner -xzf "$archive" -C "$dest"
      ;;
    *.zip)
      unzip -Z1 "$archive" > "$listing"
      safe_archive_paths "$listing"
      unzip -q "$archive" -d "$dest"
      ;;
    *)
      printf 'Unsupported archive: %s\n' "$archive" >&2
      return 1
      ;;
  esac
}

inspect_tree() {
  local label="$1" root="$2" report="$3"
  local path description class machine count=0 failures=0
  printf '\n=== %s: ELF inspection ===\n' "$label"
  : > "$report"
  while IFS= read -r -d '' path; do
    description="$(file -b "$path" 2>/dev/null || true)"
    case "$description" in
      *ELF*)
        count=$((count + 1))
        class="$(readelf -h "$path" 2>/dev/null | awk -F: '/Class:/{gsub(/^[ \t]+/,"",$2); print $2; exit}')"
        machine="$(readelf -h "$path" 2>/dev/null | awk -F: '/Machine:/{gsub(/^[ \t]+/,"",$2); print $2; exit}')"
        printf '%s\n  %s\n  Class: %s | Machine: %s\n' "$path" "$description" "$class" "$machine" | tee -a "$report"
        if [[ "$class" != "ELF32" || "$machine" != "Intel 80386" ]]; then
          printf '  WARNING: not the expected ELF32 / Intel 80386 target.\n' | tee -a "$report"
          failures=$((failures + 1))
        fi
        ;;
    esac
  done < <(find "$root" -type f -print0)

  if (( count == 0 )); then
    printf 'FAIL: no ELF binaries found in %s\n' "$label" >&2
    return 1
  fi
  printf 'ELF files: %s; target mismatches: %s\n' "$count" "$failures"
  printf 'Dynamic NEEDED entries (names only; no dependency execution):\n'
  while IFS= read -r -d '' path; do
    if file -b "$path" 2>/dev/null | grep -q ELF; then
      readelf -d "$path" 2>/dev/null | awk '/NEEDED/{print FILENAME ": " $0}' FILENAME="$path" || true
    fi
  done < <(find "$root" -type f -print0)
  return 0
}

OPENMP_ARCHIVE="$WORK_DIR/open.mp-linux-x86.tar.gz"
BCRYPT_ARCHIVE="$WORK_DIR/samp-bcrypt-linux-x86.zip"
download_verified "$OPENMP_URL" "$OPENMP_SHA256" "$OPENMP_ARCHIVE"
download_verified "$BCRYPT_URL" "$BCRYPT_SHA256" "$BCRYPT_ARCHIVE"

extract_checked "$OPENMP_ARCHIVE" "$WORK_DIR/openmp-extracted" "$WORK_DIR/openmp-files.txt"
extract_checked "$BCRYPT_ARCHIVE" "$WORK_DIR/bcrypt-extracted" "$WORK_DIR/bcrypt-files.txt"

inspect_tree "open.mp v1.6.7.3218" "$WORK_DIR/openmp-extracted" "$WORK_DIR/openmp-elf-report.txt"
inspect_tree "samp-bcrypt 0.4.2" "$WORK_DIR/bcrypt-extracted" "$WORK_DIR/bcrypt-elf-report.txt"

printf '\nArchive SHA-256 values:\n'
sha256sum "$OPENMP_ARCHIVE" "$BCRYPT_ARCHIVE"
printf '\nReports and extracted files are in: %s\n' "$WORK_DIR"
printf 'RESULT: inspection only. This does NOT prove Linux host ABI compatibility or plugin runtime loading.\n'
printf 'Do not attempt to run these Linux x86 binaries directly in ordinary Android Termux.\n'
