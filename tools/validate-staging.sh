#!/usr/bin/env bash
# Static safety checks for the IndonesiaRoleplay staging repository.
set -euo pipefail

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
pass() { printf 'PASS: %s\n' "$1"; }

test -s gamemodes/IndonesiaRoleplay.pwn || fail "gamemode source missing"
test -s database/indonesiaroleplay.sql || fail "fresh-install SQL schema missing"
test -s database/migrations/001_password_hash_varchar.sql || fail "account hash migration missing"
test -s mysql.ini.example || fail "database config template missing"
pass "required source, schema, migration and config template exist"

source_file=gamemodes/IndonesiaRoleplay.pwn
schema_file=database/indonesiaroleplay.sql

grep -q '#include <open.mp>' "$source_file" || fail "open.mp include missing"
grep -q '#include <a_mysql>' "$source_file" || fail "BlueG MySQL include missing"
grep -q '#include <samp_bcrypt>' "$source_file" || fail "BCrypt include missing"
grep -q 'bcrypt_hash(' "$source_file" || fail "BCrypt registration hashing missing"
grep -q 'bcrypt_verify(' "$source_file" || fail "BCrypt login verification missing"
grep -q 'g_SessionToken' "$source_file" || fail "async session-token guard missing"
grep -q 'if (!g_LoggedIn\[playerid\])' "$source_file" || fail "unauthenticated command gate missing"
! grep -q 'SHA256_PassHash' "$source_file" || fail "deprecated SHA-256 password API remains"
pass "authentication source guardrails present"

grep -Eiq 'password_hash[[:space:]]+VARCHAR\\(255\\)' "$schema_file" || fail "fresh schema must store full encoded BCrypt hashes"
grep -q 'UNIQUE KEY uq_accounts_username' "$schema_file" || fail "username uniqueness constraint missing"
grep -q 'MODIFY COLUMN password_hash VARCHAR(255)' database/migrations/001_password_hash_varchar.sql || fail "legacy hash-width migration missing"
pass "account schema constraints present"

if git ls-files | grep -E '(^|/)(mysql\\.ini|\\.env|id_rsa|.*\\.(pem|p12|pfx|key))$' >/dev/null; then
  fail "tracked credential or private-key file detected"
fi
pass "no obvious credential/private-key filenames are tracked"

grep -q 'workflow_dispatch:' .github/workflows/build-staging.yml || fail "manual staging build trigger missing"
grep -q 'actions/upload-artifact@v4' .github/workflows/build-staging.yml || fail "build artifact upload missing"
! grep -Eiq 'ftp-action|sftp|scp |rsync .*@|/api/client/servers/.*/power' .github/workflows/build-staging.yml || fail "deployment or server-control command found in compile workflow"
pass "CI remains compile-and-artifact only; no server deployment/control command found"

printf '\nAll staging static checks passed. This does not replace runtime plugin, database, or gameplay tests.\n'
