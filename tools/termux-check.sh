#!/data/data/com.termux/files/usr/bin/bash
# IndonesiaRoleplay read-only GitHub Actions checker for Termux.
# Does not upload files or change the Lemehost server.
set -u

OWNER="arfanrathsaputra-tech"
REPO="IndonesiaRoleplay"
BRANCH="staging"
WORKFLOW="build-staging.yml"
API="https://api.github.com/repos/$OWNER/$REPO"

for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf 'Missing command: %s. Install with: pkg install curl jq\n' "$cmd" >&2
    exit 2
  fi
done

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

http_code="$(curl -L -sS -o "$tmp" -w '%{http_code}' \
  -H 'Accept: application/vnd.github+json' \
  -H 'X-GitHub-Api-Version: 2022-11-28' \
  "$API/actions/workflows/$WORKFLOW/runs?branch=$BRANCH&per_page=1")" || {
    echo "ERROR: Cannot reach GitHub API (network/DNS/TLS)."
    exit 3
  }

if [ "$http_code" != "200" ]; then
  echo "ERROR: GitHub API returned HTTP $http_code"
  cat "$tmp"
  exit 4
fi

count="$(jq -r '.workflow_runs | length' "$tmp")"
if [ "$count" = "0" ]; then
  echo "WAITING: No build run found for branch $BRANCH yet."
  exit 0
fi

status="$(jq -r '.workflow_runs[0].status // "unknown"' "$tmp")"
conclusion="$(jq -r '.workflow_runs[0].conclusion // "pending"' "$tmp")"
run_number="$(jq -r '.workflow_runs[0].run_number // "?"' "$tmp")"
sha="$(jq -r '.workflow_runs[0].head_sha // "unknown"' "$tmp" | cut -c1-12)"
url="$(jq -r '.workflow_runs[0].html_url // ""' "$tmp")"
created="$(jq -r '.workflow_runs[0].created_at // "unknown"' "$tmp")"

echo "IndonesiaRoleplay CI check"
echo "Branch: $BRANCH"
echo "Run: #$run_number | Commit: $sha"
echo "Started: $created"
echo "Status: $status"
echo "Conclusion: $conclusion"
echo "Details: $url"

if [ "$status" != "completed" ]; then
  echo "INFO: Build is still running."
  exit 0
fi

if [ "$conclusion" = "success" ]; then
  echo "OK: Latest staging build succeeded."
  exit 0
fi

echo "ERROR: Latest staging build did not succeed."
echo "Open the run URL above to inspect the failing step and logs."
exit 1
