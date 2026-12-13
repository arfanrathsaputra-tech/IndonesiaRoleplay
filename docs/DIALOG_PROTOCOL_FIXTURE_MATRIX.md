# Disposable Dialog Fixture Matrix

## Purpose and safety

This fixture exercises the open.mp dialog callback contract in a disposable localhost environment. It is not a production gamemode and must not be deployed to a public or production server.

The fixture never prints or stores `inputtext`. Its logs and client marker contain only dialog ID, response, list item, and input length. Use only disposable, non-secret test strings.

## Available cases

On connection, the fixture displays the password dialog. Additional cases are opened with:

- `/probeinput` — `DIALOG_STYLE_INPUT`
- `/probelist` — `DIALOG_STYLE_LIST`
- `/probemsgbox` — `DIALOG_STYLE_MSGBOX`
- `/probepassword` — `DIALOG_STYLE_PASSWORD`

## Expected callback contract

| Case | Action | Expected response | Expected listitem | Expected input |
|---|---|---:|---:|---|
| Password | Submit | 1 | -1 | Submitted disposable value |
| Password | Cancel / ESC | 0 | -1 | Submitted disposable value or empty |
| Input | Submit | 1 | -1 | Submitted disposable value |
| Input | Cancel | 0 | -1 | Submitted disposable value |
| List | Select first row | 1 | 0 | `Bandung` |
| List | Select second row | 1 | 1 | `Jakarta` |
| List | Select third row | 1 | 2 | `Surabaya` |
| Message box | Accept | 1 | -1 | Empty |
| Message box | ESC | 0 | -1 | Empty |

The open.mp callback documentation defines response 1 for the left button and 0 for the right button/ESC; list indices start at zero, and non-list dialogs use -1. Input and password dialogs pass the entered text through `inputtext`. See the official [OnDialogResponse reference](https://open.mp/docs/scripting/callbacks/OnDialogResponse) and [Dialog Styles reference](https://open.mp/docs/scripting/resources/dialogstyles).

## Required transport test values

For the `/probeinput` case, run each value separately through the local client bridge:

1. Empty string.
2. `plain-text`.
3. `A|B` (pipe delimiter).
4. `Bandung — Indonesia` (Indonesian text with a non-ASCII dash).
5. A value containing percent, newline, and tab characters where the client UI permits them.

For every request, compare the request ID, dialog ID, button, list item, and input length across the sender, local dispatch result, and server-side marker. A matching `dispatch_invoked` response proves only local callback execution. A matching `DIALOG_PROBE_RESPONSE_RECEIVED` marker observed from the client proves that Pawn `OnDialogResponse` ran.

The current Pawn fixture deliberately reports only input length, not content. Therefore it cannot yet prove exact byte/codepoint fidelity for Unicode or delimiters. That requires a separate disposable-only verifier that compares a non-secret test vector without writing submitted text to ordinary logs.

## Acceptance gates

- Compile the fixture with the pinned open.mp compiler.
- Run the client and fixture only on localhost/disposable infrastructure.
- Verify all response/button/list-item mappings above.
- Verify empty and delimiter-containing values survive the bridge without argument shifting.
- Verify the client-observed marker is correlated to the request ID.
- Verify Unicode using an explicit byte/codepoint test vector before claiming UTF-8 or CP1251 fidelity.
- Do not connect to public servers or any production endpoint.

## Evidence boundary

This fixture expands test coverage and compiles in CI. It does not itself provide a live RakNet connection, actual client execution, server callback receipt, or encoding proof. No production endpoint, server configuration, database, credentials, or GunGame settings are touched.
