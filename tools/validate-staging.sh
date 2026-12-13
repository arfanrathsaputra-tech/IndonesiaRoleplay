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
grep -Fq 'if (!g_LoggedIn[playerid])' "$source_file" || fail "unauthenticated command gate missing"
! grep -q 'SHA256_PassHash' "$source_file" || fail "deprecated SHA-256 password API remains"
pass "authentication source guardrails present"
grep -Fq 'stock FailBcryptSession(playerid)' "$source_file" || fail "BCrypt failure handler missing"
grep -Fq 'stock StartBcryptOperation(playerid, operation)' "$source_file" || fail "BCrypt timeout scheduling missing"
grep -Fq 'public OnBcryptTimeout(playerid, sessionToken, operation)' "$source_file" || fail "BCrypt timeout callback missing"
grep -Fq 'FinishBcryptOperation(targetid, BCRYPT_OPERATION_HASH)' "$source_file" || fail "late hash callback is not guarded"
grep -Fq 'FinishBcryptOperation(targetid, BCRYPT_OPERATION_VERIFY)' "$source_file" || fail "late verify callback is not guarded"
grep -Fq 'if (!bcrypt_hash(playerid,' "$source_file" || fail "bcrypt_hash dispatch result is unchecked"
grep -Fq 'if (!bcrypt_verify(playerid,' "$source_file" || fail "bcrypt_verify dispatch result is unchecked"

grep -Fqi 'password_hash VARCHAR(255)' "$schema_file" || fail "fresh schema must store full encoded BCrypt hashes"
grep -q 'UNIQUE KEY uq_accounts_username' "$schema_file" || fail "username uniqueness constraint missing"
grep -Fq 'MODIFY COLUMN password_hash VARCHAR(255)' database/migrations/001_password_hash_varchar.sql || fail "legacy hash-width migration missing"
pass "account schema constraints present"

if git ls-files | grep -E '(^|/)(mysql[.]ini|[.]env|id_rsa|.*[.](pem|p12|pfx|key))$' >/dev/null; then
  fail "tracked credential or private-key file detected"
fi
pass "no obvious credential/private-key filenames are tracked"

grep -q 'workflow_dispatch:' .github/workflows/build-staging.yml || fail "manual staging build trigger missing"
grep -q 'actions/upload-artifact@v4' .github/workflows/build-staging.yml || fail "build artifact upload missing"
! grep -Eiq 'ftp-action|sftp|scp |rsync .*@|/api/client/servers/.*/power' .github/workflows/build-staging.yml || fail "deployment or server-control command found in compile workflow"
pass "CI remains compile-and-artifact only; no server deployment/control command found"

# Authentication async-failure and stale-session regression guardrails.
grep -Fq 'forward OnQueryError(errorid, const error[], const callback[], const query[], MySQL:handle);' "$source_file" || fail "BlueG R41-4 async query error callback declaration missing"
grep -Fq 'public OnQueryError(errorid, const error[], const callback[], const query[], MySQL:handle)' "$source_file" || fail "async query error handler missing"
grep -Fq 'strcmp(callback, "OnAccountCheck", true)' "$source_file" || fail "account lookup error callback filter missing"
grep -Fq 'strcmp(callback, "OnAccountRegistered", true)' "$source_file" || fail "registration error callback filter missing"
grep -Fq 'g_DatabaseFailed[playerid] = true;' "$source_file" || fail "database failure state is not recorded"
grep -Fq 'if (g_DatabaseFailed[playerid]) return 1;' "$source_file" || fail "failed account lookup is not blocked from registration fallback"
grep -Fq 'IsPlayerConnected(playerid) && g_DatabasePending[playerid] &&' "$source_file" || fail "pending authentication sessions are not guarded"
grep -Fq 'g_SessionToken[playerid]++;' "$source_file" || fail "session token is not advanced on disconnect"
grep -Fq 'g_DatabasePending[targetid] = true;' "$source_file" || fail "registration query pending state is not tracked"
grep -Fq 'g_DatabaseOperation[playerid] == failedOperation' "$source_file" || fail "database errors are not scoped by operation type"
grep -Fq 'g_DatabaseOperation[targetid] = DB_OPERATION_ACCOUNT_REGISTER;' "$source_file" || fail "registration operation state is not tracked"
grep -Fq 'g_DatabaseOperation[playerid] = DB_OPERATION_NONE;' "$source_file" || fail "database operation state is not reset on callback or disconnect"
grep -Fq 'stock FailDatabaseSession(playerid)' "$source_file" || fail "immediate database enqueue failure handler missing"
grep -Fq 'g_RegistrationAwaitingConfirmation[playerid] = true;' "$source_file" || fail "registration confirmation is not deferred until account readback"
grep -Fq 'g_AuthPending[targetid] = true;' "$source_file" || fail "registration persistence does not hold the authentication lock"
grep -Fq 'if (g_RegistrationAwaitingConfirmation[playerid])' "$source_file" || fail "registration readback confirmation guard missing"
! grep -Fq 'Registrasi berhasil. Silakan login.' <(sed -n '/public OnAccountRegistered/,/public OnPasswordVerified/p' "$source_file") || fail "registration success is announced before follow-up SELECT"
test "$(grep -Fc 'if (!mysql_tquery(g_SQL, query,' "$source_file")" -eq 3 || fail "all three authentication query enqueue results must be checked"
grep -Fq 'all same-operation pending sessions may be rejected' docs/AUTHENTICATION_RUNTIME_TEST_PLAN.md || fail "runtime plan must disclose same-operation query failure scope"
! grep -Fq 'one failed auth query currently rejects every connected player' docs/OPENMP_MIGRATION_AUDIT.md || fail "migration audit contains stale global query-error behavior"
pass "async database failure and session-reuse guardrails present"

test -s docs/AUTHENTICATION_RUNTIME_TEST_PLAN.md || fail "authentication runtime test plan missing"
test -s docs/AUTHENTICATION_DATABASE_TLS_AUDIT.md || fail "database TLS security audit missing"
grep -Fq "ssl_enable" docs/AUTHENTICATION_DATABASE_TLS_AUDIT.md || fail "database TLS audit must document R41-4 INI SSL support"
grep -Fq "ssl_ca_file" docs/AUTHENTICATION_DATABASE_TLS_AUDIT.md || fail "database TLS audit must document CA configuration"
grep -Fq "no database TLS handshake has been tested" docs/AUTHENTICATION_DATABASE_TLS_AUDIT.md || fail "database TLS audit must disclose missing runtime evidence"
grep -Fq "AUTH-14 remains blocked" docs/AUTHENTICATION_RUNTIME_TEST_PLAN.md || fail "runtime plan must block unverified database TLS"
for test_id in AUTH-01 AUTH-02 AUTH-03 AUTH-04 AUTH-05 AUTH-06 AUTH-07 AUTH-08 AUTH-09 AUTH-10 AUTH-11 AUTH-12 AUTH-13 AUTH-14 AUTH-15 AUTH-16 AUTH-17 AUTH-18 AUTH-19; do
  grep -Fq "$test_id" docs/AUTHENTICATION_RUNTIME_TEST_PLAN.md || fail "runtime test plan missing $test_id"
done
pass "all 19 authentication runtime scenarios are documented"
test -s docs/ROLEPLAY_CORE_ARCHITECTURE.md || fail "roleplay architecture roadmap missing"
grep -Fq "account owns multiple characters" docs/ROLEPLAY_CORE_ARCHITECTURE.md || fail "character/account separation missing"
grep -Fq "idempotency key" docs/ROLEPLAY_CORE_ARCHITECTURE.md || fail "economic idempotency requirement missing"
grep -Fq "Do not silently invent these rules" docs/ROLEPLAY_CORE_ARCHITECTURE.md || fail "gameplay decision gate missing"
grep -Fq "Lemehost GunGame server" docs/ROLEPLAY_CORE_ARCHITECTURE.md || fail "legacy server safety boundary missing"
pass "roleplay architecture and safety roadmap present"
test -s docs/ACCOUNT_IDENTITY_COLLATION_AUDIT.md || fail "account identity collation audit missing"
grep -Fq "utf8mb4_unicode_ci" docs/ACCOUNT_IDENTITY_COLLATION_AUDIT.md || fail "account collation behavior is undocumented"
grep -Fq "case-only variant" docs/ACCOUNT_IDENTITY_COLLATION_AUDIT.md || fail "case-insensitive identity test missing"
grep -Fq "concurrent registration requests" docs/ACCOUNT_IDENTITY_COLLATION_AUDIT.md || fail "concurrent duplicate account test missing"
grep -Fiq "do not add one implicitly" docs/ACCOUNT_IDENTITY_COLLATION_AUDIT.md || fail "username normalization decision gate missing"
pass "account identity collation audit and test gates present"
test -s docs/OMP_MYSQL_COMPONENT_EVALUATION.md || fail "open.mp MySQL component evaluation missing"
grep -Fq "not a drop-in replacement" docs/OMP_MYSQL_COMPONENT_EVALUATION.md || fail "component API compatibility warning missing"
grep -Fq "VERIFY_IDENTITY" docs/OMP_MYSQL_COMPONENT_EVALUATION.md || fail "TLS identity verification gate missing"
grep -Fq "SHA-256" docs/OMP_MYSQL_COMPONENT_EVALUATION.md || fail "component archive integrity gate missing"
grep -Fq "Do not migrate now" docs/OMP_MYSQL_COMPONENT_EVALUATION.md || fail "component evaluation must not authorize migration"
pass "open.mp MySQL component evaluation and migration safety gates present"
test -s docs/MYSQL_R42_OPENMP_COMPATIBILITY_AUDIT.md || fail "MySQL R42 open.mp compatibility audit missing"
grep -Fq "2920b9dd4d6c64ddbd5c695db03e892b12b4dbc688f5128655027a1a313dc423" docs/MYSQL_R42_OPENMP_COMPATIBILITY_AUDIT.md || fail "R42 Linux release digest missing"
grep -Fq "not approved for adoption yet" docs/MYSQL_R42_OPENMP_COMPATIBILITY_AUDIT.md || fail "R42 adoption gate missing"
grep -Fq "ELF class/machine" docs/MYSQL_R42_OPENMP_COMPATIBILITY_AUDIT.md || fail "R42 binary inspection gate missing"
pass "MySQL R42 compatibility and no-production-migration gates present"
test -s docs/MYSQL_SAMP_RUST_PLUGIN_EVALUATION.md || fail "mysql_samp Rust plugin evaluation missing"
grep -Fq "GPL-3.0" docs/MYSQL_SAMP_RUST_PLUGIN_EVALUATION.md || fail "mysql_samp license review gate missing"
grep -Fq "mysql_connect_file" docs/MYSQL_SAMP_RUST_PLUGIN_EVALUATION.md || fail "R41-4 migration compatibility analysis missing"
grep -Fq "Do not adopt mysql_samp v1.4.1 now" docs/MYSQL_SAMP_RUST_PLUGIN_EVALUATION.md || fail "mysql_samp adoption safety gate missing"
grep -Fq "GPL-3.0 distribution obligations" docs/MYSQL_SAMP_RUST_PLUGIN_EVALUATION.md || fail "mysql_samp distribution obligations are undocumented"
pass "mysql_samp Rust plugin compatibility and license gates present"

test -s tools/inspect-mysql-r41-4.sh || fail "MySQL archive inspection helper missing"
bash -n tools/inspect-mysql-r41-4.sh || fail "MySQL archive inspection helper has invalid shell syntax"
grep -Fq "ELF32" tools/inspect-mysql-r41-4.sh || fail "ELF32 validation missing from MySQL archive helper"
grep -Fq "Intel 80386" tools/inspect-mysql-r41-4.sh || fail "x86 machine validation missing from MySQL archive helper"
! grep -Eiq '^[[:space:]]*(sudo[[:space:]]+)?(install|cp|mv|scp|curl|wget)[[:space:]]' tools/inspect-mysql-r41-4.sh || fail "archive helper contains install, transfer, or download command"
grep -Fiq 'does not establish' docs/MYSQL_R41_4_ARCHIVE_AUDIT.md || fail "archive audit must distinguish ELF inspection from runtime compatibility"
pass "MySQL R41-4 archive audit helper and safety documentation present"

printf '\nAll staging static checks passed. This does not replace runtime plugin, database, or gameplay tests.\n'
