# Character foundation — implementation contract

Status: schema policy and disposable MariaDB constraints are implemented; account-owned character list/create/verify flow is implemented on the draft runtime branch. Spawn and gameplay activation remain deliberately blocked.
Migration: `database/migrations/002_characters.sql`
Persistent state extension: `database/migrations/003_character_persistence.sql` (see `docs/CHARACTER_PERSISTENCE.md`). This adds empty position/stat snapshots only; runtime loading and spawn policy remain pending.
Prerequisite: apply the fresh-install account schema in `database/indonesiaroleplay.sql` first.

## Approved character policy

- Maximum **2 characters per account**.
- Character names are **globally unique** across all accounts.
- The global unique key uses `utf8mb4_unicode_ci`; comparisons are case-insensitive and accent-insensitive under this collation. The current runtime accepts 3-24 ASCII letters, digits, and single underscores (no leading/trailing or repeated underscores); database collation remains the final uniqueness authority.
- The two-character limit is enforced in the database by a BEFORE INSERT trigger that atomically increments `accounts.character_slots_used` only while below two. The trigger raises SQL error `1644` explicitly for the limit/account-unavailable condition. The AFTER DELETE trigger releases a slot. A BEFORE UPDATE trigger makes ownership immutable. This avoids a count-then-insert race and applies regardless of which application path issues the INSERT. The Pawn runtime maps error `1644` to a friendly slot-limit message.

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
3. Present a list and an explicit create option. Empty accounts must see the same create option.
4. Validate the submitted name on the server, independently of client input, including global uniqueness semantics.
5. Enforce the two-character account limit on the server for every create request; the InnoDB trigger is the final atomic enforcement boundary. Treat MySQL duplicate-key (1062) and trigger SIGNAL (1644) errors as friendly name-taken/slot-limit outcomes.
6. Insert with the authenticated account ID; never accept an account ID from the client.
7. Handle duplicate-key errors as a normal name-taken response without leaking SQL details.
8. Obtain the inserted ID from the successful insert result, then re-query by both character ID and authenticated account ID before selecting it.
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
- Empty account shows a create flow; successful creation is read back with owner scoping and cannot enter gameplay before spawn readiness.
- Repeated create/select submissions do not duplicate rows or apply callbacks twice.
- Disconnect and player-slot reuse cannot apply stale query results to a new session.
- Database outage, failed insert, duplicate-name insert, and failed readback fail safely.
- Character listing order is deterministic.
- No gameplay state is loaded from account name, player ID, or client-supplied character ID without ownership verification.

## Current runtime name rule

- 3-24 ASCII characters.
- Allowed characters: `A-Z`, `a-z`, `0-9`, and `_`.
- Underscores cannot be first, last, or consecutive.
- SQL uses the plugin's `%e` escaping; the database unique key is still authoritative for case-insensitive name collisions.
- This rule is intentionally narrower than the table's `utf8mb4` storage capability; Unicode character-name support requires a separate byte-length, client-font, and collation test decision.

## Decisions still open

- Whether a character can be deleted, and if so, soft-delete/retention rules.
- Initial character skin and spawn location.
- Character appearance/stat fields that must persist.

No economy values or gameplay defaults are introduced by this schema.

## Database safety

This is a versioned migration draft, not a production instruction. Apply first to a disposable MariaDB/MySQL instance matching the target version. Capture and restore a verified backup before any production migration. Do not execute against BR9LO or Lemehost as part of CI or ordinary development.
