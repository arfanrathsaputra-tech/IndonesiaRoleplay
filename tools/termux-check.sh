#!/data/data/com.termux/files/usr/bin/bash
# Read-only GitHub Actions monitor. Never accesses or changes Lemehost.
set -u

OWNER="arfanrathsaputra-tech"
REPO="IndonesiaRoleplay"
BRANCH="staging"
WORKFLOW="build-staging.yml"
API="https://api.github.com/repos/$OWNER/$REPO"
STATE="$HOME/.indonesiaroleplay-notified-runs"

notify() {
  local title="$1"
  local message="$2"
  if command -v termux-notification >/dev/null 2>&1; then
    termux-notification --id 142869 --title "$title" --content "$message" --priority high
  else
    printf 'NOTIFICATION UNAVAILABLE: %s — %s\n' "$title" "$message" >&2
  fi
}

for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf 'Missing command: %s. Install with: pkg install curl jq\n' "$cmd" >&2
    notify "IndonesiaRoleplay monitor error" "Command $cmd is missing. Install it in Termux."
    exit 2
  fi
done

mkdir -p "$HOME"
tmp="$(mktemp)" || exit 2
trap 'rm -f "$tmp"' EXIT

http_code="$(curl --fail-with-body -L -sS --retry 2 --retry-delay 2 \
  --connect-timeout 15 --max-time 45 -o "$tmp" -w '%{http_code}' \
  -H 'Accept: application/vnd.github+json' \
  -H 'X-GitHub-Api-Version: 2022-11-28' \
  "$API/actions/workflows/$WORKFLOW/runs?branch=$BRANCH&per_page=10")" || {
    echo "ERROR: Cannot reach GitHub API (network/DNS/TLS/HTTP)."
    notify "IndonesiaRoleplay: GitHub unreachable" "Termux could not read GitHub Actions. Check network and API availability."
    exit 3
  }

if [ "$http_code" != "200" ]; then
  echo "ERROR: GitHub API returned HTTP $http_code"
  notify "IndonesiaRoleplay: GitHub API error" "GitHub API returned HTTP $http_code."
  exit 4
fi

if ! jq -e '.workflow_runs | type == "array"' "$tmp" >/dev/null 2>&1; then
  echo "ERROR: GitHub API response is not a workflow-runs document."
  notify "IndonesiaRoleplay: invalid API response" "GitHub returned an unexpected response; check API status."
  exit 5
fi

count="$(jq -r '.workflow_runs | length' "$tmp")"
if [ "$count" = "0" ]; then
  echo "WAITING: No build run found for branch $BRANCH yet."
  exit 0
fi

echo "IndonesiaRoleplay CI monitor — branch: $BRANCH"
jq -r '.workflow_runs[0] | "Latest run: #\(.run_number) | status: \(.status) | conclusion: \(.conclusion // "pending") | commit: \(.head_sha[0:12])\n\(.html_url)"' "$tmp"

touch "$STATE"
while IFS=$'\t' read -r run_id run_number conclusion url; do
  [ -n "$run_id" ] || continue
  if ! grep -Fxq "$run_id" "$STATE"; then
    notify "IndonesiaRoleplay: workflow $conclusion" "Build #$run_number on $BRANCH: $conclusion. Open: $url"
    printf '%s\n' "$run_id" >> "$STATE"
    echo "ALERT: notified for run #$run_number ($conclusion)"
  fi
done < <(jq -r '.workflow_runs[] | select(.status == "completed" and .conclusion != "success" and .conclusion != null) | [.id, .run_number, .conclusion, .html_url] | @tsv' "$tmp")

echo "OK: GitHub Actions check completed."
