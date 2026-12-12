# Authentication and database integration decision record

Last reviewed: 2026-12-13

This document records research, not a production dependency selection. No server files or live configuration are changed by this document.

## Current implementation

`gamemodes/IndonesiaRoleplay.pwn` currently includes `a_mysql` and calls the BlueG SA-MP-MySQL R41-4 API. It uses `SHA256_PassHash` for password storage. The current account table uses `password_hash CHAR(64)`. This is a development scaffold only.

The official open.mp installation guide explicitly identifies `SHA256_PassHash` as deprecated and recommends BCrypt via samp-bcrypt. The current source must not be exposed to public registration in its present state.

## Database options found

### BlueG SA-MP-MySQL R41-4 (currently used)

- Existing Pawn source already uses this API.
- It is a legacy plugin API, and the current deployment needs a compatible Linux binary, plugin loading configuration and runtime validation.
- Keep only as a temporary build dependency until host compatibility is known; do not assume the host supports it.

### omp-MySQL (community open.mp component)

- Community project announced in the open.mp forum in June 2026.
- It is a native open.mp component, installed under `components/`, with a different Pawn API.
- The project describes TLS, prepared statements and hash/verify functionality. These are project claims and must be verified against a pinned release, source code and test environment.
- It is not affiliated with or endorsed by the open.mp project.
- Adopting it requires a deliberate data-layer rewrite; it is not a drop-in replacement for the current BlueG calls.

### mysql_samp (community plugin/component)

- Its documentation claims a shared Pawn API for SA-MP and open.mp and offers a native component mode.
- The open.mp forum release notes report that SSL options were not yet connected to the driver and that connections remained plaintext in the 1.1.0 release. Therefore do not select this for a remote production database unless a later pinned release has verifiable TLS support.
- Do not assume API or security claims from forum posts are sufficient; inspect the exact release and test it.

## Authentication options found

### samp-bcrypt

- Official open.mp installation documentation recommends BCrypt and points to samp-bcrypt for replacing SHA256_PassHash.
- It is a legacy SA-MP plugin. Before adoption, verify a current Linux i386 binary, open.mp compatibility, callback behavior, and the host's ability to load it.
- Hashing is asynchronous in its documented Pawn API. The implementation must protect against player-slot reuse and stale callbacks.

### Other cryptography projects

- Pawndex lists newer crypto-related projects, including experimental or alpha releases.
- Do not use an alpha package for production password storage without an independent code review, pinned version, runtime compatibility tests and a migration plan.

## Decision gates

1. Obtain written confirmation from Lemehost for the actual game-server plan: server architecture (expected open.mp Linux x86/i386, but verify), open.mp version, whether custom components and legacy plugins are allowed, and whether outbound database connections are permitted.
2. Confirm database engine/version. Current SQL is MySQL/MariaDB-style. A MongoDB-only product is not compatible with this code without replacing the persistence layer. PostgreSQL-only also requires a deliberate port.
3. For any remote database, require encrypted transport (TLS) with certificate verification. Do not send account credentials over plaintext database connections.
4. Pin exact plugin/component releases and checksums. Confirm required shared libraries and runtime ABI. A Pawn include file is compile-time only; the server also needs the matching binary.
5. Build a staging server with a separate test database. Verify startup, plugin/component load, TLS, connect/disconnect, duplicate registration, login, wrong password, reconnect, database outage, server restart and player-slot reuse.
6. Replace `password_hash CHAR(64)` with a suitably sized encoded-hash field (for example `VARCHAR(255)`) when a vetted password-hashing implementation is selected. Design a safe migration for existing accounts before deployment.
7. Add per-account throttling, duplicate-registration handling, query error handling, session generation tokens for asynchronous callbacks, lockout/backoff and security audit events.
8. Only after passing staging tests should a reviewed pull request be considered for main. Live server configuration and the active GunGame must remain unchanged until explicit approval.

## Current status

- No new authentication plugin has been selected.
- No production database credentials have been received or stored.
- No plugin binary has been uploaded to Lemehost.
- No live config, gamemode or database has been changed.
