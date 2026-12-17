#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
umask 077

CONFIG="${HOME}/.config/br9lo/termux.env"
CONFIG_MAX_BYTES=4096
CONFIG_MAX_LINE_CHARS=1024
API=""

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "Install missing command: pkg install $2"; }

setup() {
  pkg update
  pkg install -y curl jq
  mkdir -p "${HOME}/.config/br9lo"
  chmod 700 "${HOME}/.config/br9lo"
  if [[ ! -f "$CONFIG" ]]; then
    cat > "$CONFIG" <<'EOF'
BR9LO_SERVER_ID=FILL_SERVER_IDENTIFIER
BR9LO_API_KEY=FILL_CLIENT_API_KEY
EOF
    chmod 600 "$CONFIG"
    echo "Edit $CONFIG locally. Never share the API key."
  else
    echo "Config already exists: $CONFIG"
  fi
}

load_config() {
  [[ -f "$CONFIG" && ! -L "$CONFIG" ]] || die "Config must be a regular, non-symlink file. Run: $0 setup"
  local config_home="${HOME}/.config"
  local config_dir="${HOME}/.config/br9lo"
  local owner mode permissions line key value config_size
  [[ -d "$config_home" && ! -L "$config_home" ]] || die "Config parent must be a real directory"
  [[ -d "$config_dir" && ! -L "$config_dir" ]] || die "Config directory must be a real, non-symlink directory"
  owner="$(stat -c '%u' "$config_home")" || die "Cannot inspect config parent ownership"
  [[ "$owner" == "$(id -u)" ]] || die "Config parent must be owned by the current Termux user"
  mode="$(stat -c '%a' "$config_home")" || die "Cannot inspect config parent permissions"
  [[ "$mode" =~ ^[0-7]{3,4}$ ]] || die "Cannot validate config parent permissions"
  permissions=$((8#$mode))
  (( (permissions & 022) == 0 )) || die "Config parent must not be group/world writable"
  owner="$(stat -c '%u' "$config_dir")" || die "Cannot inspect config directory ownership"
  [[ "$owner" == "$(id -u)" ]] || die "Config directory must be owned by the current Termux user"
  mode="$(stat -c '%a' "$config_dir")" || die "Cannot inspect config directory permissions"
  [[ "$mode" =~ ^[0-7]{3,4}$ ]] || die "Cannot validate config directory permissions"
  permissions=$((8#$mode))
  (( (permissions & 077) == 0 )) || die "Config directory permissions are too broad; run chmod 700 $config_dir"
  config_size="$(stat -c '%s' "$CONFIG")" || die "Cannot inspect config size"
  (( config_size <= CONFIG_MAX_BYTES )) || die "Config file exceeds ${CONFIG_MAX_BYTES} bytes"
  owner="$(stat -c '%u' "$CONFIG")" || die "Cannot inspect config ownership"
  mode="$(stat -c '%a' "$CONFIG")" || die "Cannot inspect config permissions"
  [[ "$owner" == "$(id -u)" ]] || die "Config must be owned by the current Termux user"
  [[ "$mode" =~ ^[0-7]{3,4}$ ]] || die "Cannot validate config permissions"
  permissions=$((8#$mode))
  (( (permissions & 077) == 0 )) || die "Config permissions are too broad; run chmod 600 $CONFIG"

  BR9LO_SERVER_ID=""
  BR9LO_API_KEY=""
  local seen_server=0 seen_key=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%
    [[ "$line" == *=* ]] || die "Malformed config line"
    key="${line%%=*}"
    value="${line#*=}"
    if [[ "$value" == \'*\' ]]; then
      value="${value:1:${#value}-2}"
    elif [[ "$value" == \"*\" ]]; then
      value="${value:1:${#value}-2}"
    elif [[ "$value" == \'* || "$value" == *\' || "$value" == \"* || "$value" == *\" ]]; then
      die "Malformed quoted config value"
    fi
    case "$key" in
      BR9LO_SERVER_ID)
        (( seen_server == 0 )) || die "Duplicate BR9LO_SERVER_ID"
        seen_server=1
        BR9LO_SERVER_ID="$value"
        ;;
      BR9LO_API_KEY)
        (( seen_key == 0 )) || die "Duplicate BR9LO_API_KEY"
        seen_key=1
        BR9LO_API_KEY="$value"
        ;;
      *)
        die "Unknown config key"
        ;;
    esac
  done < "$CONFIG"

  [[ "$seen_server" -eq 1 && "$BR9LO_SERVER_ID" =~ ^[A-Za-z0-9]+$ ]] || die "Set a valid BR9LO_SERVER_ID"
  [[ "$seen_key" -eq 1 && "$BR9LO_API_KEY" =~ ^[A-Za-z0-9._-]+$ ]] || die "Set a valid BR9LO_API_KEY"
  need curl curl
  need jq jq
  API="https://panel.br9lo.com/api/client/servers/${BR9LO_SERVER_ID}"
}

api() {
  curl --fail --silent --show-error --proto '=https' --tlsv1.2 \
    --connect-timeout 15 --max-time 120 \
    -H "Authorization: Bearer ${BR9LO_API_KEY}" \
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
    awk -F '\t' '{kind=($1=="true" ? "FILE" : "DIR "); printf "%-5s %10s  %s\n",kind,$2,$3}'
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
  curl --fail --silent --show-error --proto '=https' --tlsv1.2 \
    --connect-timeout 15 --max-time 600 -F "files=@${localfile}" "$signed"
  echo
  echo "Upload request finished. Verify with: $0 list $remote_dir"
}

case "${1:-}" in
  setup) setup ;;
  check-config) load_config; echo "Config syntax and local permissions are valid." ;;
  test) test_access ;;
  list) shift; list_dir "${1:-/}" ;;
  upload) shift; upload_file "${1:-}" "${2:-/}" ;;
  *)
    cat <<EOF
BR9LO Termux helper:
  $0 setup
  $0 check-config
  $0 test
  $0 list [/folder]
  $0 upload /local/file /target-folder

The helper does not expose file-content read or download commands.
Android storage permission: run termux-setup-storage separately.
This script never deletes files, edits config, imports SQL, or restarts the server.
EOF
    ;;
esac
\r'}"
    (( ${#line} <= CONFIG_MAX_LINE_CHARS )) || die "Config line exceeds ${CONFIG_MAX_LINE_CHARS} characters"
    [[ -z "$line" || "$line" == \#* ]] && continue
    [[ "$line" == *=* ]] || die "Malformed config line"
    key="${line%%=*}"
    value="${line#*=}"
    if [[ "$value" == \'*\' ]]; then
      value="${value:1:${#value}-2}"
    elif [[ "$value" == \"*\" ]]; then
      value="${value:1:${#value}-2}"
    elif [[ "$value" == \'* || "$value" == *\' || "$value" == \"* || "$value" == *\" ]]; then
      die "Malformed quoted config value"
    fi
    case "$key" in
      BR9LO_SERVER_ID)
        (( seen_server == 0 )) || die "Duplicate BR9LO_SERVER_ID"
        seen_server=1
        BR9LO_SERVER_ID="$value"
        ;;
      BR9LO_API_KEY)
        (( seen_key == 0 )) || die "Duplicate BR9LO_API_KEY"
        seen_key=1
        BR9LO_API_KEY="$value"
        ;;
      *)
        die "Unknown config key"
        ;;
    esac
  done < "$CONFIG"

  [[ "$seen_server" -eq 1 && "$BR9LO_SERVER_ID" =~ ^[A-Za-z0-9]+$ ]] || die "Set a valid BR9LO_SERVER_ID"
  [[ "$seen_key" -eq 1 && "$BR9LO_API_KEY" =~ ^[A-Za-z0-9._-]+$ ]] || die "Set a valid BR9LO_API_KEY"
  need curl curl
  need jq jq
  API="https://panel.br9lo.com/api/client/servers/${BR9LO_SERVER_ID}"
}

api() {
  curl --fail --silent --show-error --proto '=https' --tlsv1.2 \
    --connect-timeout 15 --max-time 120 \
    -H "Authorization: Bearer ${BR9LO_API_KEY}" \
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
    awk -F '\t' '{kind=($1=="true" ? "FILE" : "DIR "); printf "%-5s %10s  %s\n",kind,$2,$3}'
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
  curl --fail --silent --show-error --proto '=https' --tlsv1.2 \
    --connect-timeout 15 --max-time 600 -F "files=@${localfile}" "$signed"
  echo
  echo "Upload request finished. Verify with: $0 list $remote_dir"
}

case "${1:-}" in
  setup) setup ;;
  check-config) load_config; echo "Config syntax and local permissions are valid." ;;
  test) test_access ;;
  list) shift; list_dir "${1:-/}" ;;
  upload) shift; upload_file "${1:-}" "${2:-/}" ;;
  *)
    cat <<EOF
BR9LO Termux helper:
  $0 setup
  $0 check-config
  $0 test
  $0 list [/folder]
  $0 upload /local/file /target-folder

The helper does not expose file-content read or download commands.
Android storage permission: run termux-setup-storage separately.
This script never deletes files, edits config, imports SQL, or restarts the server.
EOF
    ;;
esac
