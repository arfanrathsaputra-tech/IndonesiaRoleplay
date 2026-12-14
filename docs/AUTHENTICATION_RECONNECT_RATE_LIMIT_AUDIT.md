# Authentication reconnect and brute-force rate-limit audit

Status: source review and test specification only. No authentication policy, schema, or runtime behavior changed.
Reviewed: 2026-12-14
Base: staging

## Finding

The gamemode enforces a maximum of three failed password verifications per connected player session:

- `g_LoginAttempts[playerid]` increments after an unsuccessful BCrypt verification.
- The player is kicked after the third failure.
- `OnPlayerConnect` resets `g_LoginAttempts[playerid]` to zero.

Consequently, reconnecting starts a fresh attempt counter. The current limit is a per-connection guard, not an effective account-level or source-level brute-force rate limit. An attacker who can reconnect repeatedly can obtain another three guesses each time. This is a source-level weakness, not evidence that an attack has occurred.

## Risk

The current control slows repeated guesses within one live connection but does not impose a durable bound across reconnects, player-slot reuse, or multiple simultaneous sessions. A per-player array counter is not an adequate sole control for password guessing against an account.

## Required design before implementation

Do not add an IP-only blocklist or persistent schema change without a reviewed policy. A safe design should consider:

1. Account-keyed failure windows that survive reconnects and are shared across sessions.
2. A separate source/network throttle to limit account enumeration and connection churn, with care for shared NAT networks.
3. Bounded memory and expiry/cleanup behavior; no unbounded per-username or per-IP map.
4. Atomic updates when several sessions attempt the same account concurrently.
5. Generic user-facing errors that do not reveal whether an account exists.
6. Redacted observability: never log plaintext passwords, hashes, connection strings, or full SQL.
7. Recovery policy for legitimate users, including cooldown duration and support/admin override rules.
8. Tests against disposable storage and server instances only.

Before implementation, decide whether the canonical account key follows the existing database collation or a separately specified normalized identity policy. The existing `utf8mb4_unicode_ci` unique index may treat some byte-distinct names as equal; do not invent a normalization rule in code.

## Required regression scenarios

- Three wrong passwords in one connection trigger the current disconnect behavior.
- Disconnect/reconnect does not reset the durable account failure window.
- Player-slot reuse does not inherit another player's throttle state.
- Concurrent attempts against one account update the same failure window atomically.
- Attempts against a different account are not incorrectly blocked by another account's counter.
- Expired windows recover according to the documented cooldown.
- Shared-NAT clients are not permanently locked out by one user's failures.
- Database/storage outage fails closed without silently disabling the rate limit.
- Logs and artifacts contain no password, hash, API key, or full SQL.

## Evidence boundary

This is a source-level finding and design/test plan. No rate-limit implementation, database migration, BR9LO access, production configuration change, upload, restart, or Lemehost operation was performed or authorized. The existing three-attempt connection guard remains in place. Authentication scenarios still require an isolated open.mp client round-trip before they can be marked passed.
