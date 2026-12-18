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
expect_mysql_error() {
  local statement="$1" expected_code="$2" label="$3" error_file
  error_file="$(mktemp)"
  if query "$statement" >/dev/null 2>"$error_file"; then
    echo "FAIL: SQL unexpectedly succeeded: $label" >&2
    rm -f "$error_file"
    exit 1
  fi
  if ! grep -Eq "ERROR $expected_code \\(" "$error_file"; then
    echo "FAIL: SQL failed with an unexpected error (expected MySQL $expected_code): $label" >&2
    rm -f "$error_file"
    exit 1
  fi
  rm -f "$error_file"
}

# Verify migration metadata.
[[ "$(query "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME IN ('id','account_id','character_name','created_at','last_played_at')")" == "5" ]] || { echo "FAIL: character columns missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME='account_id' AND REFERENCED_TABLE_NAME='accounts' AND REFERENCED_COLUMN_NAME='id'")" == "1" ]] || { echo "FAIL: account ownership foreign key missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND INDEX_NAME='uq_characters_character_name' AND NON_UNIQUE=0 AND COLUMN_NAME='character_name'")" == "1" ]] || { echo "FAIL: global unique-name index missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA=DATABASE() AND EVENT_OBJECT_TABLE='characters' AND TRIGGER_NAME IN ('characters_before_insert','characters_before_update','characters_after_delete')")" == "3" ]] || { echo "FAIL: character enforcement triggers missing" >&2; exit 1; }

# Create disposable accounts.
query "INSERT INTO accounts (username,password_hash) VALUES ('irp_ci_owner_a','ci-placeholder'),('irp_ci_owner_b','ci-placeholder'),('irp_ci_owner_c','ci-placeholder')"
owner_a="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_a'")"
owner_b="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_b'")"
owner_c="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_c'")"

# First account may create exactly two characters.
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_One'),($owner_a,'CI_Character_Two')"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "2" ]] || { echo "FAIL: slot counter did not reach two" >&2; exit 1; }
expect_mysql_error "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_Three')" 1644 "third character must be rejected by the slot trigger"

# Global uniqueness is case-insensitive under utf8mb4_unicode_ci.
expect_mysql_error "INSERT INTO characters (account_id,character_name) VALUES ($owner_b,'ci_character_one')" 1062 "global duplicate name must hit the unique index"

# Ownership cannot be reassigned. A missing owner is rejected by the
# BEFORE INSERT slot trigger before InnoDB reaches the FK check; verify both
# protections independently rather than expecting the FK error to win.
expect_mysql_error "UPDATE characters SET account_id=$owner_b WHERE character_name='CI_Character_One'" 1644 "character ownership must be rejected by the immutable-owner trigger"
expect_mysql_error "INSERT INTO characters (account_id,character_name) VALUES (4294967295,'CI_Orphan_Test')" 1644 "missing account must be rejected by the slot trigger"
[[ "$(query "SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND CONSTRAINT_NAME='fk_characters_account' AND COLUMN_NAME='account_id' AND REFERENCED_TABLE_NAME='accounts' AND REFERENCED_COLUMN_NAME='id'")" == "1" ]] || { echo "FAIL: account ownership foreign key metadata is missing" >&2; exit 1; }

# Deleting a character releases exactly one slot.
query "DELETE FROM characters WHERE account_id=$owner_a AND character_name='CI_Character_Two'"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "1" ]] || { echo "FAIL: deleting character did not release slot" >&2; exit 1; }
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_Replacement')"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "2" ]] || { echo "FAIL: released slot could not be reused" >&2; exit 1; }

# Race two independent INSERTs for the final slot on the same account.
# Exactly one statement must commit; the other must be rejected by the trigger.
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_c,'CI_Concurrent_Seed')"
race_dir="$(mktemp -d)"
set +e
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_c,'CI_Concurrent_A')" >"$race_dir/a.out" 2>"$race_dir/a.err" &
race_a=$!
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_c,'CI_Concurrent_B')" >"$race_dir/b.out" 2>"$race_dir/b.err" &
race_b=$!
wait "$race_a"
status_a=$?
wait "$race_b"
status_b=$?
set -e

success_count=0
if [[ "$status_a" -eq 0 ]]; then success_count=$((success_count + 1)); fi
if [[ "$status_b" -eq 0 ]]; then success_count=$((success_count + 1)); fi
if [[ "$success_count" -ne 1 ]]; then
  echo "FAIL: concurrent final-slot inserts must have exactly one success (got $success_count)" >&2
  rm -rf "$race_dir"
  exit 1
fi
if [[ "$status_a" -ne 0 ]] && ! grep -Eq 'ERROR 1644 \(' "$race_dir/a.err"; then
  echo "FAIL: concurrent insert A failed for an unexpected reason" >&2
  rm -rf "$race_dir"
  exit 1
fi
if [[ "$status_b" -ne 0 ]] && ! grep -Eq 'ERROR 1644 \(' "$race_dir/b.err"; then
  echo "FAIL: concurrent insert B failed for an unexpected reason" >&2
  rm -rf "$race_dir"
  exit 1
fi
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_c")" == "2" ]] || { echo "FAIL: concurrent inserts corrupted the slot counter" >&2; rm -rf "$race_dir"; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM characters WHERE account_id=$owner_c")" == "2" ]] || { echo "FAIL: concurrent inserts exceeded the two-character cap" >&2; rm -rf "$race_dir"; exit 1; }
rm -rf "$race_dir"

# Clean up only the disposable test rows.
query "DELETE FROM characters WHERE account_id IN ($owner_a,$owner_b,$owner_c)"
query "DELETE FROM accounts WHERE id IN ($owner_a,$owner_b,$owner_c)"
echo "PASS: character schema, owner FK, global unique names, two-slot trigger, immutable ownership, slot release and concurrent final-slot enforcement"
