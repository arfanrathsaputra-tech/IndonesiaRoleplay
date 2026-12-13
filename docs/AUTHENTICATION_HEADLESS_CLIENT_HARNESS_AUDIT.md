# Authentication headless-client harness audit

Status: design research only. No third-party client has been installed, built, or connected to this repository's open.mp runtime yet.

Last reviewed: 2026-12-13

## Objective

AUTH-01 through AUTH-19 exercise real player callbacks and dialogs. A useful harness must connect as a protocol-compatible client, receive the server's dialog, send a dialog response through the network protocol, and let the test assert the server-side result. A unit test that calls Pawn callbacks directly is not equivalent to a client round-trip.

The open.mp `OnDialogResponse` callback is invoked when a player responds to a dialog created by `ShowPlayerDialog`. The client must therefore submit a real dialog-response message; merely observing the dialog or creating an NPC does not satisfy this requirement. A separate disposable fixture, `tests/pawn/dialog-roundtrip-probe.pwn`, is included and compiled by CI. It displays a password-style dialog and emits only a redacted callback marker plus input length; it never stores or logs the submitted value. This fixture verifies the client protocol path when run manually, but compilation alone is not a live round-trip test.

## Candidate A: mcponmysamp

Upstream: https://github.com/marhenrik635-oss/mcponmysamp

Reviewed source revision: `a4d7072c74b3fc4d7937f2db4f9483f9c4c71ec2` (main, 2026-08-25).

License: MIT. The project is a Python MCP bridge and does not bundle the game server, headless RakClient executable, or client-side Luau script; those dependencies must be supplied separately.

Relevant implementation reviewed:

- `mcp_gta_samp/remote.py` exposes `wait_dialog`, `get_dialog`, and `dialog`.
- `mcp_gta_samp/mcp_server.py` exposes `bot_wait_for_dialog` and `bot_dialog`.
- `scripts/remote_control.luau` records incoming `RPC_SCRSHOWDIALOG` (RPC 61), then the `dialog` command calls `sampSendDialogResponse(dialogId, button, listItem, inputText)`.
- The bridge's `bot_dialog` reports that the command was dispatched by the client script. That response alone is not proof that the server callback ran or that the database state changed.

Assessment: best current prototype candidate because the inspected code contains both dialog observation and an explicit client-side dialog-response call. It is not yet approved as a CI dependency or proven compatible with the pinned open.mp v1.6.7.3218 server and the exact RakClient executable available to this project.

Important input-fidelity limitation: the inspected bridge serializes commands as pipe-delimited text, and the Luau parser splits each command with a pattern that treats every pipe as a field separator. The dialog input is passed through this queue without escaping. A password containing `|` will therefore not be delivered faithfully. The response channel also uses the same delimiter, so dialog text containing `|` may be parsed incorrectly. Until this protocol is escaped or replaced with length-prefixed/structured encoding and tested, this candidate must not be used for password-character fidelity tests; do not silently exclude such cases from the auth acceptance matrix.

## Candidate B: RakSAMP-cli

Upstream: https://github.com/pavetr1337/RakSAMP-cli

Reviewed source revision: `f75af4cb97fed341cb45b49aff489f9f20665e99` (2026-07-28).

License: no license is declared in the inspected repository metadata or root listing. Do not vendor, redistribute, or copy its code into this project without resolving permission and license terms.

Relevant implementation reviewed:

- The native C++ client supports Linux builds through CMake and ships a LuaJIT scripting interface.
- Its documented API includes `sendDialogResponse(id, button, list, input)`, and its docs describe dialog observation and response handling.
- Its docs describe CP1251 as the wire encoding for server text and conversion to/from UTF-8 on Linux.
- The README exposes operational commands for flood/spam/lag modes. Those features are unnecessary and must never be enabled or connected to a non-disposable target.

Assessment: technically interesting because it offers a native Linux client and a direct dialog response API, avoiding Candidate A's MCP pipe-delimiter issue. However, no declared license, old SA-MP 0.3.7-R2 target, CP1251 text conversion, and exposed traffic-generation features prevent adoption. Any evaluation must be isolated, pin the exact commit, build from source, disable/remove unsafe commands, and test whether open.mp accepts its handshake. Passwords and test cases containing non-CP1251 characters need explicit fidelity checks.

## Candidate C: samp-rakdriver

Upstream: https://github.com/stackvoided/samp-rakdriver

Reviewed source revision: `8bf7a1d417433b37a8ef98ee912683328a0f466c` (2026-09-28).

License: Apache-2.0. Its CMake project describes a native C++17 Linux/Windows build. The README describes a Version 4057 (SA-MP 0.3.7-R1) handshake.

Relevant implementation reviewed:

- `DialogManager::HandleShowDialog` parses incoming dialog fields.
- `DialogManager::BuildDialogResponse` constructs a dialog-response RPC bitstream.
- The current `Application::HandlePacket` / `NetworkWorker` path does not wire an interactive input source to `BuildDialogResponse`; it is a helper, not a complete automated dialog test client.
- The sample app sends on-foot sync periodically, but the source review did not find a test-control API or server-side assertion mechanism.

Assessment: cleanly licensed and plausibly buildable, but not ready to test auth as-is. It requires a narrowly scoped control interface, explicit response dispatch, server-side evidence, and compatibility testing against open.mp v1.6.7.3218. Do not treat its README sequence as proof of a working round-trip.

## Protocol compatibility and open.mp encryption

The pinned disposable server should explicitly set `network.use_omp_encryption = false` for the first compatibility test. The official open.mp config documents this option as disabled by default and states that enabling it turns on additional open.mp packet encryption. The standard legacy protocol works alongside the optional mode, but no inspected candidate has yet been proven with that mode enabled. If production or staging later enables this option, it requires a separate client compatibility test; do not silently inherit a default.

The current Linux x86 smoke helper now writes this setting explicitly into its disposable config. This makes the test protocol assumption visible and reproducible; it does not alter any production configuration.

## Required proof before selecting a harness

1. Pin the upstream source revision and record the license and dependency versions.
2. Build or obtain the client executable from its documented source; do not download unverified prebuilt binaries into CI.
3. Fix or formally constrain each candidate's input transport and add tests for `|`, empty strings, Unicode/CP1251 conversion, and length boundaries. Do not claim password-input fidelity while delimiter or encoding conversions are lossy.
4. Start only a disposable Linux x86 open.mp instance with a dedicated throwaway MariaDB schema and no production secrets.
5. Connect one client and prove the complete round-trip: server sends the registration/login dialog, client receives it, client submits a response, Pawn `OnDialogResponse` records a test-only marker, and the client receives the expected server outcome.
6. Prove the marker is correlated to that test client/session. Do not treat a local client-side "ok" acknowledgement as proof of server execution.
7. Start two independent client processes with separate working directories and shared-control directories. Verify unique nicknames, distinct server player IDs, and independent dialog responses.
8. Exercise concurrent same-account registration and a controlled query failure. Assert both server-side outcomes and database row counts using the disposable schema.
9. Exercise disconnect/reconnect and player-slot reuse with deliberately delayed database callbacks. Confirm a late callback cannot change the new session.
10. Ensure test output never includes password text, BCrypt hashes, connection strings, or full SQL statements.
11. Stop and clean up the disposable server, clients, and database even when an assertion fails.

## Test harness coverage mapping

| Scenario group | Harness capability needed | Additional test fixture or fault injection |
|---|---|---|
| AUTH-01..AUTH-05 | Connect, receive input/password dialogs, submit text, observe server result | Disposable schema and redacted row-count/hash-format checks |
| AUTH-06, AUTH-12, AUTH-19 | Two clients and repeated dialog submissions | Concurrent scheduling and SQL/row-count assertions |
| AUTH-07, AUTH-08, AUTH-11, AUTH-18 | Observe fail-closed response | Controlled disposable DB permission/query failure and recovery |
| AUTH-09, AUTH-17 | Disconnect, reconnect, reuse player slot | Delayed async query/BCrypt callback fixture |
| AUTH-10 | Multiple simultaneous clients and per-request failure isolation | Controlled query failure for one exact request while another succeeds |
| AUTH-15..AUTH-16 | Observe immediate failure and timeout outcome | Test plugin shim or deterministic fault-injection fixture for BCrypt dispatch/callback delay |
| AUTH-13 | Client login/registration flow | Disposable DB schema inspection without exposing hash contents |
| AUTH-14 | Client flow over a database connection configured with TLS | Positive CA verification and negative certificate/transport policy checks |

## CI adoption gate

Do not add the candidate MCP bridge or its game-client binary to the default compile workflow yet. First prove the local protocol round-trip on the pinned open.mp release. Then create a separate opt-in workflow job with:

- pinned source commit and reproducible build instructions;
- a disposable server/database network isolated to the job;
- throwaway credentials created at runtime;
- no host networking, no production endpoint, and no persistent artifacts containing secrets;
- a hard timeout and unconditional cleanup;
- redacted server/client logs and explicit server-side assertions.

The existing CI compile, plugin startup, and disposable MySQL probe remain separate evidence. None of them marks AUTH-01..AUTH-19 as passed.

## Decision

Do not select a candidate yet. Candidate A has an MIT license but a known delimiter-loss bug and requires a separately supplied RakClient. Candidate B (RakSAMP-cli) has a useful native Linux/dialog API but no declared license and exposes traffic-generation commands. Candidate C (samp-rakdriver) is Apache-2.0 and has a dialog-response bitstream helper, but that helper is not wired into an interactive test path. Resolve control-interface design, build reproducibility, encoding fidelity, and real open.mp round-trip evidence before choosing. Do not claim runtime authentication coverage, merge a harness integration, or change any production service based on this research alone.


## Follow-up source and protocol review (2026-12-13)

The Candidate A repository was rechecked at its current default-branch commit, `a4d7072c74b3fc4d7937f2db4f9483f9c4c71ec2`. Its repository declares MIT licensing. Its current README continues to restrict use to local or explicitly authorized servers and says the RakClient/server/compiler binaries are not bundled. This is useful provenance and safety guidance, but does not remove the protocol limitations below.

The current source confirms the delimiter issue at both ends:

- `mcp_gta_samp/remote.py` serializes command arguments with `"|".join(parts)`; its dialog wrapper passes the submitted input as the fourth argument.
- `scripts/remote_control.luau` parses the queue with `string.gmatch(raw, "[^|]+")`. A pipe in a dialog input becomes a new field and the dialog handler reads only `args[4]`; empty fields are also omitted by this parser. The response channel is similarly assembled with `table.concat(out, "|")`.
- The dialog handler calls `sampSendDialogResponse(did, btn, item, inp)`, so the response operation exists in source, but the bridge acknowledgement only means the local client script dispatched the call. The server-side `OnDialogResponse` marker remains the required proof.
- `tests/test_remote.py` exercises a fake Python script-side queue handler using `raw.split("|")`. The inspected tests cover simple values and stale command IDs, but do not establish a live RakClient-to-open.mp dialog exchange or test delimiter/empty-field fidelity.

Decision remains unchanged: Candidate A is the strongest currently inspected prototype, not an adopted dependency. Before use with password dialogs, replace or safely encode the control framing and add round-trip tests for pipe characters, empty values, Unicode/CP1251 conversion, maximum input length, and server-side callback correlation. Then prove the protocol against the pinned disposable open.mp server. Do not vendor the upstream project or its binaries into the default CI workflow at this stage.

## Latest CI status

PR #34 is merged into `staging`. Its post-merge push run [#49087812343](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49087812343) passed both jobs. PR run #49087770812 was cancelled and is superseded by the successful push run. These CI results still do not count as a dialog round-trip or pass any AUTH-01..AUTH-19 scenario.


## Candidate B follow-up: RakSAMP-cli source documentation

The current upstream `DOCS.md` was checked again. It documents a Linux client build, `sendDialogResponse(id, button, list, input)`, dialog RPC hooks, and CP1251-to-UTF-8 conversion for Linux UI input. This makes it a useful technical reference for the response API and encoding boundary. It does not change the adoption decision: the inspected repository still has no root `LICENSE` file, and its README exposes flood/spam/lag features that are outside this project's safe test scope. Do not vendor or execute it as a CI dependency without written licensing clearance, a pinned source build, a restricted test-only build, and isolated compatibility proof. See the upstream [scripting documentation](https://github.com/pavetr1337/RakSAMP-cli/blob/master/DOCS.md#dialogs).

## Local IPC framing reference (not a game-protocol implementation)

This repository now contains `tools/headless_protocol.py` and unit tests in `tests/python/test_headless_protocol.py`. The reference format uses a versioned `IRP1` frame, explicit request/response type, request ID, command/status token, explicit field count, and percent-encoded UTF-8 fields. The delimiter parser uses `split("|")` so empty arguments remain represented. It rejects malformed escapes, invalid UTF-8, wrong field counts, invalid tokens, and oversized fields/frames. The tests cover literal pipe characters, empty strings, percent signs, line breaks, Unicode, malformed/truncated frames, and size/count limits.

The reference codec is intentionally only a local IPC contract and testable Python implementation. It is not yet integrated into Candidate A's upstream Python/Luau bridge, does not implement RakNet/RPC framing, and does not prove that a client can answer an open.mp dialog. Any Lua adapter must implement the same frame contract with strict delimiter-preserving parsing. Separately, the client adapter must convert UTF-8 text to the actual SA-MP wire encoding (CP1251 where required) without lossy substitution; unrepresentable characters must be rejected or handled by an explicitly documented test policy. Never log the submitted password.

The CI unit test result is a protocol-codec unit-test gate only. It must not be counted as a dialog round-trip, player authentication result, or pass for AUTH-01..AUTH-19.


## Latest CI status (PR #35)

PR #35 was merged into `staging` on 2026-12-13. Its CI run [#49088068419](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49088068419) completed successfully in both jobs: Pawn compile/static validation and isolated Linux x86 plugin startup plus disposable MariaDB connectivity. That run predates the new Python IPC codec reference and therefore does not test it. The new branch adds a separate Python unit-test step; its result must be checked on the new PR before treating the codec implementation as validated.

The successful #49088068419 run still does not execute a headless client, a live dialog response, BCrypt callbacks, or any AUTH-01..AUTH-19 scenario.


## Lua parity implementation

A Lua 5.1-compatible module, `tools/headless_protocol.lua`, and standalone tests, `tests/lua/test_headless_protocol.lua`, now mirror the Python `IRP1` framing contract. The Lua parser explicitly preserves empty fields, validates percent escapes and UTF-8 byte sequences, rejects NUL, and enforces the same frame/field/argument bounds. A golden request frame checks the exact percent-encoded representation shared with Python. CI installs Lua 5.1 and runs these tests separately from the Python unit suite.

This improves confidence that a future LuaJIT/Luau-side adapter can implement the same local IPC framing. It still is not connected to Candidate A's queue or a RakSAMP process. CI must pass both language suites before the codec reference is considered consistent; neither suite proves server receipt of a dialog response.


## Official server-side dialog callback evidence

The open.mp server implementation dispatches its dialog response event to Pawn's `OnDialogResponse` with the player ID, dialog ID, response button, list item, and input text. This confirms why a harness must observe a server-side callback marker: a local `sendDialogResponse` return or IPC acknowledgement is not sufficient. References: [open.mp DialogEvents implementation](https://github.com/openmultiplayer/open.mp/blob/master/Server/Components/Pawn/Scripting/Dialog/Events.hpp) and [official omp_dialog callback declaration and parameter documentation](https://github.com/openmultiplayer/omp-stdlib/blob/master/omp_dialog.inc).

## Latest CI status (PR #36)

CI run [#49089673131](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/49089673131) passed both jobs. The compile job passed repository/static validation, **15 Python IPC codec tests**, **7 Lua 5.1 IPC codec tests**, Pawn compilation, disposable probe compilation, AMX verification, and build-artifact upload. The Linux x86 job started open.mp with the pinned plugins and passed the disposable MariaDB R41-4 asynchronous `SELECT 1` probe, then cleaned up the temporary environment.

These are CI and local IPC framing checks only. No headless client was connected; the test dialog fixture was compiled but no client answered it. The run does not establish RakNet client compatibility, CP1251 round-trip fidelity, BCrypt callback behavior, or any AUTH-01..AUTH-19 result. PR #36 remains a draft and is not merged.


## IRP1 file-queue transport prototype (2026-12-13)

A separate development branch adds `tools/headless_remote_transport.py`, a
single-flight Python adapter for the existing two-file `rcq`/`rcr` shared
queue shape. It writes atomic IRP1 request frames, serializes requests within
one transport instance, validates response framing, requires an exact request
ID match, ignores stale/unrelated responses, and removes only its own pending
request on timeout. Four Python tests use temporary directories and a
simulated local peer to exercise delimiter/empty/Unicode preservation, error
responses, stale response correlation, and timeout cleanup.

This is a transport-layer prototype, not an integration with Candidate A.
Candidate A's upstream Luau script still uses the legacy pipe parser and
response encoder. The adapter must not be used against that unmodified script:
both sides must be switched to IRP1 together. The prototype also does not
convert UTF-8 into SA-MP wire encoding, does not implement RakNet/RPC, and
does not prove that `sampSendDialogResponse` reaches Pawn. A local response
must still be correlated with the disposable server's
`DIALOG_PROBE_RESPONSE_RECEIVED` callback marker. No client was connected and
no server endpoint was accessed during this work.
