# BR9LO helper and deployment transport security audit

Status: source/configuration review only. No BR9LO API call, server connection, helper execution, upload, SFTP connection, or workflow dispatch was performed.

Reviewed: 2026-12-17
Scope: `tools/br9lo-termux.sh`, its local parser tests, the staging `deploy-sftp.yml` workflow, and the exact SFTP action commit referenced by that workflow.

## Findings

### 1. Termux configuration parser

Implemented on this branch:
- Configuration is parsed as data; it is never sourced or evaluated as shell code.
- The file must be a regular non-symlink file owned by the current user.
- Group/other permission bits are rejected.
- Duplicate and unknown keys are rejected.
- Server ID and API key values are restricted to explicit character sets.
- Local parser tests verify shell-expression rejection, duplicate/unknown keys, unsafe mode, leaf and parent symlink rejection, oversized files, and overlong lines without network access.

Remaining hardening:
- The leaf-file symlink check and subsequent open are separate operations; a same-user local race is not eliminated.
- Parent-directory ownership/symlink policy is not checked.
- The parser now rejects a symlinked `.config`/`br9lo` parent, requires the parent to be owned by the current user and not group/world-writable, requires the private config directory to be owned by the user with no group/other permissions, caps the file at 4 KiB, and caps each line at 1,024 characters. Regression tests cover parent-directory symlinks, oversized files, and overlong lines. The separate leaf symlink-check/open race remains a same-user TOCTOU limitation.

### 2. Termux HTTPS upload target and remote path

The helper fixes the API origin to `https://panel.br9lo.com` and uses curl with HTTPS-only protocol selection and TLS 1.2 minimum. Curl's normal certificate and hostname verification remain enabled; this is CA-based TLS validation, not certificate/public-key pinning.

The helper obtains `.attributes.url` from the API's upload endpoint and passes it directly to curl. It does not validate the returned URL's scheme, hostname, port, user-info, or redirect behavior against an approved upload-host allowlist. The API response is therefore trusted to select the destination that receives the local file.

The `upload` and `list` commands accept caller-supplied remote directory strings. They are URL-encoded as query parameters, but the helper does not enforce an approved root, canonicalize path segments, reject `..`, reject control characters, or cap path length. The interactive confirmation is an accident-prevention prompt, not an authorization boundary.

Do not add an assumed allowlist or default upload root. The approved upload destination roots and the panel's legitimate signed-upload hostnames/ports must be confirmed from documentation or owner policy before implementing enforcement. Until then, do not run the upload command.

### 3. SFTP workflow host-key verification

The staging `.github/workflows/deploy-sftp.yml` file has its production deploy job disabled with `if: ${{ false }}`. It is not authorized to run.

The workflow pins `wlixcc/SFTP-Deploy-Action` to commit `a5ccb9c6211a94cc59404f0fdb2a9936a6dfee64`, restricts the intended artifact to one AMX file under `/gamemodes/`, sets `sftp_only: true`, and sets `delete_remote_files: false`.

However, inspection of the exact pinned action source shows it invokes SSH/SFTP with `-o StrictHostKeyChecking=no` in both password and private-key paths. The workflow supplies only a connection timeout in `sftpArgs`; it does not provide a pinned host key or a trusted `known_hosts` file. The action's own hard-coded option disables OpenSSH host-key verification, so adding only `StrictHostKeyChecking=yes` to the caller arguments is not a verified fix.

This is a release blocker if the workflow is ever considered for reactivation. Replace the action with a reviewed SFTP implementation that validates a pinned host key/fingerprint (or a pre-provisioned, independently verified `known_hosts` entry), then test mismatch rejection in an isolated SSH/SFTP test server. Do not re-enable the current deploy job.

Exact upstream source inspected: https://github.com/wlixcc/SFTP-Deploy-Action/blob/a5ccb9c6211a94cc59404f0fdb2a9936a6dfee64/entrypoint.sh

### 4. Scope and authorization boundary

- The BR9LO helper has no delete, download, config-edit, SQL-import, startup-change, or power/restart command.
- The current parser CI runs only local syntax/static/parser tests; it does not call the panel or upload files.
- The repository's SFTP deploy job remains disabled.
- No server was accessed and no production secret was read, printed, or used.

## Required decisions before further code changes

1. Confirm the exact allowed remote directory roots for listing and upload.
2. Confirm the legitimate signed-upload hostname/port set returned by the panel, so the helper can reject unapproved upload destinations without guessing.
3. Choose whether HTTPS CA validation is sufficient or whether certificate/public-key pinning is required for the panel and upload host.
4. Approve a host-key verification design and trusted fingerprint/known_hosts provisioning method for any future SFTP workflow.

Until these are resolved, retain the current disabled deployment state and do not use the write-capable helper command.
