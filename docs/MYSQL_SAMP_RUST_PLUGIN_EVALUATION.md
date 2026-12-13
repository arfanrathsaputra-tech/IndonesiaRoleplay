# mysql_samp Rust plugin v1.4.1 evaluation

Status: independent candidate evaluation only. No approval to replace BlueG R41-4, install a binary, change gamemode dependencies, or deploy to BR9LO.
Repository baseline: staging commit 39322901fb346e602c9f55a5a22858c9545fb544.
Research snapshot: 2026-12-13.

## Executive finding

NullSablex/mysql_samp v1.4.1 is a technically interesting open.mp candidate. Its release publishes Linux i686 and Windows i686 binaries, supports open.mp native component and legacy loading, includes prepared statements, transactions, Argon2id, and TLS via rustls, and its v1.4.1 release specifically patches two certificate-validation advisories.

However, it is not a drop-in replacement for BlueG MySQL R41-4. Its own migration guide documents removed natives, changed Pawn handle tags, changed argument order, changed cache return conventions, changed mysql_format placeholder semantics, and removal of mysql_connect_file. It is licensed GPL-3.0, which requires a separate distribution/compliance review. Do not switch the project dependency on the basis of feature claims alone.

## Sources inspected

- Repository: https://github.com/NullSablex/mysql_samp
- Release v1.4.1: https://github.com/NullSablex/mysql_samp/releases/tag/v1.4.1
- Security guide: https://github.com/NullSablex/mysql_samp/blob/v1.4.1/docs/security.md
- Migration guide from R41-4: https://github.com/NullSablex/mysql_samp/blob/v1.4.1/docs/migration.md
- Installation guide: https://github.com/NullSablex/mysql_samp/blob/v1.4.1/docs/installation.md
- open.mp forum project announcement and release discussion: https://forum.open.mp/showthread.php?tid=3822

Release metadata:
- Latest inspected release: v1.4.1, published 2026-10-23.
- Linux asset: mysql_samp.so, 7,251,760 bytes, SHA-256 2bf77c628ead3b1df0b36c923cff0c9d89ea9644faf9ec63f220f380545efd19.
- Include: mysql_samp.inc, SHA-256 9161b946b09ed203ad9bd6e5f4dae7913d18781957fe89585efcfd839a6b2cc0.
- Optional open.mp naming include: mysql_samp_omp.inc, SHA-256 6b80411efc7c7ed50888217bb73c76bc126c3bd21e34fa4dc2846574403fd538.
- Release notes say the Linux binary target is i686-unknown-linux-gnu.
- Release v1.4.1 updates rustls-webpki and webpki-roots to address RUSTSEC-2026-0382 and RUSTSEC-2026-0381. The release notes still mention an informational unmaintained rustls-pemfile warning inherited from the dependency chain.

These are publisher-provided release digests, not independent verification of downloaded bytes or binary provenance. Recompute the digest after local download.

## Security features claimed and documented by the project

The v1.4.1 README and security guide document:
- prepared statements that bind values over the MySQL binary protocol;
- TLS using rustls, with certificate verification enabled by default and optional CA pinning / mutual TLS;
- Argon2id password hashing with stated defaults of 19 MiB, 2 iterations and 1 lane;
- non-blocking query and password-hash workers with bounded queues;
- forced utf8mb4 on new pool connections;
- sql_mode-aware escaping;
- memory and resource caps;
- no SQL query text written by the plugin itself to its logs, while OnQueryError still passes query text to the gamemode;
- TLS fail-closed behavior when the server does not support encryption.

The security guide describes a live MariaDB 11.8 TLS test, including rejection of a self-signed certificate. These are project-maintainer documented tests, not independent certification and not proof against the BR9LO database.

The v1.4.1 release specifically updates rustls-webpki and webpki-roots for two certificate-path distrust advisories. This is a positive maintenance signal, but the project's dependency and advisory status must be rechecked before adoption.

## Migration impact from current R41-4 gamemode

The project's own migration guide lists significant source changes:
- replace `#include <a_mysql>` with `#include <mysql_samp>`;
- remove Pawn tags `MySQL:`, `Cache:`, `ORM:`, `MySQLOpt:` and related enum tags;
- `mysql_connect_file` and `mysql_global_options` are removed;
- `mysql_tquery` maps to `mysql_query`; `mysql_query` is now threaded by default;
- old synchronous `mysql_query` behavior requires `MYSQL_SYNC`, and is refused inside callbacks;
- cache row/field counts and numeric cache reads change from by-reference output parameters to return values;
- most calls move the connection ID to the first argument;
- `mysql_format` changes: R41-4 `%s` was raw, whereas mysql_samp `%s` escapes and `%r` is raw;
- logging level values and ORM error enums change;
- several result-set and SQL-file functions are removed.

The current gamemode uses typed `MySQL:g_SQL`, `mysql_connect_file`, `mysql_tquery`, R41-4 cache functions, and `%e` escaping. A migration therefore needs a deliberate adapter or a reviewed rewrite, plus a comprehensive source audit. A simple include swap would be unsafe.

## Licensing and distribution

The GitHub repository declares GPL-3.0 and the README says derivative work must keep source open under the same license. This project must review whether and how distributing the plugin binary alongside the gamemode affects obligations, notices, corresponding source availability, and downstream hosting/distribution. Do not make legal assumptions; obtain an appropriate licensing review before shipping this dependency.

## Comparison with existing candidates

| Candidate | Main advantage | Main risk / migration cost | Current decision |
|---|---|---|---|
| BlueG MySQL R41-4 | Already integrated and pinned in CI; lowest immediate code risk | Legacy dependency; TLS and ABI still unverified on host | Keep as current development dependency |
| Knogle MySQL R42 | Familiar legacy Pawn names; open.mp component; bundled MariaDB library and CI symbol checks | Runtime ABI, TLS and semantic compatibility still unverified | First compatibility harness candidate |
| mysql_samp v1.4.1 | Modern security feature set, recent certificate-validation fixes, i686 release | GPL-3.0; major Pawn API and behavior migration | Secondary candidate; no adoption yet |
| Mac-Andreas omp-MySQL v1.1.0 | Native component, prepared statements and TLS-first design | Distinct API/config; mandatory TLS and runtime behavior need PoC | Keep under evaluation |

## Required isolated gates

1. Confirm exact BR9LO host architecture, OS, libc, OpenSSL policy, and provider rules through read-only evidence. Do not upload or execute a candidate binary on BR9LO.
2. Verify release asset SHA-256 locally and inspect ELF class, machine, dynamic dependencies, exported/imported symbols, and component/legacy entry points.
3. Compile a separate test gamemode against the exact v1.4.1 include. Do not modify the production gamemode's include.
4. Exercise every API used by this repository: connect/config, mysql_tquery equivalent, callback dispatch, query errors, affected rows, cache read/write, escaping, transactions, and resource cleanup.
5. Test TLS using a disposable database: valid CA, unknown CA, expired cert, hostname mismatch, plaintext-only endpoint, and confirm TLS active through the documented native.
6. Verify Argon2id hash format and cost, worker saturation behavior, timeout handling, and safe migration/rehash from existing BCrypt hashes. Existing BCrypt hashes must not be discarded.
7. Review GPL-3.0 distribution obligations and complete dependency/license notices before any production use.
8. Run isolated concurrent registration, duplicate-key, reconnect/slot reuse, and callback failure tests.
9. Record exact binary/include hashes, test evidence, rollback and compatibility decision.

## Decision

Do not adopt mysql_samp v1.4.1 now. It is a secondary candidate for a separate proof-of-concept only. Keep BlueG R41-4 in the active gamemode until R42 or another candidate passes the same controlled compatibility tests and a dependency decision is reviewed. No gamemode, schema, migration, configuration, binary, BR9LO, deployment, or Lemehost changes are included in this evaluation.

## Project boundary

The current CI validates Pawn source compilation and AMX creation against BlueG R41-4. It does not validate mysql_samp binaries, live TLS, DB connectivity, runtime callbacks, or gameplay. AUTH-01 through AUTH-19 remain planned test cases, not executed tests. The Lemehost GunGame server must remain untouched.
