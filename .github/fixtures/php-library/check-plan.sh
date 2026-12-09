#!/usr/bin/env bash
# Runs the "Plan" step of php-library-test.yml against a table of inputs and
# checks its outputs: the PHP minimum read from require.php, the minimum
# check's warnings, the matrix, and the refusal of malformed inputs.
#
# Usage: check-plan.sh <file holding the step's script>
# CI extracts the script with yq; see test-php-library-workflows.yml.
set -euo pipefail

plan=$(realpath "$1")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

# A fixed default list, so the cases don't change when the policy moves on.
policy='["8.3", "8.4", "8.5", "8.6"]'

# run <require.php or "-" for none> [VAR=value ...]: runs the plan in a fresh
# directory; its outputs land in $work/case/output.
run() {
  local constraint=$1
  shift
  rm -rf "$work/case"
  mkdir -p "$work/case"
  if [ "$constraint" = - ]; then
    echo '{"name": "fixture/plan"}' >"$work/case/composer.json"
  else
    jq -n --arg php "$constraint" '{name: "fixture/plan", require: {php: $php}}' >"$work/case/composer.json"
  fi
  : >"$work/case/output"
  (
    cd "$work/case"
    env -i PATH="$PATH" HOME="$HOME" \
      GITHUB_OUTPUT="$work/case/output" GITHUB_STEP_SUMMARY="$work/case/summary" \
      DEFAULT_PHP_VERSIONS="$policy" PHP_VERSIONS="" CANARY_PHP_VERSIONS="[]" \
      WORDPRESS_VERSIONS='["locked"]' WORDPRESS_PACKAGES='["johnpbloch/wordpress-core"]' LOWEST_PACKAGES='[]' \
      WORKING_DIRECTORY=. "$@" bash -e "$plan" >"$work/case/log" 2>&1
  )
}

output() { sed -n "s/^$1=//p" "$work/case/output"; }

check() { # <description> <actual> <expected>
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected '$3', got '$2'"
    sed 's/^/     | /' "$work/case/log"
    failures=$((failures + 1))
  fi
}

# minimum <require.php> <expected minimum> <expected warnings> [VAR=value ...]
minimum() {
  local constraint=$1 expected_minimum=$2 expected_warnings=$3
  shift 3
  if ! run "$constraint" "$@"; then
    check "require.php '$constraint' $*" "plan failed" "plan succeeded"
    return
  fi
  check "require.php '$constraint' $*: minimum" "$(output php-minimum)" "$expected_minimum"
  check "require.php '$constraint' $*: warnings" "$(output warnings)" "$expected_warnings"
}

differs='["minimum-differs-from-default"]'
not_tested='["minimum-not-tested"]'
both='["minimum-differs-from-default","minimum-not-tested"]'
unknown='["minimum-unknown"]'

# The forms in use, matching the policy.
minimum '>=8.3' 8.3 '[]'
minimum '^8.3' 8.3 '[]'
minimum '~8.3' 8.3 '[]'
minimum '>=8.3 <9' 8.3 '[]'
minimum '>= 8.3, < 9.0' 8.3 '[]'
minimum '>=8.3.0' 8.3 '[]'
minimum '8.3.*' 8.3 '[]'
minimum '^8.3 || ^9.0' 8.3 '[]'
minimum '^9.0 || ^8.3' 8.3 '[]'
minimum '^8.3|^9.0' 8.3 '[]'

# Higher than the policy: still tested by the default list.
minimum '^8.4' 8.4 "$differs"
minimum '^8.4' 8.4 "$differs" PHP_VERSIONS='["8.4", "8.5"]'
# Lower than the policy: an end-of-life line the default list doesn't test.
minimum '>=8.2' 8.2 "$both"
minimum '^8' 8.0 "$both"
minimum '^8.2 || ^9.0' 8.2 "$both"
# An overridden list without the minimum.
minimum '>=8.3' 8.3 "$not_tested" PHP_VERSIONS='["8.4", "8.5"]'
minimum '>=8.3' 8.3 '[]' PHP_VERSIONS='["8.3"]'
# Versions compare as versions, not as strings or numbers.
minimum '>=8.9' 8.9 '[]' DEFAULT_PHP_VERSIONS='["8.10", "8.9"]'

# Forms the check doesn't guess at.
minimum '>8.2' '' "$unknown"
minimum '*' '' "$unknown"
minimum '>=8.3 >=8.4' '' "$unknown"
minimum '<9' '' "$unknown"
minimum 'dev-main' '' "$unknown"
minimum - '' "$unknown"

# The matrix.
run '>=8.3'
check "default matrix" "$(output matrix | jq -c '[.include[] | .label]')" \
  '["PHP 8.3","PHP 8.4","PHP 8.5","PHP 8.6"]'
check "default list output" "$(output php-versions)" '["8.3","8.4","8.5","8.6"]'

run '>=8.3' PHP_VERSIONS='["8.4"]' CANARY_PHP_VERSIONS='["8.7"]' WORDPRESS_VERSIONS='["locked", "6.4"]'
check "WordPress matrix" "$(output matrix | jq -c '.include')" \
  '[{"php":"8.4","wordpress":"locked","canary":false,"lowest":false,"label":"PHP 8.4, WordPress locked"},{"php":"8.4","wordpress":"6.4","canary":false,"lowest":false,"label":"PHP 8.4, WordPress 6.4"},{"php":"8.7","wordpress":"locked","canary":true,"lowest":false,"label":"PHP 8.7, WordPress locked, canary"}]'
check "overridden list output" "$(output php-versions)" '["8.4"]'

run '>=8.3' CANARY_PHP_VERSIONS='["8.7"]'
check "canary label" "$(output matrix | jq -c '[.include[] | select(.canary) | .label]')" '["PHP 8.7, canary"]'

# Duplicates run once; a canary that is a tested line runs as a regular row only.
run '>=8.3' PHP_VERSIONS='["8.4", "8.4", "8.5"]' CANARY_PHP_VERSIONS='["8.5", "8.7", "8.7"]'
check "distinct lines" "$(output php-versions)" '["8.4","8.5"]'
check "distinct rows" "$(output matrix | jq -c '[.include[] | .label]')" '["PHP 8.4","PHP 8.5","PHP 8.7, canary"]'

# One lowest-dependencies row, on the oldest tested line (as a version) and
# the first WordPress version.
run '>=8.3' PHP_VERSIONS='["8.10", "8.9"]' WORDPRESS_VERSIONS='["locked", "6.4"]' LOWEST_PACKAGES='["phpunit/phpunit"]'
check "lowest row" "$(output matrix | jq -c '[.include[] | select(.lowest)]')" \
  '[{"php":"8.9","wordpress":"locked","canary":false,"lowest":true,"label":"PHP 8.9, WordPress locked, lowest dependencies"}]'
check "rows with a lowest row" "$(output matrix | jq '.include | length')" 5
run '>=8.3'
check "no lowest row by default" "$(output matrix | jq '[.include[] | select(.lowest)] | length')" 0

# Malformed inputs fail the plan.
refused() { # <description> VAR=value ...
  local description=$1
  shift
  if run '>=8.3' "$@"; then
    check "refuses $description" "accepted" "refused"
  else
    check "refuses $description" "refused" "refused"
  fi
}
refused "PHP lines as numbers" PHP_VERSIONS='[8.3, 8.4]'
refused "a PHP major only" PHP_VERSIONS='["8"]'
refused "an empty PHP list" PHP_VERSIONS='[]'
refused "a PHP list that isn't JSON" PHP_VERSIONS='8.3, 8.4'
refused "canaries as numbers" CANARY_PHP_VERSIONS='[8.7]'
refused "an unknown WordPress version" WORDPRESS_VERSIONS='["latest"]'
refused "an empty WordPress list" WORDPRESS_VERSIONS='[]'
refused "a WordPress package without vendor" WORDPRESS_PACKAGES='["wordpress"]'
refused "a WordPress package that reads as an option" WORDPRESS_PACKAGES='["--prefer-lowest/x"]'
refused "a lowest package that reads as an option" LOWEST_PACKAGES='["-x/y"]'
refused "lowest packages that aren't JSON" LOWEST_PACKAGES='phpunit/phpunit'

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed."
  exit 1
fi
echo "All checks passed."
