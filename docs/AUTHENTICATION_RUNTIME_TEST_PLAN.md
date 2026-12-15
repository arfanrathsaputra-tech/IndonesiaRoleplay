# Authentication runtime verification plan

Status: authentication scenarios AUTH-01 through AUTH-19 remain planned and unpassed. Linux x86 plugin startup and MySQL R41-4 disposable-database connectivity are verified by PR #36 CI run #49089673131; those probes do not execute authentication scenarios. Its 15 Python and 7 Lua IPC codec tests validate only local frame encoding/decoding, not player or dialog runtime behavior.
Last reviewed: 2026-12-13

Registration success is reported only after the follow-up account SELECT returns the newly stored hash. The authentication-pending flag remains set across the INSERT and readback so repeated dialog responses cannot dispatch duplicate registrations. An INSERT acknowledgement alone is not presented as completed registration; AUTH-18 verifies fail-closed behavior if the follow-up read fails.

## Scope and safety

Run only on an isolated disposable open.mp staging instance with a dedicated test database and test accounts. Do not point tests at BR9LO production or Lemehost. Take and verify a database backup before destructive test cases. Do not place credentials, connection strings, password values, or full SQL statements in test logs.

CI evidence is split into separate gates:

- [CI run #88](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49074630625) passed the compile/static-validation job and isolated Linux x86 runtime smoke job. The runtime log shows open.mp v1.6.7.3218 stayed alive, loaded MySQL R41-4 and samp-bcrypt, and reached its no-database fail-closed path.
- [PR #34 baseline CI run](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49075117617) passed both jobs. After PR #34 was merged, [push CI run #49087812343](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49087812343) also completed successfully: the compile/static-validation job and isolated Linux x86 runtime job both passed, including the dialog fixture compile and MySQL R41-4 asynchronous `SELECT 1` against disposable MariaDB. The intervening PR run #49087770812 was cancelled by workflow concurrency; it is not counted as a failed test.

These results prove plugin startup and a disposable database connectivity/query path. They do not prove the real account schema, BCrypt callbacks, TLS, a live client dialog round-trip, or any player authentication scenario. Keep all AUTH-01..AUTH-19 statuses unpassed until those scenarios are executed with a controlled client harness. Current harness research and candidate evaluation are recorded in `AUTHENTICATION_HEADLESS_CLIENT_HARNESS_AUDIT.md`. The Python and Lua reference IPC codecs validate delimiter-safe local framing only; they are not wired to a game client and do not constitute dialog round-trip evidence. PR #36 CI run #49089673131 passed both suites, including a shared golden frame test. The disposable dialog fixture was compiled but has not received a live client response.

## Dependency and ABI gate

Before launching the test server, record and verify:

- Exact open.mp server release and Linux architecture.
- Explicitly record `network.use_omp_encryption` for the disposable server. Start with `false` for legacy SA-MP protocol compatibility; test `true` separately only after the selected headless client demonstrates support.
- Exact MySQL R41-4 Linux binary variant, architecture, and dynamic-library dependencies.
- Exact samp-bcrypt 0.4.2 Linux binary variant, architecture, and dynamic-library dependencies.
- Required runtime libraries available on the host.
- Plugin load order and server startup log; no missing library, unresolved native, or AMX load errors.
- MySQL server product/version and supported authentication mechanism.
- MySQL TLS enabled with CA verification for remote database connections. R41-4 documents `ssl_enable`, `ssl_ca_file`/`ssl_ca_path`, and related connection-file fields, but the current template does not enable them and no TLS handshake or negative certificate test has been run. AUTH-14 remains blocked; see `AUTHENTICATION_DATABASE_TLS_AUDIT.md`.
- Test database account has only the required privileges on the isolated test schema.

The BlueG R41-4 source exposes `mysql_connect_file`, MySQL SSL options, and the global `OnQueryError` callback. Its build configuration uses 32-bit compilation flags on UNIX. Do not assume a plugin binary is compatible solely because the Pawn include compiles; confirm the actual binary architecture and host ABI.

## Test matrix

| ID | Scenario | Expected result | Evidence to retain |
|---|---|---|---|
| AUTH-01 | Fresh username, valid password | Account created with a BCrypt encoded hash; user can proceed to login | Redacted DB row metadata and client result |
| AUTH-02 | Existing username, correct password | Login succeeds; exactly one active session | Server log and client result |
| AUTH-03 | Existing username, wrong password | Login denied; attempt counter increments | Server log and client result |
| AUTH-04 | Three consecutive wrong passwords | Session disconnected | Client result |
| AUTH-05 | Password shorter than 8 or longer than 64 on registration | Registration rejected; no DB row created | Client result and DB row count |
| AUTH-06 | Duplicate registration submitted concurrently | Unique constraint prevents duplicate account; no false success | DB uniqueness check and client result |
| AUTH-07 | Account SELECT fails (invalid table/permission or controlled DB outage) | Fail closed; no registration dialog; no login | Redacted error code and client result |
| AUTH-08 | Registration INSERT fails | No success message; no authenticated session | Redacted error code and DB row count |
| AUTH-09 | Player disconnects while query is pending, then slot is reused | Stale callback must not affect the new player session | Server log and two-client result |
| AUTH-10 | Several players authenticate while one auth query fails | Only the exact session/request associated with the failed tagged SQL is rejected; other concurrent requests continue unaffected | Per-client results, tagged-query correlation evidence and operation-state logs |
| AUTH-11 | Database becomes unavailable, then recovers | New sessions fail closed during outage; recovery behavior is understood and repeatable | Redacted server logs and connection checks |
| AUTH-12 | Repeated login/registration dialog submissions | No overlapping hash/query operation or state corruption | Server log and client result |
| AUTH-13 | Password hash storage | Encoded BCrypt hash fits VARCHAR(255); plaintext is never stored | Schema inspection without selecting hash values |
| AUTH-14 | Remote DB transport | TLS certificate verification succeeds; plaintext transport is rejected by policy | DB/server TLS status |

## BCrypt failure and timeout scenarios

| ID | Scenario | Expected result | Evidence to retain |
|---|---|---|---|
| AUTH-15 | BCrypt native rejects dispatch immediately | Authentication fails closed; no player remains pending | Client result and redacted server log |
| AUTH-16 | BCrypt worker does not deliver a callback before the 30-second deadline | Player is disconnected; a callback arriving later cannot authenticate or mutate the session | Controlled plugin test and client result |
| AUTH-17 | Player disconnects and the player slot is reused while BCrypt is pending | Timeout and late callback from the old session do not affect the new session | Two-client reconnect test |
| AUTH-18 | Registration INSERT succeeds but the follow-up account SELECT fails or returns no row | No registration-success message is shown; the session fails closed | Controlled query failure, redacted error code and client result |
| AUTH-19 | Duplicate registration dialog response arrives while INSERT or readback is pending | Only one BCrypt hash and one account INSERT are dispatched; the player remains blocked until readback completes | Controlled repeated dialog submission and query count |

Implementation note: samp-bcrypt 0.4.2 returns a boolean from the native dispatch path. Its worker logs an internal `hash`/`verify` error without sending a callback. The gamemode therefore checks native dispatch results and applies a 30-second fail-closed timeout. This timeout is a defensive bound, not proof that the plugin worker completed successfully; verify it against the exact runtime binary under load.

## Known implementation limitations to test explicitly

- `OnQueryError` receives the exact SQL text associated with the failed asynchronous query, but not the custom player ID/session token passed to the result callback. The gamemode appends a SQL comment containing the player ID and current session token, stores that tagged query, and matches errors by callback name, operation type, and exact tagged SQL. This distinguishes simultaneous requests for the same account and stale requests from a prior use of a reused player slot. AUTH-09 and AUTH-10 must still verify the behavior with delayed callbacks and concurrent clients against the pinned R41-4 binary.
- The authentication handler currently logs only the numeric error ID. Keep query text, error text, credentials, and password/hash values out of production logs.
- Registration uses a unique username constraint as the final duplicate guard. Concurrent duplicate registration must be tested against the real database engine.
- The source uses the R41-4 `mysql_connect_file` API. Confirm the INI file format and SSL settings against the exact deployed R41-4 binary; do not substitute documentation for another MySQL plugin fork.

## Acceptance criteria

A test is considered passed only when the test server starts with all required plugins loaded, all test cases have recorded outcomes, no credentials or password material are exposed, database state matches expected outcomes, and reconnect/session reuse tests pass. Mark compile, static validation, plugin load, DB integration, and in-game behavior as separate results.

Production readiness additionally requires a reviewed migration and rollback plan, verified backup restore, explicit user approval, and separate BR9LO runtime validation. This document itself authorizes no upload, config change, migration, restart, or cutover.

## Latest CI evidence (2026-12-14)

[PR #44 CI run #131](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49224369576) completed successfully in both jobs. The compile/static-validation job installed the pinned open.mp Pawn compiler and required includes, validated repository helpers and authentication schema, passed the Python/Lua headless-protocol codec tests, compiled the gamemode and disposable probes, verified the AMX, and uploaded a review artifact (not a deployment). The isolated Linux x86 job started open.mp with the pinned MySQL R41-4 and samp-bcrypt plugins, completed the disposable MariaDB connection and asynchronous query probe, preserved redacted logs, and cleaned up its containers.

This updates the build/plugin/database-smoke evidence only. It does not prove TLS, account registration/login callbacks, live client dialog round-trip, reconnect/session behavior, or any AUTH-01..AUTH-19 scenario. All AUTH cases remain planned and unpassed pending an isolated client/server test.
