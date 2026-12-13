# Headless Client Legacy Bridge Integration Audit

## Scope and source snapshot

This audit inspects the public MIT-licensed `marhenrik635-oss/mcponmysamp` bridge as a candidate for a disposable local open.mp test harness. The inspected upstream `main` tree was at commit `a4d7072c74b3fc4d7937f2db4f9483f9c4c71ec2` (2026-12-13).

Relevant upstream files:

- `mcp_gta_samp/remote.py`: Python side of the shared-file queue.
- `scripts/remote_control.luau`: RakClient-side polling, command parser, and dialog call.
- `README.md`: documents local/owned/authorized server use only and explicitly excludes public-server automation.

No source from that repository is copied into this project. This document records an interoperability review only.

## Confirmed dialog path

1. The Python wrapper `RemoteControl.dialog(dialog_id, button, list_item, input_text)` calls `command("dialog", [...])`.
2. The Python transport serializes the command as `<id>|<kind>|<arg...>` in the `rcq` shared key.
3. The Luau script polls `rcq`, parses the pipe-delimited fields, and dispatches `sampSendDialogResponse(did, btn, item, inp)`.
4. The script writes a response to `rcr`. That response indicates the local command handler completed; it is not an acknowledgement from open.mp.
5. The server-side proof must still be a matching `OnDialogResponse` event and a client-observed fixture marker such as `DIALOG_PROBE_RESPONSE_RECEIVED`.

## Blocking interoperability findings

### 1. Legacy parser loses empty fields

The upstream parser uses `string.gmatch(raw, "[^|]+")`. Lua's pattern matches non-empty runs only, so a trailing empty password/input field is omitted. An empty field in the middle is also collapsed. The dialog dispatcher then receives fewer than four arguments or shifted values.

### 2. Pipe characters are not escaped

The same parser treats every literal `|` as a field separator. A dialog input containing a pipe is split into multiple arguments and cannot be reconstructed. This is a data-integrity failure, not merely a display issue.

### 3. The upstream bridge is not IRP1-aware

The IRP1 codec and dispatcher in this repository are reference components. The inspected upstream bridge still emits and parses the legacy pipe format. The new dispatcher is therefore not callable by that bridge until both ends are deliberately switched to IRP1 in one compatible change.

### 4. Local dispatch is not server receipt

The current Lua dialog branch calls `sampSendDialogResponse`, clears its local active-dialog flag, and responds `ok`. This is evidence of local handler completion only. It does not establish successful packet transmission, server acceptance, or Pawn callback execution.

### 5. Encoding is not yet proven end-to-end

The upstream queue is read and written as UTF-8 text on the Python side, while the game protocol and RakClient bindings have their own string serialization behavior. The inspected code does not by itself prove the exact wire encoding for Indonesian text, accented characters, or non-Latin input. Do not claim CP1251/UTF-8 fidelity until a disposable server fixture verifies bytes and callback content.

## Regression model

`tests/python/test_headless_legacy_pipe_audit.py` mirrors the exact non-empty-field splitting behavior used by the inspected Luau parser. It demonstrates the empty-field and delimiter failures and contrasts them with the already-tested IRP1 reference codec.

These tests are not a live client test and do not import or execute the upstream project.

## Integration acceptance gates

Do not connect this candidate to any non-disposable endpoint. Before adopting it:

1. Replace legacy framing on both Python and Luau sides atomically with the IRP1 request/response contract.
2. Verify empty input, pipe, percent, newline, and Indonesian Unicode through the actual shared queue and client callback.
3. Validate dialog ID (0..32767), button (0/1), list item (-1 or non-negative), argument count, and frame limits before calling the client API.
4. Correlate each response to a unique request ID; serialize queue access and reject stale responses.
5. Make the response distinction explicit: `dispatch_invoked` is local dispatch; only a fixture marker emitted from Pawn and observed by the client proves server callback receipt.
6. Run the test only against a disposable localhost open.mp instance with fixture gamemode. No production or public endpoint.

## Project safety boundary

This audit does not change production configuration, server files, database contents, credentials, or runtime state. It does not connect to `45.138.16.241:8334` or any Lemehost production endpoint. GunGame remains untouched. No deployment is part of this work.
