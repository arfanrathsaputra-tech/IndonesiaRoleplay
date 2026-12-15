#!/usr/bin/env bash
# Applies the fresh schema and versioned migrations to the disposable CI MariaDB.
# Never point this script at a production database.
set -euo pipefail

: "${IRP_MYSQL_HOST:?missing IRP_MYSQL_HOST}"
: "${IRP_MYSQL_PORT:?missing IRP_MYSQL_PORT}"
: "${IRP_MYSQL_USER:?missing IRP_MYSQL_USER}"
: "${IRP_MYSQL_PASSWORD:?missing IRP_MYSQL_PASSWORD}"
: "${IRP_MYSQL_DATABASE:?missing IRP_MYSQL_DATABASE}"

export MYSQL_PWD="$IRP_MYSQL_PASSWORD"
mysql_cmd=(mysql --protocol=tcp --connect-timeout=5
  --host="$IRP_MYSQL_HOST" --port="$IRP_MYSQL_PORT"
  --user="$IRP_MYSQL_USER" --database="$IRP_MYSQL_DATABASE"
  --default-character-set=utf8mb4 --batch --skip-column-names)

"${mysql_cmd[@]}" < database/indonesiaroleplay.sql
"${mysql_cmd[@]}" < database/migrations/001_password_hash_varchar.sql
"${mysql_cmd[@]}" < database/migrations/002_characters.sql

# Check schema metadata, owner FK, and global unique-name index.
char_columns="$("${mysql_cmd[@]}" -e "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME IN ('id','account_id','character_name','created_at','last_played_at')")"
[[ "$char_columns" == "5" ]] || { echo "FAIL: character schema columns missing" >&2; exit 1; }

fk_count="$("${mysql_cmd[@]}" -e "SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME='account_id' AND REFERENCED_TABLE_NAME='accounts' AND REFERENCED_COLUMN_NAME='id'")"
[[ "$fk_count" == "1" ]] || { echo "FAIL: account ownership foreign key missing" >&2; exit 1; }

unique_name_count="$("${mysql_cmd[@]}" -e "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND INDEX_NAME='uq_characters_character_name' AND NON_UNIQUE=0 AND COLUMN_NAME='character_name'")"
[[ "$unique_name_count" == "1" ]] || { echo "FAIL: global unique character-name index missing" >&2; exit 1; }

# Insert a disposable account and owned character, then verify ownership.
"${mysql_cmd[@]}" <<'SQL'
START TRANSACTION;
INSERT INTO accounts (username, password_hash)
VALUES ('irp_ci_owner', '$2b$12$ci-only-placeholder-hash');
SET @owner_id = LAST_INSERT_ID();
INSERT INTO characters (account_id, character_name)
VALUES (@owner_id, 'CI_Test_Character');
SELECT IF(COUNT(*) = 1, 'PASS', 'FAIL')
FROM characters
WHERE account_id = @owner_id AND character_name = 'CI_Test_Character';
ROLLBACK;
SQL

# A character pointing at a nonexistent account must be rejected by MariaDB.
if "${mysql_cmd[@]}" -e "INSERT INTO characters (account_id, character_name) VALUES (4294967295, 'CI_Orphan_Test')"; then
  echo "FAIL: orphan character insert unexpectedly succeeded" >&2
  exit 1
fi

echo "PASS: fresh schema, hash-width migration, character migration, owner FK, global name uniqueness index and orphan rejection"
