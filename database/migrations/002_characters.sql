-- Migration 002: account-owned roleplay character identity.
-- Apply only to a disposable development database until backup/restore and
-- the production engine/version have been verified.
-- Prerequisite: database/indonesiaroleplay.sql (accounts table).
--
-- Deliberately does not choose slot limits, name uniqueness scope, spawn
-- defaults, starting money, or character deletion policy.

CREATE TABLE IF NOT EXISTS characters (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT,
  account_id INT UNSIGNED NOT NULL,
  character_name VARCHAR(24) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_played_at TIMESTAMP NULL DEFAULT NULL,
  PRIMARY KEY (id),
  KEY idx_characters_account_id (account_id),
  KEY idx_characters_account_name (account_id, character_name),
  CONSTRAINT fk_characters_account
    FOREIGN KEY (account_id) REFERENCES accounts(id)
    ON UPDATE RESTRICT
    ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
