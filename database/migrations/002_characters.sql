-- Migration 002: account-owned roleplay character identity.
-- Apply once after database/indonesiaroleplay.sql and migration 001.
-- CI applies this only to an isolated, disposable MariaDB 10.11 database.
--
-- Policy: at most two characters per account, enforced atomically by the
-- BEFORE INSERT trigger through a conditional update of the owning account.
-- Character names are globally unique under utf8mb4_unicode_ci.

ALTER TABLE accounts
  ADD COLUMN character_slots_used TINYINT UNSIGNED NOT NULL DEFAULT 0,
  ADD CONSTRAINT chk_accounts_character_slots_used
    CHECK (character_slots_used <= 2);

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

DELIMITER //
CREATE TRIGGER characters_before_insert
BEFORE INSERT ON characters
FOR EACH ROW
BEGIN
  UPDATE accounts
     SET character_slots_used = character_slots_used + 1
   WHERE id = NEW.account_id
     AND character_slots_used < 2;

  IF ROW_COUNT() <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MYSQL_ERRNO = 1644,
          MESSAGE_TEXT = 'character limit reached or account unavailable';
  END IF;
END//

CREATE TRIGGER characters_before_update
BEFORE UPDATE ON characters
FOR EACH ROW
BEGIN
  IF NEW.account_id <> OLD.account_id THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'character ownership is immutable';
  END IF;
END//

CREATE TRIGGER characters_after_delete
AFTER DELETE ON characters
FOR EACH ROW
BEGIN
  UPDATE accounts
     SET character_slots_used = character_slots_used - 1
   WHERE id = OLD.account_id
     AND character_slots_used > 0;
END//
DELIMITER ;
