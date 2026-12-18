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
  --default-character-set=utf8mb4 --init-command='SET SESSION check_constraint_checks=ON' --batch --skip-column-names)

"${mysql_cmd[@]}" < database/indonesiaroleplay.sql
"${mysql_cmd[@]}" < database/migrations/001_password_hash_varchar.sql
"${mysql_cmd[@]}" < database/migrations/002_characters.sql

query() { "${mysql_cmd[@]}" --execute "$1"; }
[[ "$(query "SELECT @@SESSION.check_constraint_checks")" == "1" ]] || { echo "FAIL: MariaDB CHECK constraints must be enabled for every test connection" >&2; exit 1; }
expect_mysql_error() {
  local statement="$1" expected_code="$2" label="$3" error_file
  error_file="$(mktemp)"
  if query "$statement" >/dev/null 2>"$error_file"; then
    echo "FAIL: SQL unexpectedly succeeded: $label" >&2
    rm -f "$error_file"
    exit 1
  fi
  if ! grep -Eq "ERROR $expected_code \(" "$error_file"; then
    echo "FAIL: SQL failed with an unexpected error (expected MySQL $expected_code): $label" >&2
    rm -f "$error_file"
    exit 1
  fi
  rm -f "$error_file"
}
expect_failure() {
  if query "$1" >/dev/null 2>&1; then
    echo "FAIL: SQL unexpectedly succeeded: $2" >&2
    exit 1
  fi
}
expect_error_code() {
  local expected_code="$1" statement="$2" description="$3" output
  if output="$(query "$statement" 2>&1)"; then
    echo "FAIL: SQL unexpectedly succeeded: $description" >&2
    exit 1
  fi
  if ! grep -Eq "ERROR ${expected_code} " <<<"$output"; then
    echo "FAIL: expected MariaDB error ${expected_code} for $description; got: $output" >&2
    exit 1
  fi
}

# Seed a pre-existing character to verify migration backfill on upgrade.
query "INSERT INTO accounts (username,password_hash) VALUES ('irp_ci_backfill_owner','ci-placeholder')"
backfill_owner="$(query "SELECT id FROM accounts WHERE username='irp_ci_backfill_owner'")"
query "INSERT INTO characters (account_id,character_name) VALUES ($backfill_owner,'CI_Backfill_Character')"
"${mysql_cmd[@]}" < database/migrations/003_character_persistence.sql

# Verify migration metadata.
[[ "$(query "SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME IN ('id','account_id','character_name','created_at','last_played_at')")" == "5" ]] || { echo "FAIL: character columns missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND COLUMN_NAME='account_id' AND REFERENCED_TABLE_NAME='accounts' AND REFERENCED_COLUMN_NAME='id'")" == "1" ]] || { echo "FAIL: account ownership foreign key missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND CONSTRAINT_NAME='fk_characters_account' AND COLUMN_NAME='account_id' AND REFERENCED_TABLE_NAME='accounts' AND REFERENCED_COLUMN_NAME='id'")" == "1" ]] || { echo "FAIL: named account ownership foreign key metadata missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='character_positions' AND CONSTRAINT_NAME='chk_character_positions_complete'")" == "1" ]] || { echo "FAIL: position CHECK constraint metadata missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS WHERE CONSTRAINT_SCHEMA=DATABASE() AND TABLE_NAME='character_stats' AND CONSTRAINT_NAME='chk_character_stats_complete'")" == "1" ]] || { echo "FAIL: stats CHECK constraint metadata missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME='characters' AND INDEX_NAME='uq_characters_character_name' AND NON_UNIQUE=0 AND COLUMN_NAME='character_name'")" == "1" ]] || { echo "FAIL: global unique-name index missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA=DATABASE() AND EVENT_OBJECT_TABLE='characters' AND TRIGGER_NAME IN ('characters_before_insert','characters_before_update','characters_after_delete')")" == "3" ]] || { echo "FAIL: character enforcement triggers missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME IN ('character_positions','character_stats')")" == "2" ]] || { echo "FAIL: persistent character state tables missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA=DATABASE() AND TRIGGER_NAME='characters_after_insert_state'")" == "1" ]] || { echo "FAIL: automatic character state trigger missing" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=(SELECT id FROM characters WHERE character_name='CI_Backfill_Character') AND pos_x IS NULL AND pos_y IS NULL AND pos_z IS NULL AND angle IS NULL AND interior_id IS NULL AND virtual_world IS NULL")" == "1" ]] || { echo "FAIL: existing character position row was not backfilled empty" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_stats WHERE character_id=(SELECT id FROM characters WHERE character_name='CI_Backfill_Character') AND skin_id IS NULL AND health IS NULL AND armor IS NULL")" == "1" ]] || { echo "FAIL: existing character stats row was not backfilled empty" >&2; exit 1; }

# Create disposable accounts.
query "INSERT INTO accounts (username,password_hash) VALUES ('irp_ci_owner_a','ci-placeholder'),('irp_ci_owner_b','ci-placeholder'),('irp_ci_owner_c','ci-placeholder')"
owner_a="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_a'")"
owner_b="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_b'")"
owner_c="$(query "SELECT id FROM accounts WHERE username='irp_ci_owner_c'")"

# First account may create exactly two characters.
query "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_One'),($owner_a,'CI_Character_Two')"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "2" ]] || { echo "FAIL: slot counter did not reach two" >&2; exit 1; }

# New characters receive empty position/stat rows; complete snapshots are accepted.
state_char_id="$(query "SELECT id FROM characters WHERE character_name='CI_Character_One'")"
empty_state_char_id="$(query "SELECT id FROM characters WHERE character_name='CI_Character_Two'")"
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=$state_char_id AND pos_x IS NULL AND pos_y IS NULL AND pos_z IS NULL AND angle IS NULL AND interior_id IS NULL AND virtual_world IS NULL")" == "1" ]] || { echo "FAIL: new character position row must start empty" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_stats WHERE character_id=$state_char_id AND skin_id IS NULL AND health IS NULL AND armor IS NULL")" == "1" ]] || { echo "FAIL: new character stats row must start empty" >&2; exit 1; }
query "UPDATE character_positions SET pos_x=123.4567,pos_y=-12.3,pos_z=8.0,angle=90.0,interior_id=0,virtual_world=0,updated_at=CURRENT_TIMESTAMP WHERE character_id=$state_char_id"
query "UPDATE character_stats SET skin_id=0,health=100.0,armor=0.0,updated_at=CURRENT_TIMESTAMP WHERE character_id=$state_char_id"
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=$state_char_id AND pos_x IS NOT NULL AND pos_y IS NOT NULL AND pos_z IS NOT NULL AND angle IS NOT NULL AND interior_id IS NOT NULL AND virtual_world IS NOT NULL")" == "1" ]] || { echo "FAIL: complete position snapshot was not stored" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_stats WHERE character_id=$state_char_id AND skin_id IS NOT NULL AND health IS NOT NULL AND armor IS NOT NULL")" == "1" ]] || { echo "FAIL: complete stats snapshot was not stored" >&2; exit 1; }
# Runtime checkpoint SQL contract: both child tables update in one owner-scoped statement.
query "UPDATE characters AS c
  INNER JOIN character_positions AS p ON p.character_id=c.id
  INNER JOIN character_stats AS s ON s.character_id=c.id
  SET p.pos_x=222.25,p.pos_y=-33.5,p.pos_z=9.5,p.angle=180.0,
      p.interior_id=0,p.virtual_world=0,p.updated_at=CURRENT_TIMESTAMP,
      s.skin_id=7,s.health=88.0,s.armor=12.0,s.updated_at=CURRENT_TIMESTAMP
  WHERE c.id=$state_char_id AND c.account_id=$owner_a"
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=$state_char_id AND pos_x=222.25 AND pos_y=-33.5 AND pos_z=9.5 AND angle=180.0 AND interior_id=0 AND virtual_world=0")" == "1" ]] || { echo "FAIL: owner-scoped atomic save did not update the complete position snapshot" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_stats WHERE character_id=$state_char_id AND skin_id=7 AND health=88.0 AND armor=12.0")" == "1" ]] || { echo "FAIL: owner-scoped atomic save did not update the complete stats snapshot" >&2; exit 1; }
idempotent_rows="$(query "UPDATE characters AS c
  INNER JOIN character_positions AS p ON p.character_id=c.id
  INNER JOIN character_stats AS s ON s.character_id=c.id
  SET p.pos_x=222.25,p.pos_y=-33.5,p.pos_z=9.5,p.angle=180.0,
      p.interior_id=0,p.virtual_world=0,
      s.skin_id=7,s.health=88.0,s.armor=12.0
  WHERE c.id=$state_char_id AND c.account_id=$owner_a;
  SELECT ROW_COUNT()")"
[[ "$idempotent_rows" == "0" ]] || { echo "FAIL: idempotent save must demonstrate zero changed rows" >&2; exit 1; }
query "UPDATE characters AS c
  INNER JOIN character_positions AS p ON p.character_id=c.id
  INNER JOIN character_stats AS s ON s.character_id=c.id
  SET p.pos_x=333.0,p.pos_y=333.0,p.pos_z=33.0,p.angle=90.0,
      p.interior_id=0,p.virtual_world=0,p.updated_at=CURRENT_TIMESTAMP,
      s.skin_id=8,s.health=77.0,s.armor=7.0,s.updated_at=CURRENT_TIMESTAMP
  WHERE c.id=$state_char_id AND c.account_id=$owner_b"
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=$state_char_id AND pos_x=222.25")" == "1" ]] || { echo "FAIL: wrong account changed character position" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_stats WHERE character_id=$state_char_id AND skin_id=7 AND health=88.0 AND armor=12.0")" == "1" ]] || { echo "FAIL: wrong account changed character stats" >&2; exit 1; }
expect_failure "UPDATE characters AS c INNER JOIN character_positions AS p ON p.character_id=c.id INNER JOIN character_stats AS s ON s.character_id=c.id SET p.pos_x=444.0,p.pos_y=444.0,p.pos_z=44.0,p.angle=45.0,p.interior_id=0,p.virtual_world=0,p.updated_at=CURRENT_TIMESTAMP,s.skin_id=9,s.health=-1.0,s.armor=1.0,s.updated_at=CURRENT_TIMESTAMP WHERE c.id=$state_char_id AND c.account_id=$owner_a" "invalid stats must reject the complete multi-table checkpoint"
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=$state_char_id AND pos_x=222.25 AND pos_y=-33.5 AND pos_z=9.5")" == "1" ]] || { echo "FAIL: failed stats update partially changed position snapshot" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_stats WHERE character_id=$state_char_id AND skin_id=7 AND health=88.0 AND armor=12.0")" == "1" ]] || { echo "FAIL: failed multi-table update changed stats snapshot" >&2; exit 1; }
query "DELETE FROM character_stats WHERE character_id=$state_char_id"
query "UPDATE characters AS c
  INNER JOIN character_positions AS p ON p.character_id=c.id
  INNER JOIN character_stats AS s ON s.character_id=c.id
  SET p.pos_x=555.0,p.pos_y=555.0,p.pos_z=55.0,p.angle=45.0,
      p.interior_id=0,p.virtual_world=0,p.updated_at=CURRENT_TIMESTAMP,
      s.skin_id=10,s.health=66.0,s.armor=6.0,s.updated_at=CURRENT_TIMESTAMP
  WHERE c.id=$state_char_id AND c.account_id=$owner_a"
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=$state_char_id AND pos_x=222.25 AND pos_y=-33.5 AND pos_z=9.5")" == "1" ]] || { echo "FAIL: save without stats row partially changed position snapshot" >&2; exit 1; }
query "INSERT INTO character_stats (character_id,skin_id,health,armor) VALUES ($state_char_id,7,88.0,12.0)"

expect_failure "UPDATE character_positions SET pos_x=1.0 WHERE character_id=$empty_state_char_id" "partial position snapshots must be rejected"
expect_failure "UPDATE character_positions SET angle=360.0 WHERE character_id=$state_char_id" "position angle must be below 360 degrees"
expect_failure "UPDATE character_stats SET health=-1 WHERE character_id=$state_char_id" "negative health must be rejected"

expect_error_code 1644 "INSERT INTO characters (account_id,character_name) VALUES ($owner_a,'CI_Character_Three')" "third character must be rejected by the trigger"

# Global uniqueness is case-insensitive under utf8mb4_unicode_ci.
expect_error_code 1062 "INSERT INTO characters (account_id,character_name) VALUES ($owner_b,'ci_character_one')" "global duplicate name must be rejected by the unique index"

# Ownership cannot be reassigned, and orphan rows are blocked by the FK.
expect_mysql_error "UPDATE characters SET account_id=$owner_b WHERE character_name='CI_Character_One'" 1644 "character ownership must be rejected by the immutable-owner trigger"
expect_mysql_error "INSERT INTO characters (account_id,character_name) VALUES (4294967295,'CI_Orphan_Test')" 1644 "missing account must be rejected by the slot trigger"

# Deleting a character releases exactly one slot and cascades its empty state rows.
query "DELETE FROM characters WHERE account_id=$owner_a AND character_name='CI_Character_Two'"
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_a")" == "1" ]] || { echo "FAIL: deleting character did not release slot" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_positions WHERE character_id=$empty_state_char_id")" == "0" ]] || { echo "FAIL: deleted character position row was not cascaded" >&2; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM character_stats WHERE character_id=$empty_state_char_id")" == "0" ]] || { echo "FAIL: deleted character stats row was not cascaded" >&2; exit 1; }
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
[[ "$(query "SELECT character_slots_used FROM accounts WHERE id=$owner_c")" == "2" ]] || { echo "FAIL: concurrent inserts corrupted the slot counter" >&2; rm -rf "$race_dir"; exit 1; }
[[ "$(query "SELECT COUNT(*) FROM characters WHERE account_id=$owner_c")" == "2" ]] || { echo "FAIL: concurrent inserts exceeded the two-character cap" >&2; rm -rf "$race_dir"; exit 1; }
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
rm -rf "$race_dir"

# Clean up only disposable fixtures, including the pre-migration backfill account.
query "DELETE FROM characters WHERE account_id IN ($owner_a,$owner_b,$owner_c,$backfill_owner)"
query "DELETE FROM accounts WHERE id IN ($owner_a,$owner_b,$owner_c,$backfill_owner)"
echo "PASS: character identity constraints, persistent state backfill/creation, complete snapshots, and cascade cleanup"
