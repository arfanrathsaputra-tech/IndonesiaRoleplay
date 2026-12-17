# Character persistence save path — implementation and acceptance contract

Status: design/acceptance contract for the next runtime change. No save callback, timer, spawn activation, or production operation is added by this document.

Baseline: `feature/character-creation-runtime`, which contains account-owned character creation, ownership verification, asynchronous state loading, and fail-closed spawn gates.

Related contracts:
- `docs/CHARACTER_FOUNDATION.md`
- `docs/CHARACTER_PERSISTENCE.md`
- `database/migrations/003_character_persistence.sql`

## 1. Current verified boundary

The runtime can load a complete position/stat snapshot after verifying both the selected character ID and owning account ID. It rejects missing rows, NULL fields, stale session/operation tokens, and out-of-range values. It deliberately leaves `g_CharacterSpawnReady` false.

The database migration creates `character_positions` and `character_stats` with all-NULL initial snapshots, all-or-nothing CHECK constraints, foreign keys, and cascade cleanup. CI tests the migration against disposable MariaDB. There is not yet a Pawn runtime save path.

Do not enable spawn or gameplay merely because a row exists or the load callback succeeded. A complete, valid snapshot and an approved first-spawn policy are separate prerequisites.

## 2. Save operation contract

A save operation must capture a server-side snapshot only when all of these are true:

- The player is connected and authenticated.
- A character is selected and its ownership was verified.
- The selected character ID and account ID are positive and unchanged.
- Character state has been loaded and the player has explicitly passed the future spawn-ready transition.
- No save for the same character/session is already pending.
- Position, angle, interior, virtual world, skin, health, and armour pass the same validation rules as the loader.

Never accept position, skin, health, armour, account ID, or character ID from a client command/dialog as authoritative input.

## 3. Database write semantics

The write must be a single InnoDB statement that updates the position and stats snapshot together, scoped by both character and account ownership. A multi-table UPDATE joining `characters`, `character_positions`, and `character_stats` is a suitable R41-4-compatible candidate:

```sql
UPDATE characters AS c
JOIN character_positions AS p ON p.character_id = c.id
JOIN character_stats AS s ON s.character_id = c.id
SET p.pos_x = ?, p.pos_y = ?, p.pos_z = ?, p.angle = ?,
    p.interior_id = ?, p.virtual_world = ?, p.updated_at = CURRENT_TIMESTAMP,
    s.skin_id = ?, s.health = ?, s.armor = ?, s.updated_at = CURRENT_TIMESTAMP
WHERE c.id = ? AND c.account_id = ?;
```

This is a design example; the active R41-4 Pawn implementation must use its documented `mysql_format` escaping/format rules and validated numeric values. Do not switch plugin APIs or copy placeholder syntax from mysql_samp/R42.

The statement must update both snapshots or neither. Missing state rows, lost ownership, or a deleted character must not be treated as a successful save. The callback must distinguish enqueue failure, SQL error, and a valid update result. Avoid logging full SQL, coordinates, credentials, or personal data.

Do not use the affected-row count alone as the success signal. MariaDB UPDATE reports changed rows by default, not merely rows matched; an idempotent save whose values are already equal can legitimately report zero changed rows. Conversely, a zero-row result can also mean the owner/child-row join matched nothing. The runtime must disambiguate these cases, for example with an explicit per-snapshot revision/operation marker written by the same statement and verified in a follow-up owner-scoped readback. Do not assume timestamp updates solve this unless the chosen column precision and behavior are proven on MariaDB 10.11. The current schema uses second-precision TIMESTAMP columns. The disposable SQL regression test now issues an identical owner-scoped multi-table UPDATE without touching timestamps and asserts `ROW_COUNT() = 0`; this makes the idempotent case explicit without conflating it with a missing-owner case.

## 4. Asynchronous callback and session safety

Before dispatch:
1. Capture immutable account ID, character ID, session token, and save-operation token.
2. Mark the save pending for that exact character/session.
3. Reject duplicate save dispatches until the prior operation resolves or is safely superseded.
4. Check the boolean return from `mysql_tquery`; an enqueue failure must clear pending state and report a safe failure.

In the callback:
1. Check connection and session token before touching per-player memory.
2. Check selected character ID, account ID, save-operation token, and pending state.
3. Ignore stale callbacks without changing the current session.
4. Clear pending state only for the matching operation.
5. Never announce persistence success before the database callback confirms success.

On disconnect:
- Capture a final server-observed snapshot before clearing the player slot, but only if the character had reached the approved spawn-ready state.
- The disconnect save must be scoped by immutable character/account IDs and must not mutate player-slot state after disconnect.
- A subsequent connection reusing the same player ID must not inherit or be affected by the old save callback.
- A disconnect write is a final best-effort save, not the only persistence mechanism.

## 5. Save cadence and lifecycle decisions

Do not hard-code an unreviewed save interval. Before enabling runtime saves, choose and test:
- Periodic checkpoint interval and maximum acceptable data-loss window.
- Which server-observed lifecycle events trigger an immediate save (for example, controlled position changes, death/respawn, interior/world transitions, and disconnect).
- Whether a dirty-state flag suppresses redundant writes.
- Behavior when the database is unavailable, a save is pending at shutdown, or the player disconnects during a write.
- Whether a failed periodic save retries with bounded backoff or marks the session non-interactive.

A timer must not issue overlapping saves for one character. Shutdown must not assume asynchronous work has drained unless the plugin exposes a tested drain/flush contract.

## 6. Required tests before spawn can be enabled

| ID | Scenario | Required result |
|---|---|---|
| PERSIST-01 | Valid selected character saves complete snapshot | Both tables contain the same successful snapshot and timestamps |
| PERSIST-02 | Position or stats contain NULL/invalid values | Save rejected before SQL dispatch |
| PERSIST-03 | Character ID belongs to another account | Zero rows updated; no state disclosure |
| PERSIST-04 | Position table row or stats row is missing | Save fails closed; no partial snapshot |
| PERSIST-05 | Two save triggers fire close together | At most one in-flight save per character/session |
| PERSIST-06 | Disconnect occurs while save is pending | Old callback cannot mutate a reused player slot |
| PERSIST-07 | Player slot is reused before old callback returns | New session remains unchanged |
| PERSIST-08 | Database outage or SQL constraint failure | Pending state resolves safely; no false success |
| PERSIST-09 | Server stops while saves are pending | Behavior matches a tested flush/drain policy |
| PERSIST-10 | Server crash between checkpoints | Recovery loses no more than the approved checkpoint window |
| PERSIST-11 | Concurrent update and character deletion | FK/join behavior prevents orphan or partial state |
| PERSIST-12 | Reconnect after successful save | Loader restores exactly the committed server snapshot |

These tests must run against a disposable MariaDB instance and an isolated open.mp runtime with the exact pinned plugin binaries. SQL-only tests do not pass the Pawn callback or player-slot-reuse tests.

Current database-level regression coverage has been added to `tools/test-character-migration.sh`: it exercises a single owner-scoped multi-table UPDATE, confirms a non-owner cannot change either table, verifies a CHECK failure does not partially update the position table, and verifies a missing stats row makes the joined save a no-op. `tools/validate-staging.sh` asserts that these regression cases remain present. This covers SQL semantics only; it does not implement or validate the Pawn async save callback, timer, disconnect handling, or player-slot reuse.

## 7. Spawn readiness remains a separate gate

The current design identifies Pershing Square, Los Santos, as a candidate first-spawn area, but does not contain a verified pedestrian coordinate, ground Z, facing angle, collision clearance, or in-game client evidence. The map bounds are not spawn coordinates.

Before setting `g_CharacterSpawnReady` true:
- Verify a safe pedestrian point in the unmodified base game world using an actual client/runtime.
- Record X/Y/Z, facing angle, interior, virtual world, and skin policy in a reviewed configuration/data file.
- Test collision, nearby traffic, ground placement, reconnect, and fallback behavior.
- Confirm that the loaded snapshot is valid, or use only an explicitly approved first-spawn path for a genuinely new character.
- Ensure `OnPlayerRequestSpawn`, `OnPlayerSpawn`, chat, commands, and all gameplay handlers share the same readiness gate.

No spawn coordinate or initial skin/health/armour value is invented by this contract.

## 8. Rollout and safety

- Extend the schema only through a versioned migration with disposable MariaDB coverage, backup verification, and a tested rollback/compensation plan.
- Do not run this migration or any other migration on BR9LO production.
- Do not upload files, alter BR9LO configuration, restart, or cut over without a separate reviewed plan and explicit approval.
- Do not change, stop, move, or delete the legacy Lemehost server.
- Keep all secrets in GitHub Actions Secrets or private server configuration; never place credentials in source, fixtures, or logs.

## 9. Release gates

| Gate | Evidence required |
|---|---|
| Pawn compile | Current pinned compiler and includes |
| Static validation | Save invariants and spawn gates asserted |
| Database integration | Atomic multi-table update and failure cases on disposable MariaDB |
| Plugin compatibility | Exact open.mp/MySQL/BCrypt Linux x86 binaries load on the target-equivalent isolated image |
| Runtime callbacks | Async save, timeout, query error, disconnect and slot reuse tests |
| In-game testing | Spawn point, movement, persistence, death/interior/world transitions and reconnect |
| Production readiness | All gates above, verified backup/restore, reviewed rollback plan and explicit approval |

A passing compile or disposable SQL test is not evidence of production readiness.

## Disconnect snapshot caveat

Do not make `OnPlayerDisconnect` the first or only place where live position is sampled. The open.mp callback reference notes that some player functions may be unreliable during disconnect, while the `GetPlayerPos` reference separately warns about unreliable values in that callback. The open.mp callback note says the broader disconnect issue is solved in open.mp, but this is not a substitute for a tested lifecycle path on the exact server build.

Required implementation policy:

- Capture and persist periodic/checkpoint snapshots while the player is connected and the character is active.
- Treat disconnect save as a best-effort final checkpoint only, never as the recovery guarantee.
- If a final snapshot cannot be read or validated, retain the last committed checkpoint; never overwrite it with zeroes, stale slot data, or an incomplete snapshot.
- Test quit, timeout/crash, kick, and player-ID reuse separately on the pinned open.mp build. A timeout/crash cannot be assumed to execute a graceful final save.
- On disconnect, copy immutable account/character IDs and the validated snapshot before clearing player-slot state. Any async completion must not mutate a newly connected player's slot.
