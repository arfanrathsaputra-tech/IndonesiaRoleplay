# Account identity and username collation audit

Status: audit and test specification only. No username normalization, schema change, or migration is authorized by this document.
Reviewed against staging commit 9bb68d5a675493386a812a798f69593d8c172385.

## Current repository facts

The fresh-install schema defines:

```sql
username VARCHAR(24) NOT NULL,
UNIQUE KEY uq_accounts_username (username)
...
ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

The gamemode obtains the player's account name with `GetPlayerName`, then uses that value for the account SELECT and registration INSERT. The database unique index is the final duplicate-account guard.

## Consequences to verify

- The column inherits the table's `utf8mb4_unicode_ci` collation. The `_ci` suffix denotes case-insensitive comparisons; Unicode collation behavior can also equate some accented or canonically equivalent strings. Exact equivalence depends on the MySQL/MariaDB version and collation implementation.
- The unique index therefore may reject two byte-distinct usernames as duplicates. This is not necessarily identical to Pawn's string comparison behavior.
- A 24-character column is a schema constraint; the exact maximum accepted by the client name API and the database encoding must be tested rather than assumed.
- The current gamemode does not define an explicit canonicalization policy (for example, lowercase-only, ASCII-only, or Unicode normalization). Do not add one implicitly.
- The existing registration flow relies on the unique index. Concurrent duplicate registration and duplicate-key query failure behavior remain runtime test cases.

## Isolated test matrix

Run only against a disposable MySQL/MariaDB database with the same server product/version, schema, connection character set, and collation as the intended runtime. Do not run these tests on BR9LO production or Lemehost.

1. Insert a test username, then attempt an exact duplicate. Exactly one account row must exist.
2. Attempt a case-only variant (for example, `TestUser` and `testuser`). Record whether the collation treats them as equal.
3. Attempt accent and Unicode normalization variants using test-only values. Record database comparison results; do not infer from visual appearance.
4. Test names at the 24-character boundary and one character beyond through the actual player-name path and a direct disposable DB fixture.
5. Submit concurrent registration requests for the same username. Verify exactly one row, no false success, no stale authentication state, and expected behavior for the losing request.
6. Repeat after reconnect and player-slot reuse to ensure callbacks cannot affect a new session.

Retain server product/version, collation metadata, redacted outcomes, row counts, and client-visible results. Never log credentials, password hashes, or full SQL statements.

## Decisions required before changing identity rules

The project owner must decide whether account identity should preserve game names exactly, use case-insensitive uniqueness, restrict names to ASCII, or adopt another explicit policy. Also decide whether character names should follow the same policy or a separate one. Until then, retain the current schema and do not add normalization code.

## Related implementation constraints

- Keep the existing unique database constraint as the authoritative duplicate guard.
- Do not handle a duplicate-key error by treating it as a missing account.
- Do not broaden `OnQueryError` into a global disconnect rule. R41-4 does not provide the player/session custom callback arguments to the global error handler; same-operation pending requests can be grouped.
- If future code changes the collation or canonicalization policy, provide a versioned migration, collision report, verified backup, restore rehearsal, and rollback/compensation plan before deployment.

## References

- MySQL character set and collation documentation: https://dev.mysql.com/doc/refman/8.4/en/charset-collation.html
- MySQL Unicode character sets: https://dev.mysql.com/doc/refman/8.4/en/charset-unicode-sets.html
- Current project schema: `database/indonesiaroleplay.sql`
- Authentication runtime test plan: `docs/AUTHENTICATION_RUNTIME_TEST_PLAN.md`
