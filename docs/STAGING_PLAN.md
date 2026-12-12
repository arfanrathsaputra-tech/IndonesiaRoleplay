# Staging plan — IndonesiaRoleplay

## Safety boundary

This branch is for development and verification only. The production Lemehost server remains on its current GunGame configuration.

- Work on the `staging` branch first.
- The SFTP deployment workflow is restricted to pushes on `main`; do not merge staging changes into `main` until they pass review.
- Do not upload files to the production server during development.
- Do not change the production `config.json`, `pawn.main_scripts`, or plugin list.
- Never commit `mysql.ini`, database passwords, SFTP passwords, API keys, or private keys.

## Current blockers

1. There is no confirmed MariaDB/MySQL service or external database endpoint.
2. The gamemode source includes both `open.mp` and `a_mysql`; the exact compiler/include versions must be pinned before a reproducible build can be trusted.
3. The MySQL R41-4 Linux plugin has not been installed or verified on a staging server.
4. The current account code is only a prototype. It uses fast SHA-256 password hashing and has asynchronous callback/session race conditions. It must not be exposed to public registration.

## Work sequence

1. Pin a specific open.mp server/compiler release and matching Pawn include.
2. Pin the BlueG MySQL R41-4 include used at compile time. Record its exact upstream release and checksum.
3. Add a CI build job that compiles the Pawn source but does not deploy or upload to any SFTP server.
4. Fix compiler errors and warnings until the build is reproducible.
5. Redesign account authentication, including a suitable slow password hash, per-account salt, rate limiting, duplicate-registration handling, and callback/session validation.
6. Obtain confirmation of a MariaDB/MySQL endpoint and outbound network access from the host.
7. Test on an isolated staging server and database. Verify startup, plugin loading, connection, registration, login, disconnect/reconnect, database outage, and restart.
8. Only after explicit owner approval, prepare a separate production rollout plan with backups and rollback steps.

## Acceptance criteria

- CI compiles the source successfully using pinned dependencies.
- No secrets are present in repository files or build logs.
- No production server files or settings were changed during staging.
- Authentication and database behavior pass isolated tests.
- Production deployment remains a separate, manually approved action.
