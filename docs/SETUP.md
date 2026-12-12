# IndonesiaRoleplay — setup and deployment notes

## Current state

- The repository contains the initial Pawn source in `gamemodes/IndonesiaRoleplay.pwn`.
- `database/indonesiaroleplay.sql` creates the initial accounts table.
- `mysql.ini.example` is a template only. Copy it to the **server root** as `mysql.ini`; do not put it in `scriptfiles/`. The MySQL plugin's `mysql_connect_file("mysql.ini")` reads a file name from the server root.
- The existing Lemehost server currently runs the GunGame gamemode. Do not change `config.json` until the new gamemode compiles, the database connection works, and a test login succeeds.
- GitHub Actions currently uploads files in `gamemodes/`; it does not yet compile Pawn source into AMX.

## Required compatibility checks

1. Confirm the server is open.mp on Linux and record the server build/version from its startup log.
2. Confirm whether the host provides MySQL/MariaDB and create a database plus a restricted database user.
3. Confirm that a Linux MySQL plugin compatible with the server architecture is available. The source currently targets the BlueG MySQL R41-4 API. The include is needed to compile; the matching Linux plugin is needed at runtime.
4. Confirm that the Lemehost plan permits uploading/using legacy plugins. If the plugin is not already installed, ask Lemehost support before adding anything to the live server.
5. Compile with the open.mp Pawn include and the matching `a_mysql.inc`. Treat compiler warnings as issues to review, not as proof that runtime integration works.
6. Import `database/indonesiaroleplay.sql` into the database. Put real connection settings in root-level `mysql.ini`, never in this repository.
7. Test registration, reconnect/login, wrong-password handling, disconnect/reconnect, and database outage on a staging/test server.
8. Only after all checks pass, back up `config.json` and the active gamemode, then change `pawn.main_scripts` to `IndonesiaRoleplay 1` and add `mysql` to `pawn.legacy_plugins` if the host confirms the plugin is installed and loadable.

## Important security and implementation gaps

This first scaffold is intentionally incomplete. It is not safe to call production-ready. Before a public launch, implement per-account random salts and a modern password-hashing approach supported by the runtime, registration/login timeouts, query error handling, per-connection race protection, account/character separation, audit logging, rate limiting, and secure database permissions. Do not reuse database credentials or expose them in logs or commits.

## Deployment safety

- Keep `delete_remote_files: false`.
- Never mirror the entire server root from a phone or GitHub.
- Keep the currently active GunGame AMX untouched until the replacement is tested.
- A successful SFTP upload proves only that files transferred; it does not prove Pawn compilation, plugin loading, database connectivity, or gameplay correctness.
