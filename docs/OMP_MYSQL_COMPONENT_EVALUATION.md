# Evaluation of native open.mp MySQL component

Status: research and compatibility gate only. This document does not approve replacing BlueG MySQL R41-4, changing authentication, downloading binaries to BR9LO, or changing production configuration.
Repository baseline: staging commit 03cb0cdee968e5ba699feb3703935de2e824166d.
Research snapshot: 2026-12-13.

## Executive finding

A community project, Mac-Andreas/omp-MySQL, publishes a native open.mp component with a Linux x86 archive in release v1.1.0. Its published API and security model are materially different from BlueG MySQL R41-4. It is a credible candidate for an isolated compatibility proof-of-concept, not a drop-in replacement and not yet approved for production.

Keep the existing BlueG R41-4 implementation unchanged until an isolated test proves the alternative component on the exact open.mp host architecture, operating system, libc/OpenSSL environment, database server, TLS trust chain, and required Pawn features.

## Evidence inspected

- Repository: https://github.com/Mac-Andreas/omp-MySQL
- Release v1.1.0: https://github.com/Mac-Andreas/omp-MySQL/releases/tag/v1.1.0
- Pinned public include: https://github.com/Mac-Andreas/omp-MySQL/blob/v1.1.0/include/omp-mysql.inc
- Example config: https://github.com/Mac-Andreas/omp-MySQL/blob/v1.1.0/tools/mysql.example.ini
- License: https://github.com/Mac-Andreas/omp-MySQL/blob/v1.1.0/LICENSE
- Official open.mp config docs: https://open.mp/docs/server/config.json

The repository describes the project as a native open.mp component, rather than a legacy Pawn plugin. Release v1.1.0 (published 2026-10-27) includes Linux x86, Linux x64, Linux arm64, Windows, and macOS assets. The release metadata gives the Linux x86 archive SHA-256 as `323a551df38cc3c980072f662bd472e43cbb2f7e73c943cc47645f0ae092f6d6`. Verify this digest again against the exact release asset before any local test; never infer that the BR9LO host is x86 solely from the old server inventory.

The project's README and release notes claim mandatory TLS, prepared statements, asynchronous query workers, and built-in Argon2id/BCrypt support. These are project-maintainer claims, not independent security certification or evidence that the BR9LO database accepts the component's TLS/authentication requirements.

## Compatibility differences

| Area | Current project | omp-MySQL v1.1.0 candidate |
|---|---|---|
| Integration | BlueG legacy plugin include `<a_mysql>` | Native open.mp component, include `<omp-mysql>` |
| Loading | Legacy plugin list under `pawn.legacy_plugins` | Component binary under open.mp `components/` |
| Connection | `mysql_connect_file` and R41-4 INI keys | `mysql_connect_config` and different INI format |
| Query style | Existing `mysql_tquery`, cache API, callbacks | Different native names, result-set handles, prepared statements and async API |
| TLS | Optional R41-4 SSL fields; current template does not enable TLS | Component states TLS is mandatory; supports certificate verification modes |
| Password hashing | samp-bcrypt 0.4.2 | Built-in Argon2id and BCrypt APIs |
| ABI | Existing Linux R41-4 plugin must be inspected | Candidate release includes a separate Linux x86 component asset |

The public include explicitly defines different handle tags, connection options, result-set and prepared-statement APIs. A mechanical rename of `mysql_tquery` or cache functions is unsafe. All authentication dispatch, result reading, callback handling, query errors, and connection lifecycle code would need an adapter or deliberate rewrite.

## Security and operational considerations

1. Mandatory encryption is useful only if certificate validation is configured correctly. Prefer VERIFY_IDENTITY with a trusted CA and a database hostname matching the certificate. The component's default secure connection behavior and actual runtime TLS negotiation must be confirmed.
2. The example config uses environment-variable expansion for the database password. Confirm BR9LO can provide the required environment variable securely before considering the component. Do not put secrets in Pawn source, Git, or chat.
3. The component's example notes that config obfuscation is not encryption. Treat it only as an obfuscation layer, not as secret storage.
4. Prepared statements should be used for user-controlled values. Keep multi-statements disabled unless a reviewed requirement exists.
5. The license is MIT for the component source, but the project documents a statically linked MariaDB Connector/C dependency under LGPL-2.1 and source/relink obligations. Review the complete NOTICE and distribution terms before redistributing binaries.
6. The repository is a community project, not an official open.mp component. Its repository metadata, release history, source, CI, issues and maintenance cadence should be rechecked before adoption.

## Required isolated proof-of-concept gates

No production switch until all gates below pass and are reviewed:

- Confirm the exact BR9LO server architecture and OS/libc/OpenSSL runtime using read-only provider evidence. Do not upload or execute a binary on BR9LO as part of this audit.
- Download release v1.1.0 only to a local Termux/isolated Linux test environment; verify SHA-256, inspect ZIP contents and ELF class/machine, and inspect dynamic dependencies. Do not execute an untrusted binary on the phone or production host.
- Compile a disposable Pawn test gamemode against the exact v1.1.0 include and pinned open.mp standard includes. Do not replace the production gamemode include.
- Verify component loading, native registration, startup/shutdown, and absence of unresolved libraries on a disposable Linux x86 open.mp server.
- Connect only to a disposable database with a dedicated least-privilege account and TLS VERIFY_IDENTITY. Test valid CA, untrusted CA, expired certificate, hostname mismatch, and server requiring TLS.
- Exercise async SELECT/INSERT, prepared statement parameter binding, duplicate-key errors, disconnect/reconnect, pending queue backpressure, timeout, and callback/player-slot reuse.
- Verify password hash/verify behavior, encoded hash format and length, algorithm parameters, and migration strategy. Existing BCrypt hashes must remain verifiable or be upgraded only after successful login; do not silently replace the current authentication path.
- Record exact versions, hashes, logs with secrets redacted, test outcomes, and a rollback plan.

## Decision

Current decision: evaluate only. Do not migrate now. BlueG R41-4 remains the active development dependency while the candidate is tested separately. No gamemode, database schema, migration, mysql.ini, open.mp config, BR9LO, or Lemehost changes are included in this audit.

## Related project gates

- Authentication runtime tests AUTH-01..AUTH-17 remain planned, not executed.
- Database TLS AUTH-14 remains blocked until the exact runtime TLS handshake and negative certificate tests pass.
- CI compile success proves include-level compilation and AMX creation only; it does not prove component loading or database connectivity.
- BR9LO deployment and cutover require a separate reviewed plan and explicit approval.
- The legacy Lemehost GunGame server must remain untouched.


## Follow-up review — 2026-12-27

This follow-up records a documentation and release-channel check only. It does not change the evaluation decision above.

### Current official open.mp release signal

The official open.mp homepage currently advertises server version `v1.6.7.3218` and launcher `v1.7.0` (checked 2026-12-27). The public open.mp repository also shows active upstream development, with its repository page reporting activity through 2026-12-24. These are upstream release signals, not evidence of the version installed on BR9LO.

Before any compatibility conclusion, the exact BR9LO server package/version, architecture, OS, libc and OpenSSL runtime still need read-only provider evidence. Do not infer architecture from a prior Linux x86 CI job or from the game endpoint.

### Repository evidence re-check

- The current staging copy of this evaluation remains a research-only gate.
- The active character runtime PR head remains `00d9bd9cf2ad0ef29ba5968ebf840190385c1de6`; the last recorded workflow run for that exact head is `51525217939` and succeeded.
- PR #51 still reports a merge conflict against its foundation-schema base. Its successful CI does not resolve the source-history conflict.
- PR #52 also remains a draft with a merge conflict; its earlier CI result is not evidence of validation against the current character-runtime head.
- `main` and `staging` remain diverged (staging ahead by 206 commits; main ahead by 5). No mass merge or branch rewrite is recommended.

### Decision unchanged

Keep BlueG MySQL R41-4 as the development dependency. Treat omp-MySQL v1.1.0 only as an isolated proof-of-concept candidate. Do not switch include files, connection configuration, authentication implementation, binaries, database schema, or production runtime based solely on a published release or a compile result.

The next safe gate is a local isolated PoC with a verified release-asset digest, ELF/dependency inspection, pinned open.mp server build, and disposable database TLS negative tests. This can be done without contacting or changing BR9LO.

### Operational boundary

No BR9LO connection, upload, production configuration change, database migration, restart, or cutover was performed or authorized by this review. The legacy Lemehost server remains out of scope and must remain untouched.
