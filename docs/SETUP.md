# IndonesiaRoleplay — BR9LO setup and safe rollout

## Current maturity

This repository is a development scaffold, not a production-ready roleplay server. A successful Pawn compile proves only that the source compiled; it does not prove that the AMX loads on BR9LO, that native plugins are compatible, that the database is reachable, or that gameplay is complete.

Production protection: do not edit the live configuration, install plugins, upload a gamemode, import SQL, change the startup command, or restart the production server without a separate explicit approval and a verified backup.

## Verified BR9LO inventory (read-only)

The latest successful BR9LO inventory run found an older SA-MP runtime and no `plugins/` directory, no `IndonesiaRoleplay.amx`, no `mysql.ini`, and no open.mp runtime. Its `server.cfg` reported `gamemode0 grandlarc 1`.

This conflicts with the earlier requirement to preserve GunGame. Treat the active mode as unresolved until the owner confirms whether GunGame is installed elsewhere or whether `grandlarc` is the intended active mode. Do not replace either mode based on assumptions.

The inventory workflow only reads server metadata, directory listings, and allowlisted non-secret config fields. It does not prove write or power permissions.

## Source and runtime dependencies

Pawn source currently compiles against:
- open.mp standard include pinned in CI.
- BlueG MySQL R41-4 include/API.
- samp-bcrypt 0.4.2 include/API.

The matching native Linux plugins are separate runtime dependencies. CI #131 confirmed that open.mp Linux x86, BlueG MySQL R41-4 and samp-bcrypt 0.4.2 load in a disposable Linux runner, and that MySQL R41-4 can run a disposable `SELECT 1` against MariaDB. This is not proof of BR9LO container compatibility.

Official open.mp Linux installation documentation specifies the Linux x86 package and required 32-bit libraries (`libc6:i386`, `libatomic1:i386`). The BlueG MySQL R41-4 build configuration also forces `-m32` on Unix, so a 64-bit-only plugin/runtime combination is not interchangeable. Confirm the exact BR9LO egg/container architecture, libc and shared-library availability, runtime version, and plugin ABI before copying native binaries. Keep legacy `.so` plugins in `plugins/`; open.mp components belong in `components/` as documented by open.mp.

## Database requirements

The source uses BlueG SA-MP-MySQL R41-4 and MariaDB/MySQL-style SQL. PostgreSQL-only and MongoDB-only services are not drop-in replacements.

Before staging, obtain from BR9LO:
1. Database engine and exact version.
2. Hostname, port, database name, username and password delivery method.
3. Whether the game container can reach the database over TCP.
4. TLS requirements and outbound IP allowlisting requirements.
5. Whether the plan includes a database service or requires an external database.

Keep the real `mysql.ini` private on the server root beside the runtime config. Never commit credentials or paste API/database keys into chat.

## Configuration

The server inventory exposed a legacy `server.cfg`. open.mp configuration formats vary by runtime version. Back up the complete current configuration and consult the schema shipped with the exact runtime. Do not overwrite it with an unrelated sample `config.json`.

## Authentication limitations

The staging source is an authentication scaffold using BCrypt. It still needs integration tests for callback behavior, database errors, duplicate-registration races, session reuse, rate limiting, and recovery. It is not a complete roleplay gamemode: character selection, jobs, economy, vehicles, properties, factions, administration, and other RP systems remain to be implemented.

Legacy SHA-256 password hashes cannot be converted to BCrypt without the original plaintext passwords. Any migration requires a database backup and a password reset/re-registration plan.

## Safe validation sequence

1. Confirm exact BR9LO runtime/container architecture and startup configuration.
2. Back up all existing server files and database.
3. Confirm whether GunGame or grandlarc is the intended active mode.
4. Confirm MariaDB/MySQL availability and network reachability.
5. Install and test runtime/plugin binaries on an isolated staging server using the same BR9LO image/egg.
6. Import SQL only into a disposable or staging database.
7. Test plugin startup, DB outage, registration, duplicate registration, correct/incorrect login, reconnect, disconnect during a pending query, slot reuse, restart, and recovery.
8. Only after successful tests and explicit production approval, plan a controlled cutover with rollback.

## BR9LO Client API

BR9LO's panel is at `https://panel.br9lo.com`. The Termux helper in `tools/br9lo-termux.sh` uses the Pterodactyl Client API. It requires the server identifier and a Client API key with the required file permissions. The API host is fixed to the official HTTPS panel host to prevent sending the key to an arbitrary configured host.

The helper supports API identity check, directory listing, and upload with an interactive confirmation. It deliberately has no arbitrary file-content read or download command. Use the separate read-only inventory workflow for allowlisted, redacted configuration inspection. Grant only the minimum Client API permissions required for the task; the helper does not need delete, backup-delete, startup-update, or power-control permissions. It does not create backups, delete files, edit config, import SQL, change startup commands, or restart the server. Take and verify a hosting backup separately before any approved upload. An upload command succeeding is not proof that the server can load the uploaded AMX.

## Security

- Use minimum necessary API permissions; keep keys in a local Termux config file with mode 600.
- Do not put API keys, database credentials, or real `mysql.ini` in Git.
- Do not mirror the whole server root.
- Keep production deployment workflows disabled until isolated validation and backup are complete.
