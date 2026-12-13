# SA-MP to open.mp migration audit — IndonesiaRoleplay

Status: repository review completed; runtime and host checks remain blocked pending an isolated staging environment.
Reviewed against: open.mp server installation and SA-MP migration guides, plus the current `staging` repository tree.
Review baseline: staging commit `4b0fae2c45df5054d0c0f8b95921da886c8a1a50`.

## 1. Executive assessment

The current staging gamemode is already written against `#include <open.mp>`; this is not a full legacy gamemode conversion. The repository currently contains a small authentication/development scaffold, not a complete roleplay mode. Its Pawn compile workflow produces an AMX artifact, but does not package or validate an open.mp server, native plugin binaries, components, a runtime configuration, a database connection, or gameplay.

**Migration status: partially prepared; not ready for hosted runtime or production.**

The two official guides establish the broad migration process:
- Install the open.mp server release appropriate to the host OS.
- Place gamemodes, includes, plugins, components, side scripts, and server configuration in their corresponding locations.
- Convert the source include from `a_samp` to `open.mp`, then resolve deprecated functions, tag/prototype mismatches, and const warnings.
- Configure the main script and required plugins/components in the configuration format shipped with that open.mp release.
- Use Linux `.so` binaries on Linux; Windows `.dll` files are not Linux plugins.
- Verify the actual release and dependency compatibility rather than copying example versions or plugin lists blindly.

## 2. Repository facts observed on staging

| Area | Observed state | Assessment |
|---|---|---|
| Gamemode | `gamemodes/IndonesiaRoleplay.pwn` includes `open.mp`, `a_mysql`, and `samp_bcrypt` | Include-level migration is already in place |
| Server config | No `config.json` is tracked | Runtime configuration still needs to be authored against the exact server release |
| Legacy config | No active `server.cfg` is tracked in the repository | Do not infer hosted configuration from repository contents |
| Includes | CI fetches pinned open.mp stdlib, BlueG MySQL R41-4, and samp-bcrypt 0.4.2 includes | Compile dependencies are pinned; this does not validate native binaries |
| Plugins/components | No plugin or component binaries are tracked | Linux runtime packages and ABI compatibility remain unverified |
| Filterscripts | No project filterscripts are currently tracked | No side-script entries are currently evidenced |
| Database | Fresh schema and one hash-width migration exist | Database integration and migration rehearsal remain outstanding |
| CI | Staging workflow validates source, compiles Pawn, verifies AMX, and uploads a review artifact | Compile/static evidence only; no deployment |
| Runtime tests | Authentication runtime test plan lists AUTH-01 through AUTH-14 | Test cases are planned, not executed |
| Production workflow | `deploy-sftp.yml` contains an unconditional false deployment gate | Do not enable or run it; it targets the legacy Lemehost deployment path |

## 3. Source compatibility review

### Already aligned

- The gamemode uses `#include <open.mp>`, not `#include <a_samp>`.
- The authentication implementation uses BCrypt through the pinned samp-bcrypt 0.4.2 include rather than `SHA256_PassHash`.
- The staging compiler uses a pinned open.mp Pawn compiler and pinned open.mp standard include commit.
- The source currently does not show YSI includes, FCNPC, YSF, SKY, Pawn.CMD, Pawn.RakNet, sampvoice, or Discord connector usage.

### Still requiring verification

- Review every native and callback against the exact pinned open.mp standard include and runtime version. A successful compile is necessary but does not prove runtime native availability.
- The current source includes BlueG MySQL R41-4 and samp-bcrypt 0.4.2. Obtain the exact Linux `.so` artifacts from their authoritative release/build sources, record architecture and SHA-256, inspect dynamic dependencies, and test loading on an isolated open.mp instance.
- Confirm plugin/component placement from the actual open.mp package and plugin's open.mp-specific instructions. Do not infer that a plugin belongs in `components/` solely from its name or from an example list.
- Do not add plugins mentioned in generic examples unless repository source actually calls their natives.
- If YSI is introduced later, use the open.mp migration guide's YSI-5.x requirement rather than retaining YSI-4.
- If old Pawn code is imported later, audit the migration guide's examples: deprecated pool-size functions, old SHA-256 password hashing, untagged callback parameters, const-correctness, textdraw spelling, and format specifier warnings. The current small source does not establish that all these legacy patterns exist.

## 4. Runtime packaging and configuration checklist

The following is a target checklist, not a generated production configuration:

- [ ] Record exact open.mp release tag, archive name, checksum, and release date.
- [ ] Confirm host OS, CPU architecture, libc/runtime libraries, and whether the host accepts the Linux x86 server build.
- [ ] Extract the official server package in an isolated staging directory and retain its shipped directory structure.
- [ ] Place the compiled `IndonesiaRoleplay.amx` in the server's `gamemodes/` directory.
- [ ] Install only required include files in the compiler's include path; includes are not runtime plugins.
- [ ] Install matching Linux MySQL and BCrypt plugin binaries only after architecture, ABI, dependencies, checksums, and open.mp compatibility are verified.
- [ ] Place plugins in `plugins/` or components in `components/` according to the exact package and plugin documentation.
- [ ] Create `config.json` from the schema shipped with the selected open.mp release. Configure the main script entry for `IndonesiaRoleplay` and only the required legacy plugin/component entries.
- [ ] Keep RCON disabled unless there is a reviewed operational requirement; if enabled, use a unique strong secret stored outside source control.
- [ ] Keep database configuration private (for example, a protected server-root `mysql.ini` if supported by the exact BlueG plugin build); never commit credentials.
- [ ] Confirm log rotation, file permissions, service account, restart policy, and backup/restore procedures with the host.
- [ ] Capture startup logs and verify that the server, AMX, plugins, components, and database initialize without missing-library or unresolved-native errors.

Do not copy the example `legacy_plugins` list or example `config.json` fragments from the migration tutorial verbatim. The tutorial includes illustrative plugins that are not evidenced as dependencies in this repository, and the component/plugin placement must be checked against the exact release and plugin build.

## 5. Linux architecture and plugin ABI gate

The official Linux installation guide describes the Linux server package as a 32-bit application and lists enabling i386 support plus required runtime packages on Ubuntu/Debian. This is an installation-guide baseline, not proof of BR9LO's host architecture or package permissions.

Before any runtime installation:
1. Obtain written confirmation of BR9LO's operating system, server binary architecture, plugin ABI, and permission to run the selected open.mp release.
2. Check the ELF class and machine type of the server and each plugin binary.
3. Inspect each plugin's shared-library dependencies using an appropriate Linux inspection tool in the isolated environment.
4. Confirm that all dependencies exist on the host and that the plugin release explicitly supports the selected open.mp runtime.
5. Start a disposable server with no production data and verify plugin load messages and native registration.

A 32-bit server package does not imply every available plugin build is compatible. Do not mix x86 and x86_64 artifacts.

## 6. Database and authentication gate

Current source-level dependencies:
- BlueG MySQL R41-4 Pawn API.
- samp-bcrypt 0.4.2 Pawn API.
- `mysql.ini.example` as a template; the real credential-bearing `mysql.ini` must remain private.
- InnoDB account schema with unique username and `password_hash VARCHAR(255)`.

Required before acceptance:
- Verify the exact plugin binary's INI format and SSL/TLS options against its matching source/release.
- Verify remote DB TLS certificate validation, database version, network reachability, and least-privilege account grants.
- Rehearse schema creation and migration on a disposable database with a verified backup and restore.
- Execute AUTH-01 through AUTH-14 from `AUTHENTICATION_RUNTIME_TEST_PLAN.md` and record actual pass/fail evidence.
- Verify the operation-scoped `OnQueryError` behavior with AUTH-10. A failure rejects pending sessions of the same operation type, but R41-4 does not provide per-request player/session correlation, so same-operation requests remain grouped.
- Test duplicate registration under concurrent requests against the actual database engine.
- Test disconnect/reconnect and player-slot reuse with real asynchronous callbacks.
- Define a safe legacy-account password reset/re-registration process. Existing SHA-256 hashes cannot be converted to BCrypt without plaintext passwords.

## 7. Current blockers and evidence classification

| Gate | Current evidence | Status |
|---|---|---|
| Pawn static validation | Staging validator and compile workflow | Implemented |
| Pawn compilation | CI produces non-empty AMX artifact | Verified by CI |
| open.mp package startup | No isolated host startup evidence | Not tested |
| Linux plugin binary architecture | No exact runtime binary evidence | Not tested |
| Plugin ABI/dependency loading | No server startup log from isolated host | Not tested |
| MySQL connection/TLS | No isolated DB integration evidence | Not tested |
| BCrypt callbacks under runtime | Include compiles; callback behavior not exercised | Not tested |
| Authentication gameplay | 14-case plan exists | Not tested |
| BR9LO compatibility | Existing read-only inventory does not establish open.mp runtime or plugin ABI | Unconfirmed |
| Production migration/rollback | No approved plan or verified production backup | Not authorized |

## 8. Safe next actions

1. Continue source and documentation review on a work branch based on `staging`.
2. Add automated static checks for migration invariants only where checks can be precise and non-brittle.
3. Research authoritative Linux release artifacts for BlueG MySQL R41-4 and samp-bcrypt 0.4.2; record architecture, checksum, and dependencies before proposing any package.
4. Obtain host capability details through read-only inspection or provider confirmation.
5. Build an isolated staging package and test database only after an environment is explicitly available and approved for that purpose.
6. Review all resulting diffs and CI before merging.

## 9. Production safety boundary

This audit does not authorize any production operation. Do not upload files, change BR9LO configuration, install plugins, run database migrations, restart a server, change the active gamemode, or perform cutover. Do not modify, stop, move, or delete the legacy Lemehost GunGame server. The existing production workflows must remain locked until a separately reviewed plan and explicit approval are provided.

## References

- open.mp, [Installation / SA-MP migration](https://open.mp/docs/server/Installation)
- open.mp, [Linux Server Installation](https://open.mp/docs/server/LinuxServerInstallation)
- open.mp, [GitHub releases](https://github.com/openmultiplayer/open.mp/releases)
- BlueG MySQL plugin, [R41-4 source and releases](https://github.com/pBlueG/SA-MP-MySQL)
- samp-bcrypt, [project source and releases](https://github.com/Sreyas-Sreelal/samp-bcrypt)


## 10. Release metadata snapshot checked during this audit

The following metadata was read from the projects' GitHub Releases API on 2026-12-13. This is a snapshot, not a guarantee that these are still the newest releases when deployment occurs.

| Project | Release checked | Linux artifact metadata | Audit interpretation |
|---|---|---|---|
| open.mp server | `v1.6.7.3218` | `open.mp-linux-x86.tar.gz`; published SHA-256 `0f7bfe70bb68ea780fe24a910b69412046e53d10feb65a9d4a9de8ff1f7f1329` | Official x86 Linux package exists; verify host architecture and release freshness at packaging time |
| samp-bcrypt | `0.4.2` | `samp-bcrypt-linux-x86.zip`; published SHA-256 `c966a29bb6fd18f9e07d0e77d7f5281d4fa011ba5b858ad59bdf85cfbac7823f` | Official Linux x86 asset and digest are published; still requires extraction, ELF/dependency inspection, and runtime test |
| BlueG MySQL | `R41-4` | `mysql-R41-4-Debian.tar.gz`, `mysql-R41-4-Debian-static.tar.gz`, and `mysql-R41-4-CentOS7.tar.gz`; no asset digest was exposed in the release metadata response | Release is dated 2017-09-10; age and missing published digest make independent provenance/checksum verification and isolated compatibility testing mandatory |

Release references:
- [open.mp v1.6.7.3218](https://github.com/openmultiplayer/open.mp/releases/tag/v1.6.7.3218)
- [samp-bcrypt 0.4.2](https://github.com/Sreyas-Sreelal/samp-bcrypt/releases/tag/0.4.2)
- [BlueG MySQL R41-4](https://github.com/pBlueG/SA-MP-MySQL/releases/tag/R41-4)

Do not place these values into a production download workflow without a fresh release check and a separately reviewed artifact-verification process. In particular, the existence of a Debian archive does not establish its ELF architecture, linked-library requirements, or compatibility with the host's open.mp build.
