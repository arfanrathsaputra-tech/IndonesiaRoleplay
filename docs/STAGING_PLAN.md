# Staging plan — IndonesiaRoleplay

## Safety boundary

This branch is for development and verification only. The production Lemehost server remains on its current GunGame configuration.

- Work on `staging` first.
- Build CI compiles and stores an artifact only; it does not deploy.
- Do not merge staging changes into `main` until review and acceptance tests pass.
- Do not upload files to production during development.
- Do not change production `config.json`, `pawn.main_scripts`, or plugin list.
- Never commit `mysql.ini`, database passwords, SFTP passwords, API keys, or private keys.

## Implemented in repository

1. Replaced deprecated SHA-256 password handling with the samp-bcrypt 0.4.2 Pawn API.
2. Added per-connection session tokens to reject stale asynchronous callbacks after disconnect/reconnect or player-slot reuse.
3. Expanded the account hash column to VARCHAR(255) for encoded BCrypt values.
4. Pinned the BCrypt include dependency in staging CI.
5. Expanded build triggers to cover gamemode, database, and include changes.
6. Removed the misplaced duplicate `scriptfiles/mysql.ini.example`; the supported template is in repository root.
7. Added API response validation to the read-only Termux checker.

## Remaining blockers

1. Lemehost has not confirmed its actual database engine, external connectivity, TLS, server architecture, or support for the exact plugin binaries.
2. The matching BlueG MySQL R41-4 and samp-bcrypt 0.4.2 Linux binaries have not been installed or runtime-tested on an isolated server.
3. MySQL callback error paths and duplicate-registration races require runtime tests and stronger handling.
4. Existing SHA-256 password hashes cannot be converted to BCrypt without the plaintext password; legacy accounts need a reset/re-registration migration plan.
5. Authentication rate limiting, account lockout/backoff and audit events need additional design before public launch.

## Required tests

- CI compiles without errors and the AMX artifact is non-empty.
- Plugin binaries load on the exact open.mp host architecture.
- Database connection uses TLS with certificate verification.
- New registration stores a BCrypt hash and rejects duplicate usernames.
- Correct password succeeds; wrong password fails and attempt limit is enforced.
- Disconnect/reconnect and player-slot reuse cannot accept stale callbacks.
- Database outage fails closed and produces actionable logs.
- Server restart and account persistence work.
- No secrets appear in repository files or build logs.

Production deployment remains a separate, manually reviewed action. The active GunGame stays unchanged until all gates pass and the owner explicitly approves activation.
