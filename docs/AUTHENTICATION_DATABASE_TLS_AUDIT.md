# Authentication database transport security audit

Status: source review only; no database connection or TLS handshake has been tested.
Reviewed: 2026-12-13
Branch baseline: staging at the time this audit branch was created.

## Findings

### 1. TLS is not configured by the current gamemode

The current `gamemodes/IndonesiaRoleplay.pwn` calls `mysql_connect_file(MYSQL_CONFIG_FILE)`. It does not call `mysql_init_options` or `mysql_set_option` before connecting.

The tracked `mysql.ini.example` contains only hostname, username, password, and database placeholders. It does not provide a CA certificate path, client certificate, client key, or cipher policy.

BlueG MySQL R41-4's include exposes the `SSL_ENABLE`, `SSL_KEY_FILE`, `SSL_CERT_FILE`, `SSL_CA_FILE`, `SSL_CA_PATH`, and `SSL_CIPHER` options. Its API exposes `mysql_init_options`, `mysql_set_option`, and `mysql_connect`; the `mysql_connect_file` declaration accepts only a filename and has no option-handle parameter.

Therefore this repository does not currently demonstrate that remote database traffic is encrypted or that the server certificate is verified. Do not mark AUTH-14 passed and do not use a remote production database until the connection setup is redesigned and tested against the exact R41-4 binary.

### 2. Do not guess the R41-4 INI extension format

The source review confirms the public Pawn declarations but has not yet verified whether the R41-4 `mysql.ini` parser accepts TLS keys or maps them to connection options. Do not add undocumented INI keys to `mysql.ini.example` and assume they work.

A safe follow-up implementation must use an API path that demonstrably passes an options handle configured with `SSL_ENABLE` and a trusted CA file, or prove from the exact R41-4 parser source that equivalent INI settings are supported. It must fail closed if required TLS configuration is absent or invalid.

### 3. Required verification before acceptance

- Inspect the exact R41-4 tag's option creation, INI parsing, and connection setup source.
- Decide how private CA material is provisioned without committing it to Git.
- Confirm server certificate and hostname verification behavior with the exact linked MariaDB/MySQL client library.
- Test a valid CA, an invalid CA, an expired certificate, and a hostname mismatch against a disposable remote database.
- Confirm plaintext connections are rejected by policy.
- Keep credentials and certificate private keys out of source control and logs.
- Record AUTH-14 as not tested until the negative cases fail as expected.

## Scope and safety

This is a repository source/documentation audit only. It does not connect to a database, change schema, migrate data, upload files, alter BR9LO, restart a server, or affect Lemehost. No production operation is authorized.

## References

- BlueG R41-4 Pawn include: https://github.com/pBlueG/SA-MP-MySQL/blob/R41-4/a_mysql.inc.in
- BlueG R41-4 native implementation: https://github.com/pBlueG/SA-MP-MySQL/blob/R41-4/src/natives.cpp
- BlueG R41-4 release: https://github.com/pBlueG/SA-MP-MySQL/releases/tag/R41-4
