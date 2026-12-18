# Character foundation — implementation contract

Status: schema policy approved; schema migration and disposable-database validation are in progress. Pawn runtime flow is not implemented yet.
Migration: `database/migrations/002_characters.sql`
Prerequisite: apply the fresh-install account schema in `database/indonesiaroleplay.sql` first.

## Approved character policy

- Maximum **2 characters per account**.
- Character names are **globally unique** across all accounts.
- The global unique key uses `utf8mb4_unicode_ci`; comparisons are case-insensitive and accent-insensitive under this collation. The runtime must apply the same policy and surface duplicate-name errors safely.
- The two-character limit is enforced in the database by a BEFORE INSERT trigger that atomically increments `accounts.character_slots_used` only while below two. The AFTER DELETE trigger releases a slot. A BEFORE UPDATE trigger makes ownership immutable. This avoids a count-then-insert race and applies regardless of which application path issues the INSERT. The Pawn runtime must still show a friendly limit message when the database rejects a third character.

## Data ownership

- `accounts.id` is the login identity.
- `characters.account_id` is the owner relationship.
- Every character belongs to exactly one account.
- Gameplay state must be keyed by `characters.id`, never by a player slot or account name.
- The foreign key prevents orphan characters. Account deletion is restricted while characters exist.
- Character names have a database-enforced global unique constraint. The database collation defines case/accent comparison semantics; runtime validation must match it. `utf8mb4_unicode_ci` is case-insensitive and accent-insensitive.

## Scope of this migration

This migration adds only:
- An unsigned auto-increment character identifier.
- The owning account identifier.
- A bounded display/name field sized for the current SA-MP/open.mp player-name limit.
- Creation and last-played timestamps.
- An owner index and globally unique character-name index.
- An InnoDB foreign key to accounts.

It does not create money, inventory, jobs, factions, vehicles, properties, spawn coordinates, or admin state. It does not assign a default character, create a character on login, or change any active server.

## Required runtime flow

1. Authenticate the account.
2. Query only characters owned by the authenticated account ID.
3. Present a list and an explicit create option.
4. Validate the submitted name on the server, independently of client input, including global uniqueness semantics.
5. Enforce the two-character account limit on the server for every create request; make the check safe against concurrent requests.
6. Insert with the authenticated account ID; never accept an account ID from the client.
7. Handle duplicate-key errors as a normal name-taken response without leaking SQL details.
8. Re-query the inserted row and verify ownership before selecting it.
9. Store selected character ID and a new session/operation token in the player session.
10. Gate spawn, commands, chat, and gameplay on both authenticated account and selected character.
11. On disconnect or slot reuse, invalidate pending callbacks and clear selected character state.

All SQL calls must be asynchronous. Every callback must verify player connection, session token, operation ID, and ownership before mutating state. Duplicate dialog submissions must be rejected while an operation is pending.

## Acceptance tests before merging runtime code

- Account A cannot list, select, load, update, or delete Account B's characters.
- One account can create two characters; a third create is rejected without inserting a row.
- Two accounts cannot create the same name, including case-only variants.
- Two accounts can create different characters concurrently without cross-assignment.
- Concurrent create attempts for one account cannot exceed two characters (database trigger is the final enforcement boundary).
- Deleting a character releases exactly one slot; ownership reassignment is rejected.
- Empty account shows a create flow and cannot enter gameplay without a selected character.
- Repeated create/select submissions do not duplicate rows or apply callbacks twice.
- Disconnect and player-slot reuse cannot apply stale query results to a new session.
- Database outage, failed insert, duplicate-name insert, and failed readback fail safely.
- Character listing order is deterministic.
- No gameplay state is loaded from account name, player ID, or client-supplied character ID without ownership verification.

## Decisions still open

- Whether a character can be deleted, and if so, soft-delete/retention rules.
- Initial character skin and spawn location.
- Character appearance/stat fields that must persist.

No economy values or gameplay defaults are introduced by this schema.

## Database safety

This is a versioned migration draft, not a production instruction. Apply first to a disposable MariaDB/MySQL instance matching the target version. Capture and restore a verified backup before any production migration. Do not execute against BR9LO or Lemehost as part of CI or ordinary development.
