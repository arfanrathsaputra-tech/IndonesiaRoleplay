# MySQL R42 open.mp compatibility audit

Status: research and isolated evaluation only. This document does not approve a database-driver switch, production binary installation, schema change, or BR9LO deployment.
Repository baseline: staging commit b199a515d63eb02604b43c092fb80996eef368b3.
Research snapshot: 2026-12-13.

## Executive finding

Knogle's SA-MP-MySQL R42 is a stronger candidate for a controlled open.mp compatibility proof-of-concept than an unverified generic legacy plugin: its release is explicitly described as a MySQL component for open.mp, its README documents Linux packaging, and its R42 CI includes Linux symbol checks and open.mp unit tests.

It is still not proven compatible with the BR9LO host. Keep the currently pinned BlueG R41-4 integration unchanged until an isolated test proves binary loading, dependency resolution, native registration, database connectivity, TLS behavior, async callbacks, and the current gamemode's complete query/cache behavior.

## Sources and pinned release evidence

- Repository: https://github.com/Knogle/SA-MP-MySQL
- R42 release: https://github.com/Knogle/SA-MP-MySQL/releases/tag/R42
- R42 source commit: 0493eb386e7f6518396aa7b957dd4e1db3183aba
- R42 Pawn include template: https://github.com/Knogle/SA-MP-MySQL/blob/R42/a_mysql.inc.in
- R42 Linux symbol checker: https://github.com/Knogle/SA-MP-MySQL/blob/R42/scripts/ci/check-linux-mysql-symbols.sh
- R42 CI: https://github.com/Knogle/SA-MP-MySQL/blob/R42/.github/workflows/ci.yml
- R42 example login script: https://github.com/Knogle/SA-MP-MySQL/blob/R42/example_scripts/login_system-cache.pwn
- Official open.mp installation guide: https://open.mp/docs/server/Installation

Release metadata inspected:
- Tag: R42
- Published: 2026-08-31
- Linux archive: mysql-linux.tar.gz
- Asset SHA-256: 2920b9dd4d6c64ddbd5c695db03e892b12b4dbc688f5128655027a1a313dc423
- Archive size: 548,188 bytes
- Windows archive: mysql-R42-win32.zip (not relevant to BR9LO's Linux host unless its OS changes).

The digest is release metadata and must still be checked against the exact locally downloaded archive before extraction or use. It does not establish that the archive is safe, ABI-compatible, or suitable for BR9LO.

## R42 documented packaging and build evidence

The R42 README says the Linux package contains:
- components/mysql.so
- libmariadb.so.3 in the server root

It states that the Linux runtime dependency is 32-bit and that the official archive bundles the MariaDB Connector/C library. It also documents a 32-bit Linux build using FORCE_32_BIT=ON.

The R42 CI source includes:
- a Linux dynamic-symbol check that confirms mysql.so has a NEEDED entry for libmariadb.so.3;
- comparison of mysql_* imports against symbols exported by the packaged libmariadb.so.3;
- open.mp unit-test execution;
- a non-blocking Ubuntu 22.04 compatibility probe while Ubuntu 20.04 remains the stated Linux CI baseline.

These are meaningful build-time safeguards, but they do not establish BR9LO's host ABI, libc, OpenSSL, component loader behavior, or live database connectivity.

## Pawn API compatibility observations

The R42 include template retains familiar legacy names, including:
- mysql_connect and mysql_connect_file
- mysql_close
- mysql_tquery and mysql_pquery
- mysql_query
- mysql_format
- mysql_errno and mysql_error
- cache row/field/result accessors
- ORM functions
- SSL option enum values (SSL_ENABLE, SSL_KEY_FILE, SSL_CERT_FILE, SSL_CA_FILE, SSL_CA_PATH, SSL_CIPHER)

The example login script uses mysql_tquery, callback parameters, cache row access, cache_save/cache_set_active/cache_delete, and a connection race-check token. This suggests source-level migration may be less disruptive than moving to a wholly different API.

However, do not assume binary or semantic drop-in compatibility. Compare the exact R42 include generated from a_mysql.inc.in with the pinned R41-4 include, including native signatures, enum values, callback behavior, cache ownership/lifetime, query dispatch return values, error callback semantics, and SSL defaults. Compile and execute a disposable compatibility harness before touching the production gamemode.

## Risks and open questions

1. R42 is a community-maintained open.mp component, not the official open.mp server release. Review maintenance, CI, issues, release provenance, license and dependency notices.
2. Confirm whether the R42 package is actually ELF32 Intel 80386, and inspect every NEEDED dependency and RPATH/RUNPATH. Do not infer the BR9LO architecture from an old SA-MP inventory.
3. Confirm that the bundled libmariadb.so.3 resolves every imported symbol for the exact mysql.so asset. The project's CI script checks this relationship, but repeat it against the downloaded release package.
4. Confirm TLS negotiation and certificate identity verification against the exact MariaDB/MySQL server version and CA chain. Presence of SSL option enums does not prove TLS is enabled by default or that identity is verified.
5. Compare R41-4 and R42 query callback/error semantics. Existing OnQueryError grouping and mysql_tquery dispatch-failure assumptions must be revalidated.
6. Verify BCrypt integration independently; the database driver does not replace samp-bcrypt or validate its callback lifecycle.
7. Confirm server provider policy allows the required shared library beside the component and preserves the package directory layout.

## Required isolated proof-of-concept gates

- Obtain read-only evidence for BR9LO architecture, OS, libc and OpenSSL. No binary upload or execution on BR9LO during this audit.
- Download R42 only to a local Termux download directory or isolated Linux test VM. Verify SHA-256 before extraction.
- Inspect archive paths, file types, ELF class/machine, NEEDED entries, RPATH/RUNPATH, and symbol compatibility. Do not execute binaries on Android/Termux.
- Generate and diff the R42 Pawn include against the pinned R41-4 include. Review every native and enum used by the current gamemode.
- Compile a disposable Pawn harness using the exact R42 include and pinned open.mp standard includes.
- Start a disposable Linux open.mp server with only the R42 component and bundled dependency. Verify component load, native registration, shutdown/restart, and absence of unresolved libraries.
- Use a disposable database and least-privilege account. Test TLS enabled, valid CA, untrusted CA, expired certificate, hostname mismatch, and plaintext rejection.
- Exercise SELECT/INSERT, duplicate-key errors, cache lifecycle, callback order, query dispatch rejection, query execution errors, reconnects, slot reuse, worker saturation and timeouts.
- Verify the existing authentication flow, password hash read/write, and registration duplicate handling against the exact runtime.
- Record exact binaries, hashes, versions, redacted logs, test outcomes, backup and rollback procedure.

## Decision

Decision: R42 is the leading MySQL driver candidate for an isolated open.mp proof-of-concept, but it is not approved for adoption yet. Continue development on the pinned BlueG R41-4 dependency until all gates pass and the result is reviewed. No dependency, gamemode, schema, migration, mysql.ini, open.mp config, BR9LO, deployment, or Lemehost changes are included in this audit.

## Current project test boundary

- Pawn compile and AMX validation are not plugin runtime tests.
- AUTH-01 through AUTH-18 are test-plan cases; their presence in documentation does not mean they were executed.
- Database TLS, callback behavior, plugin loading and gameplay remain unverified on a real server.
- BR9LO production changes and cutover require a separate reviewed plan and explicit approval.
- The legacy Lemehost GunGame server must remain untouched.
