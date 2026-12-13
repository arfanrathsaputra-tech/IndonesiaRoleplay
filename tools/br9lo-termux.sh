#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
umask 077

CONFIG="${HOME}/.config/br9lo/termux.env"
API=""

die() { printf 'ERROR: %s\\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "Install missing command: pkg install $2"; }

setup() {
  pkg update
  pkg install -y curl jq
  mkdir -p "${HOME}/.config/br9lo"
  chmod 700 "${HOME}/.config/br9lo"
  if [[ ! -f "$CONFIG" ]]; then
    cat > "$CONFIG" <<'EOF'
BR9LO_BASE_URL='https://panel.br9lo.com'
BR9LO_SERVER_ID='FILL_SERVER_IDENTIFIER'
BR9LO_API_KEY='FILL_CLIENT_API_KEY'
EOF
    chmod 600 "$CONFIG"
    echo "Edit $CONFIG locally. Never share the API key."
  else
    echo "Config already exists: $CONFIG"
  fi
}

load_config() {
  [[ -f "$CONFIG" ]] || die "Run: $0 setup"
  # shellcheck disable=SC1090
  source "$CONFIG"
  [[ "${BR9LO_BASE_URL:-}" == https://* ]] || die "BR9LO_BASE_URL must use HTTPS"
  [[ -n "${BR9LO_SERVER_ID:-}" && "$BR9LO_SERVER_ID" != "FILL_SERVER_IDENTIFIER" ]] || die "Set BR9LO_SERVER_ID"
  [[ -n "${BR9LO_API_KEY:-}" && "$BR9LO_API_KEY" != "FILL_CLIENT_API_KEY" ]] || die "Set BR9LO_API_KEY"
  need curl curl
  need jq jq
  API="${BR9LO_BASE_URL%/}/api/client/servers/${BR9LO_SERVER_ID}"
}

api() {
  curl --fail --silent --show-error --connect-timeout 15 --max-time 120 \\
    -H "Authorization: Bearer ${BR9LO_API_KEY}" \\
    -H "Accept: application/vnd.pterodactyl.v1+json" "$@"
}

test_access() {
  load_config
  api "$API" | jq '{name:.attributes.name,identifier:.attributes.identifier,status:.attributes.status}'
}

list_dir() {
  load_config
  api -G "$API/files/list" --data-urlencode "directory=${1:-/}" |
    jq -r '.data[] | [.attributes.is_file, (.attributes.size // 0), .attributes.name] | @tsv' |
    awk -F '\\t' '{kind=($1=="true" ? "FILE" : "DIR "); printf "%-5s %10s  %s\\n",kind,$2,$3}'
}

read_file() {
  load_config
  [[ -n "${1:-}" ]] || die "Usage: $0 read /server.cfg"
  api -G "$API/files/contents" --data-urlencode "file=$1"
}

download_file() {
  load_config
  local remote="${1:-}" dest="${2:-}" signed
  [[ -n "$remote" ]] || die "Usage: $0 download /server.cfg [local-path]"
  if [[ -z "$dest" ]]; then
    if [[ -d "${HOME}/storage/downloads" ]]; then
      dest="${HOME}/storage/downloads/$(basename "$remote")"
    else
      dest="${HOME}/$(basename "$remote")"
    fi
  fi
  mkdir -p "$(dirname "$dest")"
  signed="$(api -G "$API/files/download" --data-urlencode "file=$remote" | jq -er '.attributes.url')"
  curl --fail --location --silent --show-error --connect-timeout 15 --max-time 300 "$signed" -o "$dest"
  echo "Saved: $dest"
  sha256sum "$dest"
}

upload_file() {
  load_config
  local localfile="${1:-}" remote_dir="${2:-/}" signed confirm
  [[ -f "$localfile" ]] || die "Usage: $0 upload /local/file /target-folder"
  printf 'Server: %s\\nTarget folder: %s\\nLocal file: %s\\n' "$BR9LO_SERVER_ID" "$remote_dir" "$localfile"
  echo "WARNING: this writes a file to the BR9LO server. Back up first."
  read -r -p "Type UPLOAD-BR9LO to continue: " confirm
  [[ "$confirm" == "UPLOAD-BR9LO" ]] || die "Upload cancelled"
  signed="$(api -G "$API/files/upload" --data-urlencode "directory=$remote_dir" | jq -er '.attributes.url')"
  curl --fail --silent --show-error --connect-timeout 15 --max-time 600 -F "files=@${localfile}" "$signed"
  echo
  echo "Upload request finished. Verify with: $0 list $remote_dir"
}

case "${1:-}" in
  setup) setup ;;
  test) test_access ;;
  list) shift; list_dir "${1:-/}" ;;
  read) shift; read_file "${1:-}" ;;
  download) shift; download_file "${1:-}" "${2:-}" ;;
  upload) shift; upload_file "${1:-}" "${2:-/}" ;;
  *)
    cat <<EOF
BR9LO Termux helper:
  $0 setup
  $0 test
  $0 list [/folder]
  $0 read /path/file
  $0 download /path/file [local-path]
  $0 upload /local/file /target-folder

Android storage permission: run termux-setup-storage separately.
This script never deletes files, edits config, imports SQL, or restarts the server.
EOF
    ;;
esac
