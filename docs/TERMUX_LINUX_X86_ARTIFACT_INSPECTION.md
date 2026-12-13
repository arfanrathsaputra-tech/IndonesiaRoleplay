# Termux Linux x86 artifact inspector

This helper downloads the exact official open.mp and samp-bcrypt Linux x86 release assets, verifies their published SHA-256 digests, lists archive entries, extracts into a dedicated workspace, and inspects ELF headers and dependency names. It never executes a downloaded binary, installs a plugin, connects to a database, or accesses BR9LO/Lemehost.

## Termux prerequisites

Install the inspection tools:

```sh
pkg update
pkg install bash curl coreutils tar unzip file binutils findutils gawk grep
```

Download the script from the isolated development branch after it is merged, or fetch it directly from that branch:

```sh
mkdir -p ~/IndonesiaRoleplay-tools
curl -fL "https://raw.githubusercontent.com/arfanrathsaputra-tech/IndonesiaRoleplay/work/termux-linux-x86-artifact-inspector/tools/inspect-linux-x86-artifacts.sh" -o ~/IndonesiaRoleplay-tools/inspect-linux-x86-artifacts.sh
chmod +x ~/IndonesiaRoleplay-tools/inspect-linux-x86-artifacts.sh
bash -n ~/IndonesiaRoleplay-tools/inspect-linux-x86-artifacts.sh
bash ~/IndonesiaRoleplay-tools/inspect-linux-x86-artifacts.sh
```

Optional workspace argument:

```sh
bash ~/IndonesiaRoleplay-tools/inspect-linux-x86-artifacts.sh "$HOME/IndonesiaRoleplay-audit"
```

The script pins and verifies these assets:

| Component | Asset | SHA-256 |
|---|---|---|
| open.mp v1.6.7.3218 | `open.mp-linux-x86.tar.gz` | `0f7bfe70bb68ea780fe24a910b69412046e53d10feb65a9d4a9de8ff1f7f1329` |
| samp-bcrypt 0.4.2 | `samp-bcrypt-linux-x86.zip` | `c966a29bb6fd18f9e07d0e77d7f5281d4fa011ba5b858ad59bdf85cfbac7823f` |

Official sources:
- https://github.com/openmultiplayer/open.mp/releases/tag/v1.6.7.3218
- https://github.com/Sreyas-Sreelal/samp-bcrypt/releases/tag/0.4.2

## Critical Termux limitation

Termux runs Android-native programs using Android's Bionic C library and the device's native CPU architecture. The release assets above are Linux x86 (32-bit Intel) binaries. On a typical Android ARM64 phone, Termux is suitable for downloading, hashing, listing, and inspecting these files, but it is not a valid runtime environment for the Linux x86 server/plugin stack. Do not infer runtime compatibility from a successful `file` or `readelf` check.

The script reports ELF class, machine type, and DT_NEEDED names only. It does not run `ldd`, because dependency inspection with `ldd` can execute an untrusted ELF interpreter. Do not execute these binaries in Termux.

## Interpreting the output

- Both archives must pass SHA-256 verification before extraction.
- The candidate stack is expected to contain ELF32 / Intel 80386 objects.
- Any different ELF class or machine must be reviewed; do not force-load it.
- Missing dynamic libraries, plugin API mismatches, symbol resolution, native registration, and MySQL TLS behavior must be tested later in a disposable Linux x86 environment matching the intended server distribution.
- The BlueG MySQL R41-4 archive remains a separate manual inspection because its GitHub release metadata does not publish a digest. Use `tools/inspect-mysql-r41-4.sh` for its local archive pre-check.

This is a development-only artifact audit. It does not authorize or perform production upload, configuration changes, database changes, SQL migrations, restart, or deployment. Keep GunGame active.
