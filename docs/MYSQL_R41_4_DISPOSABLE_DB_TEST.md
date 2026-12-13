# Disposable MySQL R41-4 connectivity test

Status: CI test harness; it runs only against a disposable MariaDB service created for the GitHub Actions job.

## Purpose

The Linux x86 startup smoke test verifies that open.mp and the pinned MySQL/BCrypt plugin binaries load. This additional test exercises the BlueG MySQL R41-4 connection-file path and an asynchronous query from Pawn code.

The CI job starts a short-lived MariaDB 10.11 service with throwaway credentials, writes a temporary `mysql.ini` inside the ephemeral server directory, starts a dedicated Pawn probe gamemode, and expects the plugin to connect and return `1` from `SELECT 1 AS probe`.

## Evidence required for a pass

- The R41-4 plugin establishes a connection using `mysql_connect_file("mysql.ini")`.
- The Pawn gamemode dispatches `mysql_tquery` successfully.
- The asynchronous callback receives exactly one row and reads integer value `1`.
- CI logs contain both the connection marker and the query-pass marker.

The CI helper does not print the disposable password and does not upload `mysql.ini`. The database service and test credentials exist only for the duration of the CI job.

## Scope limits

This probe does not test the IndonesiaRoleplay player authentication state machine, BCrypt hash/verify callbacks, player dialogs, concurrent registration, stale player-slot callbacks, TLS, schema migration, or compatibility with BR9LO/Lemehost. It does not use production credentials or connect to any production database.

The 19 authentication scenarios in `AUTHENTICATION_RUNTIME_TEST_PLAN.md` remain separate acceptance work. A successful database probe is integration evidence for the plugin connection and query path only, not production readiness.

## References

- BlueG R41-4 include and `mysql_connect_file` native: https://github.com/pBlueG/SA-MP-MySQL/blob/R41-4/a_mysql.inc.in
- BlueG R41-4 test connection file (including `server_port`): https://github.com/pBlueG/SA-MP-MySQL/blob/R41-4/tests/test_data/mysql.ini
- open.mp Linux server installation: https://open.mp/docs/server/LinuxServerInstallation
