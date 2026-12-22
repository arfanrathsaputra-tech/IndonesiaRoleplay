#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
helper="$repo_root/tools/br9lo-termux.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
home="$tmp/home"
config_dir="$home/.config/br9lo"
config="$config_dir/termux.env"
mkdir -p "$config_dir"
chmod 700 "$home" "$home/.config" "$config_dir"

write_config() {
  printf '%s\n' "$1" > "$config"
  chmod 600 "$config"
}

run_check() {
  HOME="$home" bash "$helper" check-config
}

write_config 
# Config data must never be evaluated as shell code.
write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=$(touch "$HOME/pwned")'
if run_check >/dev/null 2>&1; then
  echo "FAIL: shell expression in API key was accepted" >&2
  exit 1
fi
[[ ! -e "$home/pwned" ]] || { echo "FAIL: config content was executed" >&2; exit 1; }

write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=ptlc_TEST_KEY\nBR9LO_API_KEY=ptlc_OTHER'
if run_check >/dev/null 2>&1; then
  echo "FAIL: duplicate key was accepted" >&2
  exit 1
fi

write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=ptlc_TEST_KEY\nUNEXPECTED=value'
if run_check >/dev/null 2>&1; then
  echo "FAIL: unknown key was accepted" >&2
  exit 1
fi

write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=ptlc_TEST_KEY'
chmod 644 "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: group/world-readable config was accepted" >&2
  exit 1
fi
chmod 600 "$config"

mv "$config" "$config.real"
ln -s "$config.real" "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: symlink config was accepted" >&2
  exit 1
fi

# Reject a config file larger than the parser's bounded input.
head -c 4097 /dev/zero > "$config"
chmod 600 "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: oversized config file was accepted" >&2
  exit 1
fi

# Reject an overlong line even when the overall file is below the file-size cap.
{
  printf 'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY='
  head -c 1100 /dev/zero | tr '\0' 'A'
  printf '\n'
} > "$config"
chmod 600 "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: overlong config line was accepted" >&2
  exit 1
fi

# Reject a private config directory with group/other permissions.
chmod 755 "$config_dir"
if run_check >/dev/null 2>&1; then
  echo "FAIL: permissive config directory was accepted" >&2
  exit 1
fi
chmod 700 "$config_dir"

# Reject symlinked parent directories, not only a symlink at the leaf file.
rm -f "$config"
mv "$home/.config" "$home/config-real"
ln -s "$home/config-real" "$home/.config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: symlinked config parent was accepted" >&2
  exit 1
fi

echo "PASS: config parser rejects code execution, duplicate/unknown keys, unsafe permissions, symlinks, oversized files, and overlong lines."
BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=ptlc_TEST_KEY-123'
run_check >/dev/null

# Upload must fail closed before configuration loading or any network request.
if HOME="$home" bash "$helper" upload /dev/null / >/dev/null 2>&1; then
  echo "FAIL: BR9LO upload was not disabled" >&2
  exit 1
fi

# Config data must never be evaluated as shell code.
write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=$(touch "$HOME/pwned")'
if run_check >/dev/null 2>&1; then
  echo "FAIL: shell expression in API key was accepted" >&2
  exit 1
fi
[[ ! -e "$home/pwned" ]] || { echo "FAIL: config content was executed" >&2; exit 1; }

write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=ptlc_TEST_KEY\nBR9LO_API_KEY=ptlc_OTHER'
if run_check >/dev/null 2>&1; then
  echo "FAIL: duplicate key was accepted" >&2
  exit 1
fi

write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=ptlc_TEST_KEY\nUNEXPECTED=value'
if run_check >/dev/null 2>&1; then
  echo "FAIL: unknown key was accepted" >&2
  exit 1
fi

write_config $'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY=ptlc_TEST_KEY'
chmod 644 "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: group/world-readable config was accepted" >&2
  exit 1
fi
chmod 600 "$config"

mv "$config" "$config.real"
ln -s "$config.real" "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: symlink config was accepted" >&2
  exit 1
fi

# Reject a config file larger than the parser's bounded input.
head -c 4097 /dev/zero > "$config"
chmod 600 "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: oversized config file was accepted" >&2
  exit 1
fi

# Reject an overlong line even when the overall file is below the file-size cap.
{
  printf 'BR9LO_SERVER_ID=server123\nBR9LO_API_KEY='
  head -c 1100 /dev/zero | tr '\0' 'A'
  printf '\n'
} > "$config"
chmod 600 "$config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: overlong config line was accepted" >&2
  exit 1
fi

# Reject a private config directory with group/other permissions.
chmod 755 "$config_dir"
if run_check >/dev/null 2>&1; then
  echo "FAIL: permissive config directory was accepted" >&2
  exit 1
fi
chmod 700 "$config_dir"

# Reject symlinked parent directories, not only a symlink at the leaf file.
rm -f "$config"
mv "$home/.config" "$home/config-real"
ln -s "$home/config-real" "$home/.config"
if run_check >/dev/null 2>&1; then
  echo "FAIL: symlinked config parent was accepted" >&2
  exit 1
fi

echo "PASS: config parser rejects code execution, duplicate/unknown keys, unsafe permissions, symlinks, oversized files, and overlong lines."
