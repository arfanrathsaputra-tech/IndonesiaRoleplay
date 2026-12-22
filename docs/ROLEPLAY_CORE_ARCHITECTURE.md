# IndonesiaRoleplay core architecture and implementation roadmap

Status: roadmap and acceptance contract. Character schema, account-owned list/create/verify flow, empty persistent-state tables, and fail-closed asynchronous state loading are implemented on draft PR #51; runtime saving and gameplay activation are not implemented.
Baseline: PR #51 working branch `feature/character-creation-runtime`, based on `feature/character-foundation-schema`.
Scope: record verified implementation, safe module boundaries, and acceptance gates before expanding the current development gamemode.

## 1. Current verified baseline

The current Pawn gamemode supports account lookup, BCrypt registration/login, a login-attempt limit, spectating before authentication, and an account-owned character list/create/select-verification flow. Character creation is limited to two per account with database-enforced global name uniqueness. Migration 003 adds per-character position/stat rows and constraints. The Pawn runtime asynchronously loads all nine state fields using both character and account ownership predicates, checks NULLs and value bounds, and keeps the snapshot server-side. A server-observed snapshot-save path and exact owner-scoped readback are also implemented, but remain dormant until spawn readiness is approved. Spawn, chat, commands, and gameplay remain gated; `/stats` is a placeholder. Jobs, economy, vehicles, properties, factions, administration, and roleplay chat are not implemented.

CI run #306 on PR #51 head `57eee9fad196933a6786bcf625eda404926d2bcf` completed successfully on 2026-12-21. Both jobs passed: pinned Pawn compilation/AMX verification, repository/static checks, Python and Lua headless protocol tests, disposable MariaDB migration/constraint tests, isolated Linux x86 open.mp/plugin startup, and a BlueG MySQL R41-4 asynchronous query against disposable MariaDB. This does not establish live client dialog round-trip, gameplay behavior, periodic save/recovery semantics, or production-host compatibility. Authentication runtime cases AUTH-01 through AUTH-19 remain unexecuted.

## 2. Architecture principles

1. Keep account identity separate from in-game character identity. One account may own multiple characters; gameplay state belongs to a character, not to the account.
2. Treat the database as authoritative for persistent money, ownership, permissions, and progression. Client-supplied values are never authoritative.
3. All database work is asynchronous. Every callback must validate player connection, session token, expected operation, and relevant entity ownership before changing memory or sending a success response.
4. Use parameter escaping through the selected MySQL API for values. Never interpolate untrusted text into SQL identifiers or raw SQL fragments.
5. Use transactions for multi-row operations that must succeed or fail together (purchase, transfer, vehicle ownership, property ownership, job payout).
6. Define server-side validation and audit logs for privileged actions and economic mutations.
7. Separate compile/static checks from plugin ABI, database integration, runtime, and in-game acceptance.
8. Do not add a plugin or framework until a concrete requirement and compatibility test justify it.

## 3. Proposed module boundaries

The first implementation can remain in Pawn while being separated into includes with narrow public interfaces. Proposed files:

- `includes/core/session.inc`: player connection/session generation, authentication and selected-character state.
- `includes/core/database.inc`: connection health, query helpers, operation identifiers, redacted error reporting.
- `includes/accounts/accounts.inc`: account lookup, registration, login and password lifecycle.
- `includes/characters/characters.inc`: character list, creation, selection, load/save and character limits.
- `includes/spawn/spawn.inc`: first spawn, last position, interior/world restoration and safe fallback.
- `includes/chat/chat.inc`: local IC chat, OOC chat and server messages with range/permission checks.
- `includes/economy/economy.inc`: cash/bank ledger, deposits, withdrawals, transfers and idempotent transaction handling.
- `includes/jobs/jobs.inc`: job definitions, eligibility, duty state, task validation and payout requests.
- `includes/vehicles/vehicles.inc`: owned vehicle records, spawn state, fuel/health persistence and ownership checks.
- `includes/properties/properties.inc`: property ownership, access, rent and storage rules.
- `includes/factions/factions.inc`: membership, rank, permissions and faction assets.
- `includes/admin/admin.inc`: staff permissions, moderation actions and immutable audit trail.

These are proposed boundaries, not existing files. Keep the current gamemode entry point thin: initialize dependencies/modules, route callbacks, and shut down modules in a defined order.

## 4. Proposed persistence model

The following is a logical model only. Exact SQL types, indexes, constraints, character limits, starting balances, and gameplay rules must be decided and reviewed before a migration is authored.

| Table | Purpose | Key relationships / invariants |
|---|---|---|
| accounts | Login identity and password hash | Unique normalized username; password hash only; never store plaintext |
| characters | Player-created roleplay identities | FK to accounts; account owns multiple characters; character name uniqueness policy TBD |
| character_positions | Last known world/interior position | FK to character; coordinates validated and saved safely |
| character_stats | Health, armor, skin and other persistent attributes | FK to character; define authoritative fields and valid ranges |
| character_money | Cash and bank balances | FK to character; mutations recorded in ledger |
| money_transactions | Economic audit ledger | Immutable transaction record; unique idempotency key |
| jobs | Job definitions and configuration | Static/config-driven definitions; no player balance stored here |
| character_jobs | Character job assignment/progress | FK to character and job; eligibility constraints |
| vehicles | Owned vehicle state | FK to owner character; unique server vehicle identifier |
| properties | Property definitions and ownership | Ownership FK; access rules separate from ownership |
| property_access | Explicit co-owner/key access | FK to property and character; unique pair |
| factions | Faction definitions | Stable faction identifier |
| faction_members | Character membership/rank | FK to faction and character; permission checks server-side |
| admin_audit | Privileged action history | Actor, target, action, reason, timestamp; append-only policy |

Avoid storing cash/bank changes only as an overwritten balance. The ledger should record actor, character, amount, currency/account, reason, related entity, timestamp, and a unique idempotency key. Whether balances are derived or maintained as cached columns must be decided with transaction and reconciliation tests.

## 5. Callback and state model

For every asynchronous operation:

1. Allocate a session token and operation identifier before dispatch.
2. Mark the relevant state pending and reject duplicate submissions.
3. Check the native dispatch return value.
4. In the callback, validate current session, operation, entity ID, and expected state before reading result data.
5. Apply the state transition once; make repeated callbacks harmless.
6. On enqueue or query failure, clear pending state and fail closed.
7. On timeout, invalidate the operation before disconnecting or returning a recoverable error.
8. Never log passwords, password hashes, credentials, full connection strings, or unrestricted SQL/error text.

For financial operations, use a transaction and idempotency key so retries cannot pay twice or debit twice. A client disconnect must not cancel a committed transaction or cause it to be applied again.

## 6. Phased implementation order

### Phase A — Authentication and session acceptance
- Resolve AUTH-01..AUTH-17 in an isolated disposable server and test database.
- Verify exact Linux plugin binaries, ELF architecture, dependencies, native registration and startup logs.
- Verify database TLS and negative certificate cases.
- Review duplicate registration races and account recovery/legacy SHA-256 reset policy.
- Acceptance: all runtime auth tests recorded with evidence; no credentials in logs.

### Phase B — Character foundation
- Add character schema and account-to-character ownership constraints.
- Implement list/create/select with server-side validation and unique-name policy.
- Load selected character into a bounded in-memory session structure. The asynchronous owner-scoped loader and validation are implemented; empty/uninitialized snapshots remain NOT READY.
- A server-observed, owner-scoped multi-table snapshot-save path with exact readback is implemented but deliberately dormant until spawn readiness is approved. Checkpoint cadence, disconnect/shutdown behavior, and crash-recovery semantics remain open.
- Acceptance: multi-character isolation, concurrent create, reconnect, slot reuse, stale callback and DB failure tests.

### Phase C — Spawn and basic roleplay interaction
- Implement first spawn and last-position restoration with safe fallback.
- Implement local IC chat with distance/world/interior checks and separate OOC channel.
- Gate all gameplay callbacks on authenticated account and selected character.
- Acceptance: no pre-auth or pre-character gameplay, correct chat visibility, position persistence and invalid-coordinate rejection.

### Phase D — Economy foundation
- Implement cash/bank ledger and atomic deposit, withdrawal and transfer operations.
- Add idempotency, bounds, insufficient-funds handling, audit trail and reconciliation.
- Do not add jobs or property purchases until ledger acceptance passes.
- Acceptance: concurrent transfer tests, replay/retry tests, rollback tests and balance/ledger reconciliation.

### Phase E — Jobs, vehicles and properties
- Add one minimal job first, using server-authoritative task completion and ledger payouts.
- Add owned vehicles with ownership validation and persistence.
- Add properties and explicit access control after transaction helpers are proven.
- Acceptance: reward exploit tests, duplicate callback tests, ownership spoofing, persistence and rollback.

### Phase F — Factions, administration and release hardening
- Add faction membership/rank permissions and auditable staff actions.
- Add rate limits, abuse controls, backup/restore rehearsal, observability and incident runbooks.
- Acceptance: permission matrix, privilege escalation tests, recovery drill, plugin/DB/gameplay regression suite.

## 7. Decisions required before gameplay implementation

Do not silently invent these rules. Record user-approved decisions before coding the corresponding gameplay:
- Maximum characters per account and character-name format/uniqueness scope.
- Starting cash/bank, salary cadence, currency display and transfer limits.
- Spawn locations and first-spawn rules.
- IC chat radius, OOC behavior and language policy.
- Job list, eligibility, task design, payout formula and cooldowns.
- Vehicle ownership limits, fuel/repair/impound rules.
- Property categories, prices, rent and co-owner permissions.
- Faction list, ranks and permission matrix.
- Admin roles, moderation powers, logging and appeal policy.

Until decisions are made, implement infrastructure and tests only; do not invent economy values or irreversible gameplay rules.

## 8. Security, migration and operational gates

- Every schema change requires a versioned migration, pre-migration verified backup, tested restore, forward validation and a documented rollback or compensating procedure.
- Never run a migration against BR9LO production as part of ordinary development.
- Keep `mysql.ini`, API keys, RCON secrets and SFTP credentials out of Git.
- Require least-privilege DB grants and verified TLS for remote DB connections.
- Do not trust client-supplied money, ownership, faction rank, job completion, position, or item values.
- Keep production SFTP deployment locked. No BR9LO upload/config change/restart/cutover without a separate reviewed plan and explicit approval.
- Do not modify, stop, move or delete the legacy Lemehost GunGame server.

## 9. Current evidence and blockers

| Gate | Current status |
|---|---|
| Pawn compile and AMX artifact | Verified by CI run #217 |
| Headless protocol and repository checks | Verified by CI run #217 |
| Disposable MariaDB migrations/constraints | Verified by CI run #217 |
| Isolated Linux x86 open.mp/plugin startup | Verified by CI run #217 |
| MySQL R41-4 async query against disposable MariaDB | Verified by CI run #217 |
| Character state load | Implemented asynchronously with owner/session/operation guards; all fields must be initialized and valid |
| Character state save | Gated server-observed snapshot path and exact owner-scoped readback implemented; lifecycle activation and recovery tests remain pending |
| In-game spawn and gameplay-client behavior | Not tested; deliberately gated; repository contains no map/interior assets or approved spawn reference |
| AUTH-01..AUTH-19 end-to-end | Planned; not executed |
| Jobs, economy, vehicles, properties, factions, administration | Not implemented |
| BR9LO production readiness | Not established; production operations not authorized |

## 10. Official technical references

- open.mp scripting and server documentation: https://open.mp/docs
- open.mp server installation: https://open.mp/docs/server/Installation
- open.mp timer API: https://open.mp/docs/scripting/functions/SetTimer
- BlueG MySQL R41-4 source and release: https://github.com/pBlueG/SA-MP-MySQL/tree/R41-4
- samp-bcrypt source and release: https://github.com/Sreyas-Sreelal/samp-bcrypt/tree/0.4.2
