-- Migration 003: persistent character state storage.
-- Apply once after migrations 001 and 002.
-- State rows are created/backfilled empty; no spawn, skin, health, armor,
-- money, or inventory defaults are invented by this migration.

CREATE TABLE IF NOT EXISTS character_positions (
  character_id INT UNSIGNED NOT NULL,
  pos_x DECIMAL(10,4) NULL DEFAULT NULL,
  pos_y DECIMAL(10,4) NULL DEFAULT NULL,
  pos_z DECIMAL(10,4) NULL DEFAULT NULL,
  angle DECIMAL(7,3) NULL DEFAULT NULL,
  interior_id SMALLINT UNSIGNED NULL DEFAULT NULL,
  virtual_world INT UNSIGNED NULL DEFAULT NULL,
  updated_at TIMESTAMP NULL DEFAULT NULL,
  PRIMARY KEY (character_id),
  CONSTRAINT fk_character_positions_character
    FOREIGN KEY (character_id) REFERENCES characters(id)
    ON UPDATE RESTRICT
    ON DELETE CASCADE,
  CONSTRAINT chk_character_positions_complete
    CHECK (
      (pos_x IS NULL AND pos_y IS NULL AND pos_z IS NULL
       AND angle IS NULL AND interior_id IS NULL AND virtual_world IS NULL)
      OR
      (pos_x IS NOT NULL AND pos_y IS NOT NULL AND pos_z IS NOT NULL
       AND angle IS NOT NULL AND interior_id IS NOT NULL AND virtual_world IS NOT NULL
       AND angle >= 0 AND angle < 360)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS character_stats (
  character_id INT UNSIGNED NOT NULL,
  skin_id SMALLINT UNSIGNED NULL DEFAULT NULL,
  health DECIMAL(6,2) NULL DEFAULT NULL,
  armor DECIMAL(6,2) NULL DEFAULT NULL,
  updated_at TIMESTAMP NULL DEFAULT NULL,
  PRIMARY KEY (character_id),
  CONSTRAINT fk_character_stats_character
    FOREIGN KEY (character_id) REFERENCES characters(id)
    ON UPDATE RESTRICT
    ON DELETE CASCADE,
  CONSTRAINT chk_character_stats_complete
    CHECK (
      (skin_id IS NULL AND health IS NULL AND armor IS NULL)
      OR
      (skin_id IS NOT NULL AND health IS NOT NULL AND armor IS NOT NULL
       AND health >= 0 AND armor >= 0)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Backfill existing characters before installing the insert trigger.
INSERT INTO character_positions (character_id)
SELECT id FROM characters
ON DUPLICATE KEY UPDATE character_id = VALUES(character_id);

INSERT INTO character_stats (character_id)
SELECT id FROM characters
ON DUPLICATE KEY UPDATE character_id = VALUES(character_id);

DELIMITER //
CREATE TRIGGER characters_after_insert_state
AFTER INSERT ON characters
FOR EACH ROW
BEGIN
  INSERT INTO character_positions (character_id) VALUES (NEW.id);
  INSERT INTO character_stats (character_id) VALUES (NEW.id);
END//
DELIMITER ;
