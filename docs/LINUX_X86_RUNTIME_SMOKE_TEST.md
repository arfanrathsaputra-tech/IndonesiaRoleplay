# Isolated Linux x86 runtime smoke test

Status: CI harness proposal. Runtime evidence is produced only when the dedicated workflow job completes successfully.

## Purpose

The static artifact audit proves that the pinned open.mp, samp-bcrypt, and BlueG MySQL R41-4 archives contain the expected ELF32 / Intel 80386 objects. This smoke test advances one step: it runs the verified Linux x86 server and loads the two pinned legacy plugins inside an ephemeral Ubuntu GitHub Actions runner with 32-bit runtime libraries enabled.

The test is deliberately isolated. It does not connect to a database, does not use production credentials, and does not access BR9LO or Lemehost. It starts the gamemode without `mysql.ini` and expects the gamemode to take its documented fail-closed MySQL-unavailable path.

## What a pass proves

- The open.mp Linux x86 server executable can start on the selected Ubuntu runner with installed i386 runtime libraries.
- The MySQL R41-4 Debian-static plugin (`plugins/mysql.so`) and its `log-core.so` companion can be found by the dynamic loader. The plugin is configured under `pawn.legacy_plugins` using the base name `mysql`, as specified by open.mp and BlueG packaging metadata.
- samp-bcrypt 0.4.2 can be loaded as a legacy plugin.
- The gamemode AMX reaches `OnGameModeInit` and fails closed when no database configuration is supplied.

## What a pass does not prove

- Compatibility with the Lemehost/BR9LO host OS, libc, kernel, or provider policy.
- A successful MySQL connection, database permissions, schema correctness, TLS handshake, or certificate verification.
- BCrypt hashing/verification callbacks, timeout behavior, or player authentication.
- Client connectivity, gameplay, GunGame behavior, performance, or production readiness.

The MySQL archive does not publish an upstream SHA-256 digest. The job records the downloaded archive's local digest for traceability but does not label it publisher-verified. open.mp and samp-bcrypt assets are checked against their pinned published digests.

## Runtime boundary

All native binaries are executed only on the disposable GitHub-hosted runner. No production server files, configuration, database, SQL migration, or credentials are read or changed. No binary is uploaded to BR9LO/Lemehost. GunGame remains untouched.

A successful smoke test is a separate evidence category from the Pawn compile and AMX artifact checks. The 19 authentication runtime scenarios remain untested until a disposable database and controlled client harness are added.

## Configuration and package naming

BlueG R41-4 Debian-static packages the plugin as `plugins/mysql.so`, not `mysql_static.so`. The open.mp configuration keys `main_scripts` and `legacy_plugins` belong inside the top-level `pawn` object. The smoke harness follows those names and paths; it does not rename the plugin artifact to an invented basename.
