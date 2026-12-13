# IRP1 dialog dispatcher contract

Status: isolated Lua dispatcher and tests; not connected to a live RakClient.

`tools/headless_dialog_dispatch.lua` is the next layer above the shared
IRP1 codec. It accepts only a `dialog` request with exactly four fields:
dialog ID, button, list item, and input text. It validates integer ranges,
preserves empty and UTF-8 input fields, invokes an injected local dispatch
callback, and returns an IRP1 response with the same request ID. Callback
exceptions and explicit rejection become a generic error response; exception
details are not copied into IPC output.

The dispatcher deliberately injects the actual client API rather than
hard-coding `sampSendDialogResponse`. This makes the validation contract
testable without importing or executing a third-party client script. The
local callback's successful return is reported as `dispatch_invoked`, not
`server_received`.

## Required next integration

When integrating with a client script, the queue poller must:
1. read the complete `rcq` value;
2. pass it to `headless_dialog_dispatch.handle`;
3. inject a callback that calls the client's documented dialog API;
4. store the returned frame unchanged in `rcr`;
5. delete the request only after capturing it, and preserve the response until
   the Python side consumes it.

The old upstream Lua bridge currently parses `rcq` with a pipe splitter and
responds with a legacy pipe-joined string. Do not send IRP1 frames to that
unmodified bridge. Both ends must switch atomically to the same codec.

## Evidence boundary

Lua tests prove only local frame decoding, argument validation, callback
invocation, response correlation, and error handling with a simulated callback.
They do not prove RakNet/RPC transmission, CP1251 conversion, a client-server
handshake, or Pawn `OnDialogResponse`. End-to-end success requires the
disposable open.mp fixture to emit `DIALOG_PROBE_RESPONSE_RECEIVED` after a
real client sends the response. Never point this harness at production or
`45.138.16.241:8334`.
