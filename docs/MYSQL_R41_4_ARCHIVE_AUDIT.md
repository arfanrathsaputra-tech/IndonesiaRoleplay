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
