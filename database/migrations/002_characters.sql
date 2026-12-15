-- Migration 002: account-owned roleplay character identity.
-- Apply only to a disposable development database until backup/restore and
-- the production engine/version have been verified.
-- Prerequisite: database/indonesiaroleplay.sql (accounts table).
--
-- Policy: at most two characters per account (enforced by the future
-- authenticated Pawn runtime, not by this table constraint).
-- Character names are globally unique; utf8mb4_unicode_ci makes the unique
-- key case-insensitive and accent-insensitive according to this collation.
-- Runtime must validate/normalize names consistently before INSERT.

CREATE TABLE IF NOT EXISTS characters (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT,
  account_id INT UNSIGNED NOT NULL,
  character_name VARCHAR(24) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_played_at TIMESTAMP NULL DEFAULT NULL,
  PRIMARY KEY (id),
  KEY idx_characters_account_id (account_id),
  UNIQUE KEY uq_characters_character_name (character_name),
  CONSTRAINT fk_characters_account
    FOREIGN KEY (account_id) REFERENCES accounts(id)
    ON UPDATE RESTRICT
    ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
