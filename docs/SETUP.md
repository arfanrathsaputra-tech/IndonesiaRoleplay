# IndonesiaRoleplay — setup and safe rollout

## Current maturity

This repository is a development scaffold, not a production-ready roleplay server. A successful Pawn compile proves only that the source compiled against the selected include files. It does not prove that the AMX loads on the hosted server, that native plugins/components are compatible, that the database is reachable, or that gameplay is correct.

Current server protection rule: keep the existing GunGame mode active. Do not edit the live `config.json`, install plugins, upload a gamemode, import a database, or restart the production server without separate explicit approval.

## Repository contents

- `gamemodes/IndonesiaRoleplay.pwn`: development gamemode scaffold with asynchronous BCrypt authentication on `staging`.
- `database/indonesiaroleplay.sql`: fresh-install account schema using a 255-character encoded hash field.
- `database/migrations/001_password_hash_varchar.sql`: schema-only migration for existing installations.
- `mysql.ini.example`: template to copy to the server root as `mysql.ini`, beside `config.json`.
- `.github/workflows/build-staging.yml`: compile-only CI for the `staging` branch; it does not deploy.
- `.github/workflows/deploy-sftp.yml`: production SFTP workflow is safety-locked (`if: false`) and requires the `production` GitHub Environment.
- `.github/workflows/br9lo-readonly-check.yml`: manual read-only inventory and allowlisted `server.cfg` inspection workflow.

## Required runtime dependencies

The Pawn source compiles against:

- open.mp standard include pinned in CI.
- BlueG MySQL R41-4 include/API.
- samp-bcrypt 0.4.2 include/API.

The matching native Linux plugin binaries are also required at runtime. CI downloads includes only; it does not install or validate either plugin on a server. Verify Linux architecture, open.mp compatibility, shared-library dependencies, and checksums before staging installation.

Ask Lemehost to confirm in writing:

1. Whether this exact game-server plan includes MariaDB/MySQL or permits an external MariaDB/MySQL database.
2. The database engine and version, hostname, port, TLS support, and whether outbound TCP from the game server is permitted.
3. Whether the database firewall requires the game server's outbound IP to be allowlisted.
4. Whether the host permits BlueG SA-MP-MySQL R41-4 Linux plugin support and which exact binary/architecture is supported.
5. Whether the open.mp server runtime is 32-bit or 64-bit and which plugin ABI it accepts.

The current source uses the BlueG SA-MP-MySQL R41-4 API and MariaDB/MySQL-style SQL. PostgreSQL-only and MongoDB-only services are not drop-in replacements.

## open.mp plugin and configuration compatibility

The Pawn include used at compile time is not the runtime plugin. Legacy plugins are loaded from `plugins/` and open.mp components from `components/`; follow the schema shipped with the actual server version. Do not replace the production configuration wholesale with a sample from a different server version.

The existing production configuration uses legacy top-level fields. Back it up and verify its schema before any approved edit.

## Authentication limitations

The staging source uses BCrypt through samp-bcrypt 0.4.2 and session tokens for asynchronous callbacks. It still needs integration tests for plugin callback behavior, database errors, duplicate-registration races, session reuse, rate limiting, and operational recovery.

The former SHA-256 password flow is not suitable for public password storage. Existing SHA-256 hashes cannot be converted to BCrypt without plaintext passwords. Back up the database first, alter the column using the migration file, and require a password reset/re-registration flow for legacy accounts.

Do not implement a custom Pawn cryptographic routine. Use a supported slow password-hashing library, unique per-account salts, constant-time verification, input limits, and a migration strategy.

## Safe validation sequence

1. Record the exact open.mp server version/build, operating system, CPU architecture, and configuration schema from the Lemehost panel and startup log.
2. Confirm MariaDB/MySQL availability and network reachability.
3. Test the exact runtime database plugin binary on a separate staging instance.
4. Import the SQL schema into a non-production database.
5. Test startup, plugin loading, database outage, registration, duplicate registration, correct/incorrect login, reconnect, disconnect during a pending query, slot reuse, server restart, and recovery.
6. Back up the complete production configuration and current GunGame files before an approved deployment.
7. Deploy only after staging validation. A successful SFTP transfer does not prove the AMX, plugins, database, or gameplay work.

## Deployment safety

- Keep `delete_remote_files: false`.
- Do not mirror the entire server root.
- Do not replace the active GunGame gamemode until the new mode passes isolated staging tests.
- The current workflow uploads only a compiled AMX candidate; it does not install plugins, create a database, import SQL, upload `mysql.ini`, change the active gamemode, or restart the server.
- Never place SFTP or database passwords in source files, workflow logs, chat, or committed configuration. Store deployment credentials only in GitHub Actions secrets and database credentials only in private server configuration.
