# IndonesiaRoleplay — setup and safe rollout

## Repository contents

- `gamemodes/IndonesiaRoleplay.pwn`: development scaffold only.
- `database/indonesiaroleplay.sql`: initial accounts table.
- `mysql.ini.example`: template only; copy to the server root as `mysql.ini`.
- `.github/workflows/deploy-sftp.yml`: SFTP upload workflow. It currently uploads gamemode files; it does not compile Pawn.

## Hosting and database

Lemehost advertises OpenMP game hosting separately from its Database service. Its public database product page lists MariaDB and PostgreSQL 17. This does not prove a database is included with the user's existing game-hosting plan. Confirm whether a separate database service has been purchased and obtain its hostname, port, database name, username and access/network rules from the Lemehost panel. Do not put credentials in GitHub or chat.

The current source uses the BlueG SA-MP-MySQL R41-4 API and MariaDB/MySQL-style SQL. If the database product is PostgreSQL-only for the user's provisioned instance, this source/plugin combination is not compatible without changing the data layer. Choose MariaDB for the current implementation, or deliberately port the code to PostgreSQL with a supported plugin.

## Server compatibility checklist

1. In the Lemehost panel, confirm the server is open.mp on Linux and note its exact version/build from the startup log.
2. Confirm the database service type is MariaDB (recommended for this code), its host and port, and whether the game server is allowed to connect to it.
3. Confirm the host permits the BlueG MySQL R41-4 Linux plugin and that it is built for the server's architecture/runtime. The Pawn include is required only to compile; the matching plugin binary is required when the server runs.
4. The MySQL plugin must be installed in the server's `plugins/` directory and loaded using `pawn.legacy_plugins: ["mysql"]`, but only after host confirmation.
5. Compile the Pawn source with the open.mp include and the exact matching `a_mysql.inc`. Upload the resulting `.amx` to `gamemodes/`.
6. Import `database/indonesiaroleplay.sql` into the MariaDB database.
7. Copy `mysql.ini.example` to the server root as `mysql.ini` (same level as `config.json`) and fill in the real connection settings privately.
8. Test on a staging server: startup, database connection, registration, duplicate registration, login, wrong password, reconnect, database outage and server restart.
9. Back up `config.json` and the active GunGame files before changing `pawn.main_scripts` to `IndonesiaRoleplay 1`.

## Authentication limitations

The current code is a learning scaffold, not production-ready authentication. It uses `SHA256_PassHash`, which is a fast hash and is not an appropriate password-storage scheme for a public service. It also lacks a robust per-account salt and modern slow password hashing, registration/login race protection, query error recovery, account lockout policy, session timeout, and audit controls. Do not open public registration until those issues are redesigned and tested. Never log or commit database credentials.

## Deployment safety

- Keep `delete_remote_files: false`.
- Do not mirror the entire server root from Android.
- Do not replace the active GunGame gamemode until the new mode is compiled and passes staging tests.
- A successful SFTP transfer is not proof that the AMX loads, plugins load, database connects, or gameplay works.
