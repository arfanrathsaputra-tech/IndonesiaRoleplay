# Linux open.mp runtime artifact and ABI pin

Status: release metadata review only. No server package or plugin archive has been installed or executed.
Reviewed: 2026-12-13.

## Current candidate release set

This is a reproducible candidate set for an isolated Linux x86 staging instance, not a production approval.

| Component | Candidate | Published artifact | Integrity evidence | Current status |
|---|---|---|---|---|
| open.mp server | v1.6.7.3218 | `open.mp-linux-x86.tar.gz` | SHA-256 `0f7bfe70bb68ea780fe24a910b69412046e53d10feb65a9d4a9de8ff1f7f1329` | Release metadata verified; archive not inspected locally |
| BCrypt plugin | samp-bcrypt 0.4.2 | `samp-bcrypt-linux-x86.zip` | SHA-256 `c966a29bb6fd18f9e07d0e77d7f5281d4fa011ba5b858ad59bdf85cfbac7823f` | Release metadata verified; archive not inspected locally |
| MySQL plugin | BlueG R41-4 | `mysql-R41-4-Debian-static.tar.gz` or `mysql-R41-4-Debian.tar.gz` | GitHub release API did not publish an asset digest; calculate SHA-256 after downloading | Legacy release (2017); binary/ABI inspection required |

Official release sources:

- open.mp v1.6.7.3218: https://github.com/openmultiplayer/open.mp/releases/tag/v1.6.7.3218
- samp-bcrypt 0.4.2: https://github.com/Sreyas-Sreelal/samp-bcrypt/releases/tag/0.4.2
- BlueG MySQL R41-4: https://github.com/pBlueG/SA-MP-MySQL/releases/tag/R41-4

## Architecture and placement

The official open.mp Linux installation guide describes its Linux server package as a 32-bit application. The current server release asset is explicitly named `linux-x86`. The samp-bcrypt release also publishes an explicit `linux-x86` asset. BlueG's MySQL R41-4 build configuration applies `-m32` on UNIX. These clues support testing a matched x86/ELF32 stack first; they do not establish that the Lemehost host has the required ABI or shared libraries.

For a Linux server:
- The open.mp server archive is extracted into an isolated server directory.
- Legacy plugin shared objects belong in `plugins/` and are named in the runtime configuration using the format required by the selected open.mp release.
- Open.mp components belong in `components/`; do not classify a binary as a component unless its own documentation says so.
- Use Linux `.so` artifacts, never Windows `.dll` artifacts.
- The current project uses legacy plugin APIs for BlueG MySQL and samp-bcrypt. Do not move them into `components/` without an explicit open.mp component build and compatibility evidence.

## Mandatory local inspection before runtime

1. Download the exact release archives to a disposable Termux/Linux workspace, not the production server.
2. Verify the published SHA-256 values for open.mp and samp-bcrypt before extraction.
3. Calculate and record the downloaded MySQL archive SHA-256; the R41-4 release metadata does not publish a digest.
4. List archive contents before extraction. Extract only into a temporary directory.
5. Inspect each executable/shared object with `file` and `readelf -h`; expected architecture for this candidate set is ELF32 / Intel 80386.
6. Inspect dynamic dependencies with `readelf -d`. Resolve dependencies only inside a disposable Linux test environment; do not run `ldd` on untrusted binaries.
7. Verify the exact open.mp server startup log reports both plugins loaded and all required natives registered.
8. Run authentication tests against a disposable least-privilege database. Test MySQL TLS with trusted and invalid CA certificates before accepting remote database use.
9. Record versions, archive names, hashes, ELF headers, dependency output, redacted logs, and runtime test results.

## Important compatibility warning

BlueG MySQL R41-4 is a legacy release and is not proven compatible with every current Linux distribution or open.mp runtime. Its Pawn include compiling successfully does not prove that its Linux shared object loads, resolves symbols, or connects to a database. Do not upgrade the live database driver, change the Pawn API, or substitute a different MySQL component as part of this packaging check.

The official open.mp v1.6.7.3218 release notes mention an OpenSSL upgrade to 3.0.13 and deprecate legacy Linux distributions. Therefore, record the test host's libc and OpenSSL versions and verify the actual archive dependencies; a successful compile on GitHub Actions is not evidence that the target host can load these binaries.

## Production and legacy server boundary

- No binary from this document may be uploaded to BR9LO/Lemehost as part of this audit.
- Do not modify production `config.json`, install plugins, change database settings, run SQL migrations, or restart the server.
- Keep the existing GunGame mode active.
- Runtime packaging remains blocked until a separate disposable Linux x86 environment and database are available and all authentication runtime tests pass.


## CI Linux x86 ELF inspection results (2026-12-13)

GitHub Actions downloaded and inspected the pinned official archives without executing any ELF files:
- open.mp v1.6.7.3218: all 26 ELF objects found in the Linux x86 package reported ELF32 / Intel 80386; the server executable is also ELF32 / Intel 80386.
- samp-bcrypt 0.4.2: `plugins/samp_bcrypt.so` is ELF32 / Intel 80386. Its reported dynamic dependencies are `libgcc_s.so.1`, `libpthread.so.0`, `libdl.so.2`, `libc.so.6`, and `ld-linux.so.2`.
- The archive SHA-256 values matched the published digests recorded earlier in this audit.

CI run: https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49058474385

These findings establish architecture consistency only. They do not establish that the binaries load on the intended host, that plugin APIs are compatible, or that the MySQL connection and TLS settings work.


## Runtime dependency-name inspection (CI, 2026-12-13)

The final CI run inspected ELF headers and `DT_NEEDED` entries without running the binaries:
- open.mp `Server/omp-server`: ELF32 / Intel 80386; needs `libdl.so.2`, `libatomic.so.1`, `librt.so.1`, `libpthread.so.0`, `libm.so.6`, `libgcc_s.so.1`, `libc.so.6`, and `ld-linux.so.2`.
- samp-bcrypt `plugins/samp_bcrypt.so`: ELF32 / Intel 80386; needs `libgcc_s.so.1`, `libpthread.so.0`, `libdl.so.2`, `libc.so.6`, and `ld-linux.so.2`.
- All 26 ELF objects discovered in the open.mp Linux x86 archive matched ELF32 / Intel 80386. The BCrypt plugin also matched.
- Published archive digests were rechecked by the inspector: open.mp `0f7bfe70bb68ea780fe24a910b69412046e53d10feb65a9d4a9de8ff1f7f1329`; samp-bcrypt `c966a29bb6fd18f9e07d0e77d7f5281d4fa011ba5b858ad59bdf85cfbac7823f`.

CI run: https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49058532491

This is dependency-name inspection only. The host's actual 32-bit loader, glibc/libstdc++ versions, plugin loading, native registration, MySQL TLS, and runtime behavior remain unverified.
