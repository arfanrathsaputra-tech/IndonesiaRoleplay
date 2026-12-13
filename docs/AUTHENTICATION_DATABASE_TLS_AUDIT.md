# Authentication database transport security audit

Status: documentation/source review only; no database TLS handshake has been tested.
Reviewed: 2026-12-13

## Findings

### 1. R41-4 supports TLS options in mysql.ini

The current gamemode calls `mysql_connect_file(MYSQL_CONFIG_FILE)`. Although this native accepts only a filename, the R41-4 connection-file format supports connection options inside that INI-like file.

The R40+ MySQL plugin documentation lists these optional fields:

- `ssl_enable` (boolean; disabled by default)
- `ssl_ca_file` and `ssl_ca_path`
- `ssl_cert_file` and `ssl_key_file`
- `ssl_cipher`

This corrects the earlier audit statement that the INI route had no documented TLS configuration. The existing repository `mysql.ini.example` still contains no TLS fields, so the current template does not enable TLS.

### 2. Encryption and certificate verification remain unproven

The existence of `ssl_enable` and CA-related fields is not evidence that the deployed R41-4 binary, its linked client library, and the remote database negotiate TLS correctly or reject invalid server identities.

Do not mark AUTH-14 passed until tests against the exact deployed plugin/client library establish:
- TLS is negotiated for the connection.
- A trusted CA succeeds.
- An untrusted CA fails.
- Expired certificates fail.
- Hostname mismatch fails, if hostname verification is part of the security policy.
- Plaintext connections are rejected by server policy.
- The server's reported TLS cipher/protocol and certificate identity are recorded without exposing credentials.

The R41-4 documentation page describes the connection-file fields and defaults, but runtime behavior must be checked against the exact R41-4 release binary and linked client library.

### 3. Safe configuration requirements

Before enabling TLS in a deployment template:
- Confirm the exact BR9LO host can read the CA file at the configured path.
- Keep private keys and credentials outside Git and out of logs.
- Use a CA trust bundle provisioned through the hosting provider's supported secret/file mechanism.
- Do not assume that setting `ssl_enable = true` alone proves certificate verification.
- Validate all negative certificate cases on a disposable test database before remote production use.

## Required verification

1. Inspect the exact R41-4 tag's connection-file parser and SSL option handling.
2. Inspect the actual Linux plugin archive architecture and dynamic dependencies using the Termux audit helper.
3. Verify BR9LO host architecture/libraries by read-only inspection only.
4. Run AUTH-14 against a disposable remote database with valid and invalid certificate cases.
5. Keep compile, static checks, plugin load, DB integration, and gameplay results separate.

## Scope and safety

This is a source/documentation audit only. No DB connection, schema change, migration, upload, BR9LO configuration, restart, or Lemehost operation has been performed or authorized.

## References

- BlueG MySQL R41-4 include: https://github.com/pBlueG/SA-MP-MySQL/blob/R41-4/a_mysql.inc.in
- BlueG MySQL R41-4 release: https://github.com/pBlueG/SA-MP-MySQL/releases/tag/R41-4
- MySQL R40+ connection-file documentation (lists R41-4): https://samp-th.net/wiki/home/wiki/MySQL.html
- BlueG R41-4 source tree: https://github.com/pBlueG/SA-MP-MySQL/tree/R41-4
