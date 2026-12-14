#!/usr/bin/env bash
# The repo's one probe: JS tests, then the PHP endpoint on 8.1 and 8.3.
# Exits non-zero when anything is broken.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT
python3 tests/report.py || exit 1
FAIL=0
node --test tests/share-count.test.mjs >"$work/js" 2>&1 && echo "ok    page script tests" || { echo "FAIL  page script tests" >&2; tail -20 "$work/js" >&2; FAIL=1; }
rm -f "$work/js"
for v in 8.1 8.3; do
  if PHP_VERSION=$v ./scripts/probe-count.sh >"$work/php" 2>&1; then
    echo "ok    endpoint on PHP $v ($(grep -c '^ok' "$work/php") checks)"
  else
    echo "FAIL  endpoint on PHP $v" >&2; grep '^FAIL' "$work/php" >&2; FAIL=1
  fi
done
rm -f "$work/php"
[ "$FAIL" -eq 0 ] && echo "ALL CHECKS PASSED" || { echo "CHECKS FAILED" >&2; exit 1; }
