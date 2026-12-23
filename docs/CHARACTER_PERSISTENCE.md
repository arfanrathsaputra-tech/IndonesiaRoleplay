# Character persistence contract

Status: database storage foundation, account-scoped state loading, and a gated asynchronous snapshot-save path with owner-scoped readback are implemented on the draft runtime branch. Save lifecycle activation and spawn remain disabled.

Migration: `database/migrations/003_character_persistence.sql`
Prerequisites: fresh account schema, then migrations 001 and 002.

## Data model

- `character_positions`: one row per character, keyed by `character_id`; stores X/Y/Z, facing angle, interior ID, virtual world, and last update timestamp.
- `character_stats`: one row per character, keyed by `character_id`; stores skin ID, health, armor, and last update timestamp.
- Both tables use InnoDB foreign keys to `characters(id)`, reject orphan state, and cascade state cleanup when a character is deleted.
- Migration backfills empty state rows for existing characters. An AFTER INSERT trigger creates both empty rows for newly created characters.
- All-null or all-populated CHECK constraints prevent partially written position/stat snapshots. Facing angle must be in [0, 360); health and armor must be non-negative.
- Values remain nullable until a separately approved initialization or save operation writes a complete snapshot. No spawn coordinates, interior/world, skin, health, armor, cash, bank balance, or inventory item is invented here.

## Runtime contract

1. Implemented: load state asynchronously after character verification, using both `character_id` and the authenticated `account_id` in the SQL predicate.
2. Implemented: validate the current player session, selected character, operation token, and expected database operation in the callback.
2a. Implemented: bound the asynchronous state-load wait to 30 seconds. The one-shot timer carries the session, operation, and character identity; success, SQL error, disconnect, and general fail-closed handling cancel it. Timeout invalidates the operation before failing the session, so a late callback cannot mutate the current or a reused player slot. The 30-second value is a defensive timeout, not a latency SLA.
2b. Implemented: the state-load SQL includes a non-secret correlation comment containing player slot, session token, and operation token. The R41-4 `OnQueryError` handler matches the complete query text, so two concurrent sessions issuing the same owner/character SELECT cannot cause one query failure to invalidate both sessions. The comment does not alter the SELECT predicate; ownership remains enforced by both character ID and account ID.
3. Implemented: check all nine nullable columns before reading values and check the success return from every R41-4 typed cache getter. A failed NULL accessor is treated as missing data; a failed typed read stops loading before any state is retained. Missing rows, NULL fields, accessor failures, or values outside the current storage safety bounds remain NOT READY.
4. Implemented: retain the loaded snapshot in server-side player state only. Loading does not move the player, call `SpawnPlayer`, clear spectating, enable chat/commands, or set `g_CharacterSpawnReady`.
5. Implemented foundation: save samples only server-observed position, facing, interior, virtual world, skin, health, and armor; client-supplied state is not accepted as authoritative.
6. Implemented foundation: `StartCharacterStateSave` samples only server-observed values, quantizes them to migration 003 DECIMAL scales, and writes position plus stats in one owner-scoped InnoDB multi-table UPDATE. A second owner-scoped SELECT must match the complete snapshot before `g_CharacterStateSaveConfirmed` becomes true. Failed enqueue, SQL error, timeout, missing owner/state row, or readback mismatch fails closed. Stale callbacks are guarded by session, character, operation token, and operation state. The entry point requires loaded state and approved spawn readiness and is not called while spawn remains disabled.
7. Still required: wire reviewed checkpoint cadence and immediate-save lifecycle events after gameplay/spawn policy approval; test crash recovery, disconnect, shutdown drain, and client round-trip.

## First-spawn area selection

Design decision: use the public park at **Pershing Square, Los Santos** as the first-spawn area candidate. It is a public park in central Los Santos, with City Hall on its southern side and the police headquarters on its eastern side; this gives new players a recognizable, neutral civic location without spawning inside an inaccessible building.

The published map bounds for Pershing Square are approximately X 1441–1584 and Y -1722–-1578. These are area bounds, **not spawn coordinates**. The San Andreas coordinate-map reference explicitly notes that a flat map does not provide ground height (Z); it must be sampled in-game or through a verified 3D map workflow. Therefore no coordinate tuple is promoted from a map pin or object placement into a player spawn. Do not use the center or any object coordinate as a player spawn. The exact pedestrian point, ground Z, facing angle, collision clearance, road/traffic separation, and safe movement space must be verified in the unmodified game world before it is written to the database or used by Pawn. The current repository contains no map/interior assets and no in-game collision test, so the spawn remains disabled. For the base map, the intended initial context is exterior Los Santos (interior 0, virtual world 0), subject to runtime verification.

## RPO-0 acknowledgement semantics

The accepted target is zero loss for a snapshot already acknowledged as saved. The runtime does not acknowledge success when the UPDATE is merely enqueued. The single InnoDB multi-table UPDATE is followed by an owner-scoped exact-value readback; only one matching row marks the snapshot confirmed. The write is one autocommit statement, so position and stats cannot be acknowledged as a partial pair. This contract assumes the database server's InnoDB durability settings preserve committed transactions across a database-host crash; those settings and backup/restore behavior require separate verification before production claims.

This does not guarantee zero loss for changes that have not reached a successful save acknowledgement. Since spawn and gameplay remain locked, no periodic timer or disconnect save is activated in this patch. The save entry point is deliberately dormant until spawn policy and checkpoint cadence are approved and runtime-tested.

## Decisions deliberately not encoded

- Exact first-spawn point, facing angle, and fallback policy (area selected; point not verified).
- Initial skin and initial health/armor values.
- Whether health/armor may exceed the normal game range due to server rules or effects.
- Save cadence and crash-recovery semantics.
- Character deletion/retention policy.

These decisions must be approved and tested before the runtime starts players in the world. Economy and inventory are separate phases and are not created by this migration.

## Validation

`tools/test-character-migration.sh` applies all migrations to disposable MariaDB 10.11 and verifies state backfill, automatic state-row creation, all-null initialization, complete-snapshot constraints, valid state updates, and foreign-key cascade cleanup. Passing this test does not prove Pawn runtime loading, player lifecycle saves, or in-game spawn correctness.
## Runtime API and value-integrity notes

- This branch is pinned to BlueG MySQL R41-4. Read floating-point columns with `cache_get_value_name_float(row, column, value)`, integer columns with `cache_get_value_name_int(row, column, value)`, and test nullable columns with `cache_is_value_name_null(row, column, is_null)`; these APIs write through reference parameters. The runtime wraps the NULL call in `IsCharacterStateColumnNull` to avoid treating it as a boolean return value. Do not copy return-value examples from other MySQL plugin forks into this runtime.
- Check every nullable position/stat column before reading it. A row existing is not sufficient: every field in the corresponding snapshot must be non-NULL before it can be considered loadable.
- open.mp documents that player health readback is rounded to integer values, and clients only report health up to 255. Any health/armor range policy must account for this behavior and be tested against the pinned server/client combination before state loading or saving is enabled.
- Position, angle, interior, virtual-world, skin, health, and armor values must be validated in the server before a complete snapshot is written. The current loader rejects health/armor values above 255 because open.mp documents client-side values above 255 as wrapping; health and armour readback are also rounded to integers. This is a client-compatibility guard, not a final economy/gameplay balance rule. The database CHECK constraints are a second integrity boundary, not a substitute for runtime validation.
