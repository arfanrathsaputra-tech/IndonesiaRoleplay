# IRP1 file-queue transport adapter

Status: isolated adapter prototype; not yet integrated with a game client.

## Purpose

Candidate A's Python bridge writes a single `rcq` command file and waits for a
single `rcr` response file. Its existing pipe-delimited framing loses empty
arguments and splits literal pipe characters. The repository's IRP1 codec
already defines a strict, percent-encoded frame format. This adapter adds a
single-flight Python transport that uses that codec for the same two-file
queue shape.

## Contract

- Request: `IRP1|REQ|<request-id>|<command>|<field-count>|<encoded-fields...>`
- Response: `IRP1|RES|<request-id>|<status>|<field-count>|<encoded-fields...>`
- `rcq` contains one complete ASCII request frame; `rcr` contains one
  complete ASCII response frame.
- Requests from one transport instance are serialized. Multiple instances
  must not share the same directory concurrently.
- The response request ID must match before the command is accepted.
- Files are replaced atomically; a timeout removes only the request frame
  written by this transport instance.
- Fields are UTF-8 at the IPC boundary. This does not establish the encoding
  required by the game's RakNet wire protocol.

## Current integration boundary

`tools/headless_remote_transport.py` is a standalone adapter. It is not a
drop-in replacement for Candidate A's `RemoteControl` class until the
upstream Luau script is changed to decode IRP1 requests and encode IRP1
responses. In particular, the upstream script currently parses
`rcq` with `string.gmatch(raw, "[^|]+")` and emits responses with
`table.concat(out, "|")`; those paths must not be mixed with IRP1 frames.

The Lua-side integration must:
1. require `tools/headless_protocol.lua` (or an equivalent pinned copy);
2. call `decode_request(raw)` and reject malformed frames before dispatch;
3. encode every success and error using `encode_response(request_id, status, fields)`;
4. preserve empty result fields and correlate the exact request ID;
5. retain the existing dialog dispatch call only after validating its four
   arguments, then report dispatch status without claiming server receipt.

A local `ok` response only proves the client script dispatched
`sampSendDialogResponse`. The disposable server must separately emit
`DIALOG_PROBE_RESPONSE_RECEIVED` from Pawn `OnDialogResponse` before a
dialog round-trip can be counted as successful.

## Scope and safety

This adapter does not implement RakNet/RPC, convert UTF-8 to CP1251, build or
launch a RakClient, connect to any server, or test player authentication.
The adapter tests use temporary local directories and simulated peers only.
Do not point it at production or `45.138.16.241:8334`. Keep AUTH-01..AUTH-19
unpassed until real isolated server-side evidence exists.
