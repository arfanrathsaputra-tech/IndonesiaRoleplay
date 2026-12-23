# Character in-game acceptance checklist

Status: planned; no live-client scenario in this document is marked as passed.
Base implementation: `feature/character-creation-runtime` at `7d2366fea05d50698ed4ab5ab4e755d27cda35fd`.
Latest isolated CI evidence for that head: [run #50988562579](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/50988562579).

## Purpose and evidence boundary

This checklist defines the first controlled game-client acceptance pass for account and character flows. It complements, rather than replaces, `AUTHENTICATION_RUNTIME_TEST_PLAN.md`, `CHARACTER_PERSISTENCE.md`, and `LINUX_X86_RUNTIME_SMOKE_TEST.md`.

A compile, static validator, disposable MariaDB test, plugin-load smoke test, or headless protocol codec test is not an in-game pass. Record each gate independently:

- Compile: Pawn source and probe AMX artifacts compile and verify.
- Static validation: repository invariants and regression assertions pass.
- Database integration: migrations and queries pass against disposable MariaDB.
- Plugin compatibility: the pinned open.mp and native plugin binaries load in the target-like Linux x86 test image and execute the documented smoke query.
- In-game: a real controlled GTA:SA client completes the dialog and gameplay round trips against an isolated server.

Do not combine these categories into a single "tested" status.

## Preconditions

- Use a disposable open.mp server and a dedicated disposable database. Never point this test at BR9LO production or Lemehost.
- Record the exact open.mp release, server architecture, OS image, compiler/include versions, MySQL R41-4 binary variant, samp-bcrypt version, and runtime library versions.
- Verify that `config.json` selects the intended gamemode through `pawn.main_scripts` and lists legacy plugins through `pawn.legacy_plugins`. Confirm the exact configuration schema for the pinned server release.
- Confirm the server startup log has no missing library, plugin-load, unresolved-native, or AMX errors.
- Use synthetic test accounts and non-production data. Keep credentials, password values, password hashes, connection strings, and unredacted SQL out of logs and evidence.
- Take and verify a disposable-database backup before destructive test cases.

## Acceptance scenarios

| ID | Scenario | Expected result | Evidence |
|---|---|---|---|
| GAME-01 | Client joins the isolated server | Server accepts the client; connect/disconnect lifecycle is logged without secrets | Client result and redacted server log |
| GAME-02 | New account registration | BCrypt operation completes; account readback succeeds before success is shown | Client result and redacted account metadata |
| GAME-03 | Existing account, correct password | Exactly one authenticated session is established | Client result and session transition log |
| GAME-04 | Existing account, incorrect password | Login is rejected; no character or gameplay access is granted | Client result |
| GAME-05 | Duplicate registration response | Only one registration dispatch/insert occurs; pending state blocks duplicate submission | Client result and disposable DB row count |
| GAME-06 | Character list for an account | Only characters owned by the authenticated account are displayed | Client result and owner-scoped DB metadata |
| GAME-07 | Create a character with valid input | Character is created once and appears in owner-scoped readback | Client result and disposable DB metadata |
| GAME-08 | Invalid or duplicate character name | Server rejects the input without partial character creation | Client result and DB row count |
| GAME-09 | Account character limit | Third character creation is rejected atomically; existing characters remain unchanged | Client result and slot-count query |
| GAME-10 | Select a character owned by another account | Selection is rejected; no state is loaded | Client result and redacted query outcome |
| GAME-11 | Disconnect while an async query is pending, then reuse player slot | Stale callback cannot mutate or authenticate the new session | Two-client result and operation correlation |
| GAME-12 | Database becomes unavailable during registration/selection | Operation fails closed; no false success or partially authenticated state | Redacted error code and client result |
| GAME-13 | Load complete character state | All required state columns are present and validated; server retains state without spawning yet | Client result and disposable DB metadata |
| GAME-14 | Missing or NULL character-state field | Character remains not-ready; no guessed default is applied | Controlled DB fixture and client result |
| GAME-15 | Save snapshot and read it back | Only server-observed state is written; exact owner-scoped readback is required before acknowledgement | Before/after state comparison in disposable DB |
| GAME-16 | Spawn activation | Remains blocked until a pedestrian point, ground Z, facing, collision clearance, interior/world, skin, and initial health/armour policy are verified in-game and approved | Recorded in-game coordinates and explicit review |

## First-spawn policy

The current design identifies Pershing Square, Los Santos, as an area candidate only. Its published map bounds are not player spawn coordinates. No player spawn tuple is approved by this checklist.

Before enabling spawn, record and review the exact pedestrian position, ground height, facing, collision clearance, road/traffic separation, interior, virtual world, skin, health, and armour. Test the location in the unmodified base game world. Do not infer Z from a flat map, use an object coordinate, or choose the centre of an area as a spawn point.

Until GAME-16 passes, keep spawn readiness disabled and do not activate periodic or disconnect saves that depend on a spawned character.

## Result recording

For each scenario record:

- commit SHA and PR;
- server release, OS image, architecture, and plugin versions;
- disposable database migration version;
- scenario ID, timestamp, tester, and pass/fail/block status;
- redacted client/server evidence;
- linked CI run, where applicable;
- any defect issue and retest commit.

Never attach production credentials, password hashes, private configuration, or raw database dumps.

## Exit criteria

The character flow is accepted for an isolated staging trial only when GAME-01 through GAME-15 pass on the same pinned server/plugin/database environment, and GAME-16 is explicitly approved before spawn is enabled. Any mismatch, timeout, stale callback, database error, or missing state must fail closed and be recorded.

Passing this checklist does not authorize BR9LO upload, production configuration changes, database migration, restart, or cutover. Those actions require a separate reviewed plan and explicit user approval. The existing Lemehost server must remain untouched.
