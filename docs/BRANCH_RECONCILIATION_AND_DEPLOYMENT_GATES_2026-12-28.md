# Branch reconciliation and deployment gates — 2026-12-28

Status: review plan only. No branch merge, rebase, force-push, production inspection, upload, migration, restart, or cutover was performed.

Repository: `arfanrathsaputra-tech/IndonesiaRoleplay`
Snapshot date: 2026-12-28 (UTC)
Default integration target under review: `staging`

## 1. Verified repository snapshot

The GitHub compare endpoint reports:

- `main`: `dbb7d5ae9504faf1cee3a7bf5d240cef228f1e1a`
- `staging`: `d2cff15997352bdf644c3002263270bac6d4a752`
- merge base: `6a99a99123f27fd57ce44d41da62d6cee00253a6`
- `staging` is ahead by 206 commits; `main` is ahead by 5 commits.
- compare status: `diverged`.

This is not a safe fast-forward. Do not merge the complete staging history into main until the five main-only commits and the staging-only deployment/runtime changes have been reviewed individually. Do not force-push either branch.

The open PR #41 proposes staging into main and remains non-mergeable (`dirty`). Its 206-commit aggregate diff is too broad to treat as a routine release PR.

## 2. Current PR dependency and mergeability snapshot

| PR | Purpose | Base | Head | GitHub mergeability | Current disposition |
|---|---|---|---|---|---|
| #45 | BR9LO host compatibility research | staging | research/br9lo-host-compatibility | clean | Review evidence; do not infer live host state |
| #46 | Account-owned character foundation schema | staging | feature/character-foundation-schema | clean | Foundation candidate; review migration/backup/rollback first |
| #48 | Authenticated-session character activation gate | feature/character-foundation-schema | feature/character-runtime-auth-gate | unstable | Stacked on #46; validate together |
| #51 | Character creation/runtime | feature/character-foundation-schema | feature/character-creation-runtime | dirty | Resolve stack conflict without dropping foundation commits |
| #52 | Character persistence save contract | feature/character-creation-runtime | work/character-persistence-save-contract | dirty | Depends on #51; revalidate after stack reconciliation |
| #55 | Character in-game acceptance checklist | feature/character-creation-runtime | docs/character-in-game-acceptance | clean | Documentation stack; keep draft until runtime evidence exists |
| #56 | open.mp MySQL component compatibility gate | staging | docs/openmp-component-gate-review-2026-12-27 | clean | Documentation-only candidate; CI passed |
| #50 | BR9LO Termux configuration parser | staging | security/br9lo-config-parser | open | Keep separate from deployment authorization |

Mergeability is a snapshot from the GitHub API, not an approval or merge recommendation. Re-fetch PR heads and checks immediately before any later review or merge.

### Suggested review order (not automatic merge instructions)

1. Review #45 host evidence and its age. A research document is not current provider inspection.
2. Review #46 schema, constraints, migration ordering, backup and restore rehearsal. Keep it separate from runtime code.
3. Reconcile #48 and #51 against the exact #46 head. Preserve the stack's commit ancestry; do not retarget blindly or squash away migration context.
4. Reconcile #52 only after #51's persistence interface and migration contract are stable.
5. Keep #55 as acceptance documentation; its checklist must be executed, not merely compiled.
6. Review #50 and #56 independently. Neither authorizes a BR9LO operation.
7. Rebuild a narrow release PR for main from reviewed, tested commits. Do not use PR #41's aggregate diff as the release boundary.

## 3. Latest CI evidence

The newest repository workflow run in this snapshot is:

- [Run #52043338781](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/52043338781)
- branch: `docs/openmp-component-gate-review-2026-12-27`
- head: `d11cdd42db7b9de0e1de31bbb47702440004fb2a`
- result: success.

Both jobs completed successfully:

- Pawn compile/static job: compiler and pinned includes fetched; repository validation, Python/Lua protocol tests, gamemode and disposable probes compiled, AMX verified, review artifact uploaded.
- Isolated Linux x86 smoke job: disposable open.mp server started with pinned legacy plugins and a disposable MariaDB asynchronous query succeeded.

This is evidence for the PR #56 documentation branch's CI workflow. It does not mean the live BR9LO host was inspected, nor does it prove GTA client gameplay, BCrypt dialogs, production database TLS, or production plugin compatibility.

The last recorded character-runtime run remains [#51525217939](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/51525217939), successful on head `00d9bd9cf2ad0ef29ba5968ebf840190385c1de6`. Do not reuse that result as CI evidence for a different head.

## 4. Deployment workflow review: high-impact boundary

The staging branch contains `.github/workflows/br9lo-upload-amx.yml`. Its current design is manually dispatched, requires a boolean confirmation, validates that the selected artifact came from a successful staging build, uses the repository secret `BR9LO_CLIENT_API_KEY`, targets server identifier `48d56631`, and is restricted to `/gamemodes/IndonesiaRoleplay.amx`.

It also:
- checks that the destination file is absent and refuses to overwrite it;
- verifies the remote file's reported byte size after upload;
- does not change config, SQL, plugin/component files, or power state.

Important limitation: this workflow performs a real production upload when dispatched with confirmation and valid credentials. A GitHub checkbox is not a substitute for a separately reviewed deployment plan and explicit user approval in the project workflow. Do not dispatch it during ordinary CI/review. No upload was performed in this audit.

The current `build-staging.yml` path filters include its own workflow file but do not include `.github/workflows/br9lo-upload-amx.yml`. Consequently, edits to the upload workflow alone do not trigger that build workflow. Before relying on this deployment path, add a separate non-deploying workflow-policy validation (for example, actionlint plus assertions for target identifier, fixed path, secret-only authentication, no overwrite, artifact provenance, and no power/config/SQL actions). The validator must never dispatch the upload workflow.

The upload workflow's use of an artifact from a staging run is not, by itself, proof that the AMX corresponds to the reviewed commit expected by a human operator. The preflight/review record should bind the approved commit SHA, artifact digest, run ID, and intended target before any deployment authorization.

## 5. Official open.mp compatibility notes

The official installation guide and FAQ distinguish:
- legacy plugins loaded from `plugins/` and listed under `pawn.legacy_plugins`;
- certain open.mp-compatible components loaded from `components/`;
- the open.mp NPC component replacing legacy FCNPC;
- the exact package/release and plugin-specific compatibility instructions as the source of placement/version decisions.

References:
- https://open.mp/id/docs/server/Installation
- https://open.mp/bs/docs/faq
- https://open.mp/docs/server/config.json

Do not infer BR9LO architecture from the CI Linux x86 runner. Do not copy a generic plugin list into production configuration. Keep BlueG MySQL R41-4 and samp-bcrypt 0.4.2 as the current development baseline until an isolated, pinned PoC demonstrates an alternative across startup, async queries, TLS negative cases, BCrypt compatibility, and callback/session lifecycle.

## 6. Evidence still missing

The following gates remain unproven by the CI runs above:

- Real GTA:SA client registration/login and BCrypt callback round-trip.
- Disconnect/reconnect and player-slot reuse while async operations are pending.
- Character create/select/load/save round-trip through a controlled client.
- Runtime plugin compatibility on the actual BR9LO OS, architecture, libc and OpenSSL environment.
- Production database TLS certificate and hostname validation.
- Current BR9LO configuration/runtime inventory from a read-only provider inspection.
- Verified production backup and restore rehearsal, and reviewed migration/rollback plan.

The current core architecture document describes jobs, economy, vehicles, properties, factions, admin, and roleplay chat as future modules, not implemented systems. Do not report these systems as complete.

## 7. Production and legacy-host safety

Until a separate plan is reviewed and explicitly approved:

- Do not dispatch the BR9LO upload workflow.
- Do not upload any file to BR9LO.
- Do not change production configuration.
- Do not run production database migrations or queries that mutate data.
- Do not restart, stop, or cut over BR9LO.
- Do not access, modify, move, delete, or stop the legacy Lemehost server.

Read-only provider inspection is allowed, but no fresh provider evidence was obtained as part of this repository-only review.

## 8. Next safe work

1. Add a non-deploying static policy test for the BR9LO upload workflow and make workflow-file changes trigger validation.
2. Resolve the #46 → #48/#51 → #52 stack with explicit head/base SHA checks and focused CI.
3. Re-run the complete controlled-client acceptance matrix; record pass/fail evidence separately from compile and plugin smoke tests.
4. Obtain a fresh read-only BR9LO runtime inventory and compare it to the pinned package manifest.
5. Prepare a human-reviewed deployment plan with commit SHA, artifact SHA-256, exact destination, backup/restore evidence, rollback steps and expected downtime. Do not execute it without explicit approval.

This document is a review aid only. It does not authorize a merge, upload, migration, restart, or cutover.


## 9. Follow-up verification — 2026-12-29

A fresh GitHub Actions listing confirms that PR #57's head
`81b857da588d9bacdd402c1db3b45f21606d6143` completed successfully in
[run #52209253819](https://github.com/arfanrathsaputra-tech/IndonesiaRoleplay/actions/runs/52209253819)
on 2026-12-28. The latest listed run at this check is that same run; the
previous PR #56 run #52043338781 also remains successful. No newer character
runtime run was found in the returned recent workflow list, so run #51525217939
remains historical evidence only for its exact head.

The PR #57 metadata remains open and draft. The main/staging comparison was
repeated and still reports `diverged`, with 206 commits ahead on staging and
5 commits ahead on main; merge base remains
`6a99a99123f27fd57ce44d41da62d6cee00253a6`. This does not justify a bulk merge.

### Read-only inventory workflow availability

The staging tree contains
`.github/workflows/br9lo-readonly-check.yml`, manually dispatched and
configured for read-only Pterodactyl Client API inventory of server
`48d56631`. It recursively lists file metadata and prints only an allowlist
of non-secret `server.cfg` directives; it does not write files or invoke
power actions. The workflow has not been dispatched in this review, so there
is no fresh provider/runtime evidence to report. Its presence is not evidence
that the server was inspected.

The inventory output must be treated as potentially sensitive operational
metadata. Do not expose credentials, database settings, arbitrary file
contents, or raw logs. In particular, the workflow's safe-config parser
normalizes the `rcon` directive to enabled/disabled rather than printing its
value. Keep all secrets in GitHub Actions secrets.

### Upload workflow: approval binding remains an unresolved release gate

The inspected upload workflow verifies that the selected run is a successful
`build-staging.yml` run whose branch is literally `staging`, then downloads
the artifact named `IndonesiaRoleplay-staging-build`. It checks that
`IndonesiaRoleplay.amx` is non-empty, refuses an existing destination, uploads
only that file, and verifies the remote reported byte size.

However, the current workflow does not accept an independently approved
expected commit SHA or expected artifact SHA-256 as required inputs and compare
them to the selected run/artifact before upload. It prints the run's commit
and local SHA-256, but printing is not an approval binding. Therefore a
successful staging run and the workflow's boolean confirmation are not
sufficient release authorization. Do not dispatch this workflow until a
separate reviewed plan binds the exact commit, artifact digest, run ID,
destination, backup/restore evidence and rollback procedure, followed by
explicit user approval.

No BR9LO API call, upload, configuration change, migration, restart, or
cutover was performed during this follow-up. Lemehost remains outside scope.
