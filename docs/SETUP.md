# IndonesiaRoleplay — setup and safe rollout

## Current maturity

This repository is a development scaffold, not a production-ready roleplay server. A successful Pawn compile proves only that the source compiled against the selected include files. It does not prove that the AMX loads on the hosted server, that native plugins/components are compatible, that the database is reachable, or that gameplay is correct.

Current server protection rule: keep the existing GunGame mode active. Do not edit the live `config.json`, install plugins, upload a gamemode, import a database, or restart the production server without a separate explicit approval.

## Repository contents

- `gamemodes/IndonesiaRoleplay.pwn`: development scaffold with a basic account flow.
- `database/indonesiaroleplay.sql`: initial accounts table only.
- `mysql.ini.example`: template only; if BlueG MySQL is retained, its `mysql_connect_file("mysql.ini")` call expects the INI file in the server root (same level as the server configuration), not inside `scriptfiles/`.
- `.github/workflows/build-staging.yml`: build-only workflow for the `staging` branch; it does not contact the game server.
- `.github/workflows/deploy-sftp.yml`: manual production workflow. It compiles the `main` branch, creates a candidate artifact, and only attempts SFTP when the manual boolean input `confirm_upload` is true. The upload step targets only `/gamemodes/IndonesiaRoleplay.amx`; it does not change the server configuration or restart the server.
- The production workflow uses the GitHub Environment named `production`. Configure required reviewers under repository Settings → Environments → production before relying on that protection. The workflow's boolean input is an additional gate, not a substitute for environment protection.

## Hosting and database

The currently inspected public Lemehost Database category did not establish that the user's specific open.mp game-server plan includes MariaDB/MySQL. A generic statement about databases is not enough to identify the engine, network access, or compatibility. Do not purchase MongoDB for the current SQL implementation. Ask Lemehost support to confirm in writing:

1. Whether this exact game-server plan includes MariaDB/MySQL, or permits an external MariaDB/MySQL database.
2. The database engine and version, hostname, port, TLS support, and whether outbound TCP from the game server is permitted.
3. Whether the database firewall requires the game server's outbound IP to be allowlisted.
4. Whether the host permits the BlueG SA-MP-MySQL R41-4 Linux plugin, and which exact binary/architecture is supported.
5. Whether the open.mp server runtime is 32-bit or 64-bit and which plugin ABI it accepts.

The current source uses the BlueG SA-MP-MySQL R41-4 API and MariaDB/MySQL-style SQL. A PostgreSQL-only database is not compatible with this plugin/source without a deliberate data-layer port. MongoDB is not a drop-in replacement for relational SQL tables.

## open.mp plugin and configuration compatibility

The Pawn include used at compile time is not the runtime plugin. The matching native plugin binary must also be available on the host and load successfully. Verify the binary's operating-system format, CPU architecture, bitness, shared-library dependencies, and compatibility with the exact open.mp server build. Do not assume that a plugin compiling on a GitHub runner means the host can load it.

The open.mp documentation distinguishes legacy plugins (loaded from the `plugins/` directory and configured under `pawn.legacy_plugins` in current configuration) from open.mp components (loaded from `components/`). Follow the configuration schema shipped with the actual server version. The existing production configuration currently uses the legacy top-level fields `legacy_plugins` and `main_scripts`; do not replace it wholesale with a sample from a different server version. Back it up and verify the schema before any future edit.

## Safe validation sequence

1. Record the exact open.mp server version/build, operating system, CPU architecture, and configuration schema from the Lemehost panel/startup log.
2. Confirm MariaDB/MySQL availability and network reachability as described above.
3. Confirm the exact runtime binary for the selected database plugin/component and test that it loads on a separate staging instance.
4. Replace the current authentication design before exposing public registration. Use a maintained password-hashing implementation with a slow password hash (prefer Argon2id or bcrypt where supported), unique per-account salts handled by the library, constant-time verification, input limits, and a migration strategy. Do not implement password hashing by inventing a custom Pawn cryptographic routine.
5. Add database error handling, connection health checks, prepared/parameterized query support where available, duplicate-account race protection via the database unique constraint, and safe callback/session identity checks so a stale asynchronous callback cannot authenticate a different player occupying the same player slot.
6. Import the SQL schema into a non-production database and test startup, database outage, registration, duplicate registration, correct/incorrect login, reconnect, disconnect during a pending query, slot reuse, server restart, and recovery.
7. Back up the complete production configuration and the currently active GunGame files before any approved deployment.
8. Deploy the candidate to a staging server first. Verify startup logs, plugin/component loading, database connection, account flow, and gameplay. Only after those checks pass should production rollout be considered.

## Authentication limitations in the current scaffold

The current code uses `SHA256_PassHash`, a fast hash that open.mp documentation itself flags as deprecated for password storage and recommends replacing with BCrypt. The code also lacks robust per-account salt handling, registration/login race protection, query error recovery, session-generation checks for asynchronous callbacks, a resilient account lockout/rate-limit policy, session timeout, and audit controls. Do not open public registration until these issues are redesigned and tested. Never log or commit database credentials.

## Deployment safety

- Keep `delete_remote_files: false`.
- Do not mirror the entire server root from Android.
- The current workflow uploads only the compiled AMX candidate; it does not install a database plugin, create a database, import SQL, upload `mysql.ini`, change the active gamemode, or restart the server.
- Because the live configuration still selects GunGame, uploading `IndonesiaRoleplay.amx` alone does not activate IndonesiaRoleplay.
- A successful SFTP transfer is not proof that the AMX loads, plugins/components load, the database connects, or gameplay works.
- Never place SFTP or database passwords in chat, source files, workflow logs, or committed configuration. Store deployment credentials only in GitHub Actions secrets and database credentials only in the server's private configuration.


## Verified upstream documentation notes (reviewed 2026-12-13)

The official open.mp installation guide documents the Linux server package as `open.mp-linux-x86.tar.gz`, places legacy plugins in `plugins/`, and places designated open.mp components in `components/`. It explicitly warns that some SA-MP plugins need open.mp-compatible builds and identifies the appropriate directory for several component builds. Do not infer that a legacy plugin can be loaded as a component, or vice versa. Confirm the exact package and architecture with the hosting provider.

The official open.mp installation guide also explicitly marks `SHA256_PassHash` as deprecated for password hashing and recommends BCrypt via the samp-bcrypt plugin. The API reference further explains that SHA-256 is fast and that a salt should be random and unique per player. Therefore the current source's deterministic player-name salt is not an acceptable public-account password design. The next authentication implementation must use a supported BCrypt implementation (or another independently verified slow password-hashing component), store the encoded hash output, and verify passwords through the library API. Do not create a custom cryptographic hash in Pawn.

Useful official references:
- https://open.mp/docs/server/Installation
- https://open.mp/docs/scripting/functions/SHA256_PassHash
- https://open.mp/docs/faq

Community database components found during research are not official open.mp components. Their API, release provenance, supported server ABI, architecture, TLS requirements, and runtime dependencies must be checked against the actual Lemehost instance before selecting one. Do not switch the current source from BlueG R41-4 to a community component based only on a forum post or directory listing. Prefer a maintained, versioned release with source, documentation, reproducible build instructions, and a successful isolated staging test.

## Current implementation decision

Keep the current MySQL R41-4 source as a non-production scaffold until Lemehost confirms the supported database engine, outbound network access, and plugin/component ABI. The current successful CI build is compile-only and does not validate the native plugin or database at runtime. Do not merge a new authentication/database implementation into production until the chosen runtime dependency is verified and its API has been tested in a separate staging environment.
