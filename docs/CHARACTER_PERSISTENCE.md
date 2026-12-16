# Character persistence contract

Status: database storage foundation implemented on the draft runtime branch. Runtime load/save and spawn activation are not implemented by this migration.

Migration: `database/migrations/003_character_persistence.sql`
Prerequisites: fresh account schema, then migrations 001 and 002.

## Data model

- `character_positions`: one row per character, keyed by `character_id`; stores X/Y/Z, facing angle, interior ID, virtual world, and last update timestamp.
- `character_stats`: one row per character, keyed by `character_id`; stores skin ID, health, armor, and last update timestamp.
- Both tables use InnoDB foreign keys to `characters(id)`, reject orphan state, and cascade state cleanup when a character is deleted.
- Migration backfills empty state rows for existing characters. An AFTER INSERT trigger creates both empty rows for newly created characters.
- All-null or all-populated CHECK constraints prevent partially written position/stat snapshots. Facing angle must be in [0, 360); health and armor must be non-negative.
- Values remain nullable until a separately approved initialization or save operation writes a complete snapshot. No spawn coordinates, interior/world, skin, health, armor, cash, bank balance, or inventory item is invented here.

## Runtime contract still required

1. Load state asynchronously only after the character has been verified against both `character_id` and the authenticated `account_id`.
2. Validate the current player session, selected character, operation token, and expected operation in every callback.
3. Treat missing or incomplete position/stat rows as NOT READY. Do not call `SpawnPlayer`, clear spectating, enable chat, or enable commands because a row exists.
4. Save only server-observed values; never accept client-supplied coordinates, skin, health, or armor as authoritative.
5. Write a complete snapshot atomically and update timestamps only after the write succeeds.
6. On database failure, stale callback, or partial state, remain fail-closed and do not set `g_CharacterSpawnReady`.

## Decisions deliberately not encoded

- First-spawn location and fallback policy.
- Initial skin and initial health/armor values.
- Whether health/armor may exceed the normal game range due to server rules or effects.
- Save cadence and crash-recovery semantics.
- Character deletion/retention policy.

These decisions must be approved and tested before the runtime starts players in the world. Economy and inventory are separate phases and are not created by this migration.

## Validation

`tools/test-character-migration.sh` applies all migrations to disposable MariaDB 10.11 and verifies state backfill, automatic state-row creation, all-null initialization, complete-snapshot constraints, valid state updates, and foreign-key cascade cleanup. Passing this test does not prove Pawn runtime loading, player lifecycle saves, or in-game spawn correctness.
