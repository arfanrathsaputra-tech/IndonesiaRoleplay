-- Run only after taking a verified database backup.
-- Existing SHA-256 hashes remain legacy hashes and must not be treated as BCrypt.
-- Require users to reset/re-register; this migration only prevents hash truncation.
ALTER TABLE accounts
  MODIFY COLUMN password_hash VARCHAR(255) NOT NULL;
