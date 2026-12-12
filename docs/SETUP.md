# IndonesiaRoleplay — setup and safe rollout

## Repository contents

- `gamemodes/IndonesiaRoleplay.pwn`: development gamemode scaffold with asynchronous BCrypt authentication.
- `database/indonesiaroleplay.sql`: fresh-install account schema using a 255-character encoded hash field.
- `database/migrations/001_password_hash_varchar.sql`: schema-only migration for existing installations.
- `mysql.ini.example`: template to copy to the server root as `mysql.ini`, beside `config.json`.
- `.github/workflows/build-staging.yml`: compile-only CI for branch `staging`; it does not deploy.

## Required runtime dependencies

The Pawn source compiles against:
- open.mp standard include pinned in CI.
- BlueG MySQL R41-4 include/API.
- samp-bcrypt 0.4.2 include/API.

The matching native Linux plugin binaries are also required at runtime. CI downloads the bcrypt include only; it does not install either plugin on a server. Verify Linux architecture, open.mp compatibility, shared-library requirements, plugin loading support and checksums before staging installation. Do not assume a successful compile proves runtime compatibility.

## Database

The current source uses BlueG MySQL R41-4 and MySQL/MariaDB SQL. A MongoDB-only service is not compatible without replacing the persistence layer. PostgreSQL-only also requires a deliberate data-layer port.

Ask the host to confirm the actual database engine/version, external reachability, outbound TCP policy, TLS with certificate verification, firewall allowlisting, and whether the game server can load the required plugins. Do not put credentials in GitHub or chat.

## Fresh installation

1. Provision a MariaDB/MySQL database compatible with the selected plugin.
2. Import `database/indonesiaroleplay.sql`.
3. Copy root `mysql.ini.example` to the server root as `mysql.ini`; fill real values privately.
4. Install the exact tested Linux plugin binaries only on an isolated staging server.
5. Configure the plugins only on that isolated staging instance.
6. Verify startup, plugin loading, TLS database connectivity, registration, duplicate registration, login, wrong password, reconnect, database outage, server restart and player-slot reuse.

## Existing database migration

Existing SHA-256 password hashes cannot be converted to BCrypt without the user's plaintext password. Back up the database first, alter the column using the migration file, and require a password reset/re-registration flow for legacy accounts. Do not silently accept old SHA-256 hashes as BCrypt. Do not run the migration against production as part of a code deployment.

## Authentication limitations

The source now uses BCrypt through samp-bcrypt 0.4.2 and session tokens for async callbacks. It still needs integration tests for plugin callback behavior, database errors, duplicate-registration races, session reuse, rate limiting and operational recovery. It is not production-ready until those tests pass. Database query failures need explicit operational handling before public launch.

## Deployment safety

- Keep `delete_remote_files: false`.
- Do not mirror the entire server root from Android.
- Do not replace the active GunGame gamemode until the new mode is compiled and passes isolated staging tests.
- A successful SFTP transfer is not proof that the AMX loads, plugins load, database connects, or gameplay works.
