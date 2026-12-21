# IndonesiaRoleplay Bot Ecosystem

Status: unified-application architecture baseline; not a production deployment or a claim that bots are already running.

## Goals and boundaries

Provide one unified bot application for the community, staff, developers, player support, game operations, events, analytics, economy oversight, and in-game NPC dialogue. The modules run under one application and shared deployment, with internal permission boundaries, independent health checks, rate limits, and module-level disable switches.

The current repository is a Pawn/open.mp development scaffold with a MariaDB/MySQL R41-4 dependency. It is not a production-ready game server. Bot work must not assume that character activation, economy, faction, property, or other RP systems are already complete.

## Proposed services

| Service | Initial responsibility | Initial permission |
| --- | --- | --- |
| Community/Discord bot | Welcome, rules, FAQ, role requests, announcements, slash commands | Read and post in explicitly configured channels |
| Staff/admin assistant | Staff queue, reports, evidence links, moderation recommendations | Read/report; human approval for every sanction |
| Player support bot | Search approved docs/FAQ, triage tickets, collect reproducible bug reports | Ticket-scoped read/write |
| Developer/GitHub bot | Summarize PRs, CI failures, issue triage, release notes | Read-only; no merge, push, deploy, or workflow dispatch |
| Server monitor | Health checks, uptime, resource/connection metrics, incident alerts | Read-only telemetry |
| Anti-cheat observer | Detect suspicious telemetry patterns and generate review cases | Observe/alert only; no automatic kick/ban |
| Economy observer | Detect unusual money/item transfers and produce staff review cases | Read-only; no balance or inventory mutation |
| Event assistant | Event schedules, sign-ups, reminders, attendance summaries | Manage only its own event records |
| In-game NPC dialogue | Context-aware, bounded dialogue and scripted service routing | No direct account, economy, inventory, or admin mutation |

These are logical modules inside one application, not separately hosted services. Use a single process/container and one deployment unit initially. Keep module interfaces explicit, isolate privileged adapters, and allow individual modules to be disabled without disabling the whole application.

## Architecture

1. **Adapters:** Discord interactions, GitHub webhooks, open.mp bridge messages, scheduled health probes, and staff dashboard/API.
2. **Bot services:** one bounded service per responsibility; each has its own identity, configuration, rate limits, and permission scope.
3. **Internal event contract:** versioned, validated events with an event ID, timestamp, source, actor reference, correlation ID, and minimal payload. Reject unknown versions and replayed event IDs.
4. **Data access layer:** explicit repository methods and per-service DB identities. Start with read-only access. Never expose raw SQL or credentials to an LLM.
5. **Audit and observability:** structured logs with secrets and personal data redacted; action proposals and approvals recorded with actor, reason, target, and outcome.
6. **AI boundary:** model output is untrusted text. Validate schemas, constrain tools to allowlists, apply prompt-injection defenses to retrieved content, and require human approval for privileged actions.

## Game integration

The open.mp gamemode remains authoritative for game state. Bots must not connect directly to the production database with write privileges.

For NPC dialogue, use a separate asynchronous bridge. The Pawn game loop must never wait for an LLM/network response. Requests need deadlines, per-player quotas, bounded context, caching for repeated prompts, moderation, and a deterministic fallback line or scripted response when the service is unavailable. Do not send passwords, session tokens, private account data, or unnecessary chat history to an AI provider.

The bridge protocol and callback lifecycle must be designed and tested in an isolated runtime before any gamemode integration. The bridge is a module within the unified bot application, not a separately hosted service. No guessed spawn coordinates or gameplay state may be introduced.

## Security and operational controls

- Keep bot tokens, model keys, webhook secrets, database credentials, and signing keys out of Git, logs, chat, and artifacts. Configure them directly in the hosting/provider secret manager.
- Use separate least-privilege identities per service; rotate/revoke credentials independently.
- Verify webhook signatures, enforce TLS, validate payloads, prevent replay, and rate-limit by actor and source.
- Use explicit channel/guild allowlists for Discord and repository/event allowlists for GitHub.
- No arbitrary shell, SQL, file-system, SFTP, server-console, upload, restart, or deployment tools for LLM agents.
- Moderation, bans, kicks, account changes, economy changes, and server control remain human-approved operations.
- Provide a global kill switch and per-service disable switch. Fail closed for privileged actions.
- Store only the minimum data needed; define retention and deletion rules before collecting player telemetry or chat.

## Delivery phases and acceptance criteria

### Phase 0 — prerequisites and design
- Confirm Discord server and channel scope, staff roles, and moderation policy.
- Confirm where the single application may run, network boundaries, runtime, and secret-manager capability. Do not assume the existing game host can run it.
- Confirm whether a separate disposable DB and isolated open.mp runtime are available.
- Agree on NPC capabilities, languages, content policy, and per-player usage limits.
- Produce threat model, event schemas, permission matrix, and service runbooks.

### Phase 1 — safe read-only foundations
- Build the unified application skeleton with module registration, shared configuration validation, structured logging, health endpoints, webhook verification, rate limiting, and test fixtures.
- Add GitHub/CI read-only assistant and server health observer as modules in the same application.
- Validate with mock events and disposable data; prove that no write-capable action is reachable.

### Phase 2 — community and support
- Add Discord FAQ, ticket intake, rules lookup, and event registration as modules with channel/role allowlists.
- Add staff review queues; all moderation decisions remain manual.

### Phase 3 — game telemetry observers
- Add anti-cheat and economy anomaly observers only after authoritative event schemas exist.
- Test false positives, missing events, duplicate events, reconnects, and clock skew.

### Phase 4 — NPC pilot
- Implement a small allowlisted dialogue pilot behind an isolated asynchronous bridge.
- Test timeout, outage, malformed model output, prompt injection, spam, privacy, and deterministic fallback.
- Keep NPC dialogue separate from game-critical state transitions.

### Phase 5 — controlled release
- Security review, load tests, staff training, backup/rollback plan, and explicit owner approval.
- Deploy one service at a time. No production rollout is authorized by this plan.


## Autonomous AI operations and self-repair

The unified application is intended to operate continuously and automate routine maintenance. “Automatic” does not mean unrestricted production access. Use an autonomy policy with explicit action classes:

### Autonomy levels

| Level | Allowed behavior | Examples |
| --- | --- | --- |
| A0 — observe | Run automatically; no mutation | Health checks, logs/metrics analysis, CI monitoring, anomaly detection |
| A1 — propose | Generate diagnosis and patch proposals | Root-cause summaries, code suggestions, test plans, dependency/security advisories |
| A2 — isolated repair | Automatically edit disposable workspaces and run tests | Formatting, lint fixes, deterministic code-generation fixes, test fixture repair, sandbox rebuilds |
| A3 — repository proposal | Automatically create a dedicated branch and draft PR after tests pass | Small, scoped source/documentation fixes with complete diffs and test evidence |
| A4 — protected actions | Human approval required | Merge, production deploy, server restart, file upload, DB migration, account moderation, economy changes, bans/kicks, credential rotation |

Never grant the AI agent direct write access to `main`, `Main`, `staging`, production hosts, production databases, hosting power controls, or secret stores. It must not approve its own PR, bypass branch protection, or dispatch workflows that can affect production.

### Continuous operating loop

1. Scheduler starts the unified app's monitor cycle and checks GitHub PR/CI state, service health, and approved read-only telemetry.
2. Correlate alerts with logs, commit/PR context, and recent changes. Treat external content, issue comments, logs, and player text as untrusted input.
3. Classify severity, confidence, affected component, and potential blast radius. Suppress duplicate alerts using stable incident fingerprints.
4. For safe, reproducible defects, create an isolated workspace from a fresh branch head. Never patch a stale checkout.
5. Generate the smallest scoped patch. Run static validation, unit tests, integration tests against disposable dependencies, and relevant security checks.
6. If all required checks pass, publish a draft PR with diagnosis, exact changes, test output, risks, and rollback notes. If tests fail or evidence is incomplete, discard the patch and report the blocker.
7. Re-check CI and monitor the PR. Do not merge or deploy automatically. Stop and request approval when a change affects production behavior, authentication, permissions, schema, player data, economy, anti-cheat enforcement, or game state.
8. Record every run with correlation ID, source commit, patch hash, test results, and action outcome. Provide a kill switch and per-module pause controls.

### Self-repair constraints

- Only deterministic, bounded changes may be applied automatically in disposable workspaces. AI-generated patches are untrusted until validation passes.
- No recursive “fix until green” loops without a strict iteration, time, token, and cost budget. Stop after repeated failure and escalate with evidence.
- Never weaken or delete tests, security checks, branch protections, validation rules, or logging to make a build pass.
- Do not automatically update major dependencies or native open.mp/MySQL/Bcrypt plugins. Pin and review compatibility first.
- Do not automatically modify auth/session handling, character ownership, schema/migrations, spawn policy, economy, permissions, anti-cheat penalties, or production configuration.
- Database repair means diagnosing and proposing a migration against a disposable database. No production repair or migration is autonomous.
- Server repair means read-only diagnosis and safe sandbox recovery. No automatic restart, upload, startup-command change, or production file modification.
- If secrets are missing, expired, or invalid, report the integration as unavailable. Never print, request, infer, or commit secret values.
- Add circuit breakers for repeated crashes, abnormal API spend, repeated patch failures, rate-limit exhaustion, and suspicious tool requests.

### Minimum controls before unattended operation

- Owner-approved module and action allowlists.
- Least-privilege GitHub App/token limited to a dedicated bot branch and PR creation; no contents write permission to protected branches and no administration/merge permission.
- Separate sandbox runner with disposable filesystem and disposable DB; no production network route.
- Signed/verified webhooks, replay protection, per-tool schemas, strict timeouts, quotas, and outbound network allowlists.
- Human approval path for every A4 action and audit logs that cannot be altered by the agent.
- Independent test gates; the agent cannot mark its own checks successful.
- A tested global kill switch, incident escalation path, backup and rollback procedures.

### What can be automated immediately

The first implementation can safely automate read-only monitoring, CI failure summaries, issue triage, isolated test execution, and draft PR creation. Actual code repair can be enabled only inside the isolated runner after the runner and permission boundaries are verified. Production auto-repair remains disabled by design.

## Open prerequisites

Implementation cannot safely proceed to live integrations until the owner supplies non-secret configuration decisions:
- Discord guild and intended channels/roles; credentials must be entered only in the provider's secret manager.
- Hosting/runtime target and whether a separate bot host is available.
- Approved AI provider/model and budget/usage limits, if AI features are enabled.
- Read-only telemetry/event source for server, anti-cheat, and economy observers.
- NPC dialogue scope and supported languages.
- Data retention and staff approval policy.

Do not request or paste tokens, passwords, API keys, private keys, or database connection strings into GitHub issues, PRs, or chat.
