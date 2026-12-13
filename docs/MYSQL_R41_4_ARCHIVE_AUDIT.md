# MySQL R41-4 Linux archive inspection

This procedure is a local, read-only compatibility pre-check. It does not install the plugin, contact a database, start open.mp, or upload anything to BR9LO.

## Termux prerequisites

Install the inspection utilities once:

```sh
pkg update
pkg install bash coreutils file binutils tar unzip
```

Find the archive that was saved in Android Downloads:

```sh
ls -lah ~/storage/downloads | grep -i mysql
```

Run the repository helper against the exact archive filename:

```sh
bash tools/inspect-mysql-r41-4.sh "$HOME/storage/downloads/EXACT_ARCHIVE_NAME"
```

If the archive is inside a directory named `mysql-R41-4`, list it first and pass the actual archive path. Do not assume the directory itself is an archive.

## What the helper checks

- Archive integrity and supported archive format (`.tar.gz`, `.tgz`, or `.zip`).
- SHA-256 digest of the original archive (record this with the filename).
- Presence of a Linux MySQL plugin shared object (`mysql.so` or `mysql_static.so`).
- ELF class and machine type; expected target for the currently documented open.mp Linux x86 package is ELF32 / Intel 80386.
- Dynamic dependency names reported by `readelf`, plus companion `log-core.so` / MariaDB libraries when present.

The helper extracts to a temporary directory and removes it on exit. It never executes the plugin binary. A successful result only establishes that the archive's plugin binary has the expected ELF format. It does not establish open.mp ABI compatibility, resolve dependencies on BR9LO, prove native registration, or prove a MySQL connection.

## Required follow-up gates

1. Preserve the archive filename and SHA-256 output.
2. Review the exact archive layout and release provenance against the official R41-4 release.
3. Determine the BR9LO host architecture and available runtime libraries through an authorized read-only inspection.
4. In an isolated disposable Linux x86 environment, inspect dependencies with `ldd` (never use `ldd` on untrusted binaries), load the plugin with the matching open.mp build, and check native registration.
5. Run the documented authentication/database test matrix against a disposable database with least-privilege credentials and TLS where supported.
6. Only after review and explicit approval may a separate BR9LO deployment plan be considered.

BlueG R41-4 is an older release. Its published repository instructions describe a 32-bit Linux plugin and note runtime dependencies such as the MariaDB client library and `log-core.so`. The actual archive variant matters: Debian/static packages can differ. Do not infer compatibility from the include compiling successfully.

## Current project boundary

No production files are changed by this procedure. Do not upload the archive or plugin, edit BR9LO configuration, run migrations, restart the BR9LO server, or touch the legacy Lemehost server as part of this audit.


## Official asset retrieval (optional)

The official R41-4 GitHub release exposes both Linux Debian archives:
- `mysql-R41-4-Debian-static.tar.gz`
- `mysql-R41-4-Debian.tar.gz`

The release API does not publish a SHA-256 digest for either asset; no upstream digest is available for independent verification. Therefore, the helper below records a locally computed SHA-256 for repeatability but cannot claim that it matches an independently published upstream digest. Download only from the official release URL and preserve the local digest with the file.

From the repository root in Termux:

```sh
pkg install bash curl coreutils tar unzip file binutils
MYSQL_INSPECTOR="$PWD/tools/inspect-mysql-r41-4.sh" \
  bash tools/fetch-mysql-r41-4-assets.sh
```

The helper downloads both official Debian variants, prints their local hashes, and invokes the read-only archive inspector. The static and dynamic variants are compared separately; neither is automatically selected for deployment. The static label does not mean the whole plugin has no shared-library dependencies.

Official release metadata: https://github.com/pBlueG/SA-MP-MySQL/releases/tag/R41-4


## CI archive findings (2026-12-13)

Both official R41-4 Debian Linux archives were downloaded in GitHub Actions and inspected with `file` and `readelf`. Neither archive's GitHub release metadata provides a published SHA-256 digest. The values below are therefore CI-observed download hashes for traceability, not upstream-authenticated checksums.

| Official archive | CI-observed SHA-256 | Plugin ELF | Dynamic dependency distinction |
|---|---|---|---|
| `mysql-R41-4-Debian-static.tar.gz` | `2e24aabfb7d674a454961e341a7df219f65069d273c44d4323e5199a59f135be` | ELF32 / Intel 80386 | `log-core.so`, `librt.so.1`, `libstdc++.so.6`, `libm.so.6`, `libgcc_s.so.1`, `libc.so.6`, `ld-linux.so.2`; no `libmysqlclient.so.18` entry |
| `mysql-R41-4-Debian.tar.gz` | `b630b983813682ae09870a78d1e03c797099f39ae8a73ba14a8a574b59278fd9` | ELF32 / Intel 80386 | Same baseline dependencies plus `libmysqlclient.so.18` |

Both packages include `log-core.so`. The static package is therefore only static with respect to the MySQL client dependency; it is not a fully self-contained binary. The static archive is the better candidate for a disposable Linux x86 loader test because it avoids the explicit `libmysqlclient.so.18` dependency. This is a test-priority decision only, not production approval.

The inspection completed successfully in CI run:
https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49058391010

Remaining gates: inspect open.mp and BCrypt ELF dependencies, verify runtime loader resolution in a disposable Linux x86 environment, load plugins under the exact open.mp version, confirm native registration, then run database TLS and authentication scenarios. No plugin was loaded in this CI run.
