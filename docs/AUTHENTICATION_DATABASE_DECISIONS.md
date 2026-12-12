# Authentication and database integration decision record

Last reviewed: 2026-12-13

This document records implementation choices and outstanding verification. It does not authorize production deployment.

## Current implementation

`gamemodes/IndonesiaRoleplay.pwn` uses:
- BlueG SA-MP-MySQL R41-4 for MySQL/MariaDB queries.
- samp-bcrypt 0.4.2 for asynchronous BCrypt hashing and verification.
- Per-player session tokens passed through database and BCrypt callbacks to reject stale callbacks after a disconnect/reconnect or player-slot reuse.

The official open.mp documentation marks `SHA256_PassHash` deprecated and recommends BCrypt. The current source no longer calls `SHA256_PassHash`. See the [open.mp warning](https://open.mp/docs/scripting/functions/SHA256_PassHash).

## BCrypt dependency

Pinned compile-time include: [Sreyas-Sreelal/samp-bcrypt 0.4.2](https://github.com/Sreyas-Sreelal/samp-bcrypt/releases/tag/0.4.2).

The release publishes a Linux x86 binary asset and an include. The staging workflow fetches the tagged include only. The native binary has not been installed or tested on Lemehost. Verify ABI, architecture, shared-library dependencies, callback behavior, and open.mp compatibility on an isolated staging server before production use.

## Database

BlueG MySQL R41-4 remains the current query API. The SQL is MySQL/MariaDB-style. No compatible Lemehost database endpoint or TLS configuration has been confirmed. Do not use a MongoDB-only product with this source. A PostgreSQL-only service requires a deliberate data-layer rewrite.

Require encrypted database transport with certificate verification for remote databases. Do not send credentials over plaintext connections.

## Password schema and legacy accounts

Fresh installs use `password_hash VARCHAR(255)` to store encoded BCrypt hashes. Existing `CHAR(64)` SHA-256 hashes cannot be transformed into BCrypt without the original plaintext password. Existing installations must back up data, widen the column, and require a controlled password reset/re-registration flow. Never compare BCrypt input against legacy SHA-256 data.

## Remaining security work

- Explicit handling and logging of asynchronous SQL errors.
- Runtime proof that callback session tokens behave correctly with the selected plugin versions.
- Duplicate-registration race handling and clear recovery UX.
- Rate limiting/backoff beyond the current three-attempt login cap.
- Session timeout, account audit events and password reset process.
- TLS and database outage tests.
- A tested staging-to-production rollback plan.

No production database credentials, plugin binaries, or server configuration have been changed.


## Asynchronous SQL error handling update

The authentication path now tracks database-pending operations separately from BCrypt work.
BlueG MySQL R41-4 exposes the global `OnQueryError(errorid, error[], callback[], query[], MySQL:handle)`
callback for failed threaded queries. The handler first filters for the `OnAccountCheck` and `OnAccountRegistered` callbacks, then logs only the numeric error code (not SQL text), marks pending authentication requests failed, and disconnects affected sessions. Failures from unrelated database callbacks are ignored. This is
intentionally fail-closed: a failed account lookup must never be treated as an absent account
and shown a registration dialog.

This is a conservative first guard, not a complete per-request correlation mechanism. The plugin
error callback does not include the custom player/session arguments supplied to each query.
If several authentication queries are in flight when one fails, all database-pending sessions
are rejected. A later iteration should add a query/request correlation layer and runtime tests
for simultaneous failures, duplicate registration, disconnect/reconnect, and DB outage recovery.

Validation still required: pinned Pawn compilation, plugin ABI/runtime compatibility, real MySQL
integration, and in-game authentication testing. No production migration or server change is authorized.
