# Character runtime — implementation and safety plan

Status: design contract for the next Pawn runtime change. This document does not claim that character selection is implemented.

## Current code gap

The authentication callback currently sets the account as logged in and calls `SpawnPlayer` immediately. That is not a valid character lifecycle: login identity and active roleplay character are separate states. The next runtime change must remove that direct spawn path and keep the player in a non-interactive/spectating state until a character is selected and its persistent state is loaded.

## Session state model

Each player session must track these independent values:

- `account_id`: database identity established only by the successful account lookup/login.
- `character_id`: active character, initially zero and assigned only by a successful owner-scoped selection query.
- `session_token`: incremented on connect and disconnect to invalidate callbacks after slot reuse.
- `operation_token`: incremented for every character operation; callback must match both tokens.
- `auth_pending`, `character_pending`, and `character_selected`: separate state flags; do not overload one pending flag for unrelated asynchronous work.

The authenticated account ID must never be accepted from a dialog, command, client variable, or client-supplied query argument.

## Required lifecycle

1. Connect: initialize all account/character state, increment session token, enable spectating.
2. Account lookup: select both `id` and `password_hash` by the server-obtained account username.
3. Login success: set `account_id`; do not spawn. Query characters using only that account ID.
4. Character list: `SELECT id, character_name FROM characters WHERE account_id = ? ORDER BY id ASC`. Render the returned rows in a list dialog and append a create option. Preserve a stable mapping from each displayed row to its database ID; do not treat a dialog row number as a character ID.
5. Character selection: re-read the selected row with both `id = ?` and `account_id = ?`. Only the database result may establish `character_id`.
6. Character creation: validate the name server-side, insert with the authenticated `account_id`, then re-read the inserted row scoped to that same account. Do not select based solely on an insert callback's affected-row count.
7. Load: fetch persistent character state by both `character_id` and `account_id`. Only after all required state has been loaded may the server set `character_selected = true`.
8. Spawn: set an explicit, reviewed spawn configuration and then spawn. The initial spawn location is still a product decision; until it is configured, remain spectating and do not invent coordinates.
9. Disconnect: increment session and operation tokens, clear account and character IDs, and invalidate pending operations.

## Asynchronous callback requirements

Every character callback must check:

- player is still connected;
- callback session token matches the current player session;
- callback operation token matches the current outstanding operation;
- callback type matches the expected operation;
- authenticated account ID is still present;
- selected/loaded character ownership is verified by SQL, not inferred from a prior list.

Reject duplicate dialog submissions while a character operation is pending. Database errors must fail closed and must never be treated as an empty character list. Query error handling must recognize each new callback name and clear only the matching operation. Never clear a newer operation because an older query failed.

## Dialog and data handling

- Use distinct dialog IDs for character list and character creation.
- Treat `listitem` as a zero-based display-row index only.
- Use deterministic ordering for pagination and selection.
- Escape user-provided character names with the MySQL plugin formatter; never concatenate raw input into SQL.
- Enforce the schema's 24-character maximum before inserting.
- Keep character-name syntax and uniqueness policy configurable/uncommitted until product approval; the current migration does not impose either rule.
- Do not impose a slot limit in Pawn or SQL until the account slot policy is decided.

## Spawn and gameplay gate

A successful account login is not sufficient to spawn or use gameplay. The following must require both authenticated account state and an active, loaded character:

- spawn;
- chat and commands;
- money, inventory, jobs, vehicles, properties, factions;
- saving position or any gameplay state.

The spawn callback must reject class-selection spawn attempts while no active character is loaded. The spawn path must use an explicit configured spawn point; no default world coordinates or starting money should be invented.

## Acceptance tests

1. Account A cannot list, select, load, or mutate Account B's characters.
2. Login alone never spawns a player.
3. Empty accounts see the create flow and remain out of gameplay.
4. A selected row maps to the database character ID, not the row index.
5. A stale list dialog cannot select a character after account/session change.
6. Duplicate create/select submissions do not issue duplicate operations.
7. A disconnect followed by player-slot reuse cannot apply an old callback.
8. Failed list, insert, or load queries fail closed; they are not interpreted as an empty account.
9. Character loading is owner-scoped at every query boundary.
10. No spawn occurs before a reviewed spawn configuration and successful character-state load.
11. Character slots, name uniqueness/syntax, deletion, initial skin, and spawn are not silently fixed by implementation.

## Deployment boundary

This work remains a staging-only source change. It must pass Pawn compilation, migration tests, and isolated runtime tests before merge. It must not alter BR9LO or Lemehost, upload native plugins, change active gamemode configuration, or restart either server.
