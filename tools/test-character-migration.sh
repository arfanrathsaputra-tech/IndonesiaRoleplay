#!/usr/bin/env bash
# Applies migrations and exercises character constraints on disposable CI MariaDB.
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

query() { "${mysql_cmd[@]}" --execute "$1"; }
expect_failure() {
  if query "$1" >/dev/null 2>&1; then
    echo "FAIL: SQL unexpectedly succeeded: $2" >&2
    exit 1
  fi
}

# Verify migration metadata.
[[ "$(query "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME IN ('id','account_id','character_name','created_at','last_played_at')")" == "5" ]] || { echo "FAIL: character columns missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME='account_id' AND REFERENCED_TABLE_NAME='accounts' AND REFERENCED_COLUMN_NAME='id'")" == "1" ]] || { echo "FAIL: account ownership foreign key missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND INDEX_NAME='uq_characters_character_name' AND NON_UNIQUE=0 AND COLUMN_NAME='character_name'")" == "1" ]] || { echo "FAIL: global unique-name index missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA=DATABASE() AND EVENT_OBJECT_TABLE='characters' AND TRIGGER_NAME IN ('characters_before_insert','characters_before_update','characters_after_delete')")" == "3" ]] || { echo "FAIL: character enforcement triggers missing" >&2; exit 1; }

# Create two disposable accounts.
query "INSERT INTO accounts (username,password_hash) VALUES ('irp_ci_owner_a','ci-placeholder'),('irp_ci_owner_b','ci-placeholder')"
owner_a="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_a'")"
owner_b="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_b'")"

# First account may create exactly two characters.
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_One'),($owner_a,'CI_Character_Two')"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "2" ]] || { echo "FAIL: slot counter did not reach two" >&2; exit 1; }
expect_failure "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_Three')" "third character must be rejected"

# Global uniqueness is case-insensitive under utf8mb4_unicode_ci.
expect_failure "INSERT INTO characters (account_id,character_name) VALUES ($owner_b,'ci_character_one')" "global duplicate name must be rejected"

# Ownership cannot be reassigned, and orphan rows are blocked by the FK.
expect_failure "UPDATE characters SET account_id=$owner_b WHERE character_name='CI_Character_One'" "character ownership must be immutable"
expect_failure "INSERT INTO characters (account_id,character_name) VALUES (4294967295,'CI_Orphan_Test')" "orphan character must be rejected"

# Deleting a character releases exactly one slot.
query "DELETE FROM characters WHERE account_id=$owner_a AND character_name='CI_Character_Two'"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "1" ]] || { echo "FAIL: deleting character did not release slot" >&2; exit 1; }
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_Replacement')"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "2" ]] || { echo "FAIL: released slot could not be reused" >&2; exit 1; }

# Clean up only the disposable test rows.
query "DELETE FROM characters WHERE account_id IN ($owner_a,$owner_b)"
query "DELETE FROM accounts WHERE id IN ($owner_a,$owner_b)"
echo "PASS: character schema, owner FK, global unique names, two-slot trigger, immutable ownership and slot release"
