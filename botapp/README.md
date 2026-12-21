# Unified bot foundation

This is the first, deliberately non-integrated runtime slice for the unified IndonesiaRoleplay bot application. It uses only the Python standard library and exposes a loopback-only `GET /health` endpoint.

## Run locally

```sh
python -m botapp.server
```

Then open `http://127.0.0.1:8088/health`.

## Test

```sh
python -m unittest discover -s tests -v
```

## Current guarantees

- All nine planned modules are registered but disabled.
- No Discord, GitHub write, AI-provider, database, game-server, shell, SFTP, or production adapter exists.
- No credentials are loaded or required.
- The HTTP listener rejects non-loopback bind addresses.
- The only route is read-only health status; unknown routes return 404.
- This is not yet an always-on deployment and does not claim any integration is operational.

Do not enable external modules until a sandbox runner, provider-side secret storage, least-privilege identities, signed webhook validation, budget limits, and independent test gates have been implemented and reviewed.
