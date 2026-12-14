# BR9LO host and instance compatibility audit

Reviewed: 2026-12-15
Scope: public BR9LO hosting documentation compared with the read-only inventory already recorded for server identifier `48d56631`.

## Executive finding

BR9LO's public knowledgebase advertises support for both SA-MP and open.mp, and documents Pterodactyl file management plus MariaDB/MySQL database integration. This establishes that the provider offers an open.mp-capable hosting product in general. It does **not** establish that this particular server allocation is running open.mp, has the correct egg/image, exposes a compatible plugin ABI, or has database access configured.

The existing read-only inventory for server `48d56631` remains the stronger evidence for this instance: it showed an older SA-MP runtime, no `plugins/` directory, no open.mp runtime, no `IndonesiaRoleplay.amx`, no `mysql.ini`, and `server.cfg` selecting `grandlarc`. The client screenshot later showed a successful connection and the Grand Larceny welcome text. Therefore the current instance must still be treated as a legacy SA-MP/Grand Larceny server until a fresh read-only inspection proves otherwise.

## Public provider documentation

BR9LO's knowledgebase (`https://client.br9lo.com/wiki`) states:

- The provider supports open.mp and SA-MP server configuration.
- It describes `config.json` for open.mp and legacy `server.cfg` for SA-MP.
- It documents SFTP file transfer through the panel-provided credentials and port 2022.
- It describes database provisioning through the panel's Databases tab and MariaDB/MySQL-style connection details.

These are provider-level instructions. They are not a guarantee that every existing allocation can be converted in-place, that the current plan grants SFTP/database access, or that the running container supports the exact Linux x86 binaries needed by this gamemode.

## Evidence matrix

| Question | Current evidence | Status |
|---|---|---|
| Does BR9LO advertise open.mp hosting? | Public BR9LO knowledgebase lists open.mp and SA-MP configuration | Provider capability documented |
| Is this instance running open.mp now? | Previous read-only inventory showed older SA-MP; client screenshot says Grand Larceny | Not established; evidence points to legacy SA-MP |
| Is the required open.mp runtime installed? | Previous inventory found no open.mp runtime | Not present at last inspection |
| Are MySQL/BCrypt plugins installed on this instance? | Previous inventory found no `plugins/` directory | Not present at last inspection |
| Is the gamemode AMX present? | Previous inventory found no `IndonesiaRoleplay.amx` | Not present at last inspection |
| Is a private DB config present? | Previous inventory found no `mysql.ini` | Not present at last inspection |
| Does this instance have a MariaDB database and network path? | Provider documents a database feature; no instance-specific DB details or test | Unknown |
| Can the current container load Linux x86 plugins? | CI proves only a disposable Ubuntu runner; no BR9LO container ABI evidence | Unknown |
| Can the instance be converted without affecting the existing mode? | Current `server.cfg` reported `gamemode0 grandlarc 1` | No conversion authorized |

## Required instance-specific checks

Before preparing any runtime package for this allocation, obtain or verify through read-only inspection:

1. Current server software/egg and exact runtime version.
2. Container architecture and operating-system ABI, including libc version and required 32-bit libraries.
3. Whether the panel offers an open.mp-specific reinstall or startup template for this existing allocation, and whether changing it would replace existing files.
4. Exact permitted file-transfer method and whether SFTP is enabled for this allocation.
5. Whether a database is provisioned for this allocation; database host, port, engine/version, network reachability, TLS requirements, and least-privilege grants must be configured privately.
6. Whether `grandlarc` is the intended active mode or whether another legacy mode (including the previously mentioned GunGame) must be preserved.

Do not use provider-level documentation as a substitute for these instance checks. Do not change the current startup command, egg, `server.cfg`, or active gamemode during discovery.

## Compatibility implications for IndonesiaRoleplay

The project currently compiles against open.mp standard includes, BlueG MySQL R41-4, and samp-bcrypt 0.4.2. CI has passed Pawn compilation and an isolated Linux x86 smoke test that loaded the pinned plugins and queried a disposable MariaDB instance. Those results do not prove compatibility with BR9LO's container.

open.mp's official installation guide distinguishes `gamemodes/`, `plugins/`, `components/`, and `config.json`, and warns that some legacy plugins need open.mp-specific builds or component placement. Only dependencies actually used by this source should be installed. The Linux package, native plugins, and their shared-library dependencies must match the host architecture and ABI.

Official references:
- BR9LO knowledgebase: https://client.br9lo.com/wiki
- open.mp installation/migration: https://open.mp/docs/server/Installation
- open.mp Linux installation: https://open.mp/docs/server/LinuxServerInstallation
- open.mp FAQ (SA-MP client compatibility and legacy plugin notes): https://open.mp/docs/faq
- Pterodactyl architecture overview: https://docs.pterodactyl.io/v2/project

## Safe next step

Request an instance-specific confirmation from BR9LO support or obtain a fresh read-only inventory of the allocation's egg/runtime, architecture, SFTP availability, and database feature. If the provider confirms that the current allocation cannot be converted safely, provision a separate open.mp allocation and keep the current Grand Larceny/legacy server untouched. No upload, configuration change, database migration, startup change, or restart is authorized by this audit.
