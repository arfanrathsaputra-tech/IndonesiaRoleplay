# Character foundation — implementation contract

Status: schema foundation drafted; Pawn runtime flow and disposable database verification are not yet implemented.
Migration: `database/migrations/002_characters.sql`
Prerequisite: apply the fresh-install account schema in `database/indonesiaroleplay.sql` first.

## Data ownership

- `accounts.id` is the login identity.
- `characters.account_id` is the owner relationship.
- Every character belongs to exactly one account.
- Gameplay state must be keyed by `characters.id`, never by a player slot or account name.
- The foreign key prevents orphan characters. Account deletion is restricted while characters exist.
- Character names are indexed within an account for listing and lookup. The migration intentionally does not enforce a global or per-account uniqueness policy until that rule is approved.

## Scope of this migration

This migration adds only:
- An unsigned auto-increment character identifier.
- The owning account identifier.
- A bounded display/name field sized for the current SA-MP/open.mp player-name limit.
- Creation and last-played timestamps.
- Owner and owner/name indexes.
- An InnoDB foreign key to accounts.

It does not create money, inventory, jobs, factions, vehicles, properties, spawn coordinates, or admin state. It does not assign a default character, create a character on login, or change any active server.

## Required runtime flow

1. Authenticate the account.
2. Query only characters owned by the authenticated account ID.
3. Present a list and an explicit create option.
4. Validate the submitted name on the server, independently of client input.
5. Insert with the authenticated account ID; never accept an account ID from the client.
6. Re-query the inserted row and verify ownership before selecting it.
7. Store selected character ID and a new session/operation token in the player session.
8. Gate spawn, commands, chat, and gameplay on both authenticated account and selected character.
9. On disconnect or slot reuse, invalidate pending callbacks and clear selected character state.

All SQL calls must be asynchronous. Every callback must verify player connection, session token, operation ID, and ownership before mutating state. Duplicate dialog submissions must be rejected while an operation is pending.

## Acceptance tests before merging runtime code

- Account A cannot list, select, load, update, or delete Account B's characters.
- Empty account shows a create flow and cannot enter gameplay without a selected character.
- Two accounts can create characters concurrently without cross-assignment.
- Repeated create/select submissions do not duplicate rows or apply callbacks twice.
- Disconnect and player-slot reuse cannot apply stale query results to a new session.
- Database outage, failed insert, and failed readback all fail closed.
- Character listing order is deterministic.
- No gameplay state is loaded from account name, player ID, or client-supplied character ID without ownership verification.

## Decisions still needed

The following must be approved before enforcing them in Pawn:
- Character slots per account.
- Character name syntax and whether names are globally unique or unique only per account.
- Whether a character can be deleted, and if so, soft-delete/retention rules.
- Initial character skin and spawn location.
- Character appearance/stat fields that must persist.

No economy values or gameplay defaults are introduced by this schema.

## Database safety

This is a versioned migration draft, not a production instruction. Apply first to a disposable MariaDB/MySQL instance matching the target version. Capture and restore a verified backup before any production migration. Do not execute against BR9LO or Lemehost as part of CI or ordinary development.
