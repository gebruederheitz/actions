#!/usr/bin/env bash
# Checks that the test workflow handed the tests an extracted SQLite
# integration through WP_TEST_SUPPORT_SQLITE_DIR, outside vendor/.
set -euo pipefail
dir=${WP_TEST_SUPPORT_SQLITE_DIR:?WP_TEST_SUPPORT_SQLITE_DIR is not set}
test -f "$dir/db.copy"
test -f "$dir/wp-includes/sqlite/db.php"
case "$dir" in */vendor/*) echo "$dir is inside vendor/" >&2; exit 1 ;; esac
echo "SQLite integration in $dir, created by run $(cat "$dir/created-by")"
