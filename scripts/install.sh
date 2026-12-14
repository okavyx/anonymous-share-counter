#!/usr/bin/env bash
#
# Copy the counter into a site, or check that a site's copy has not drifted.
#
#   scripts/install.sh DOCROOT JS_DIR          copy count.php and share-count.js
#   scripts/install.sh --check DOCROOT JS_DIR  exit non-zero if either differs from this release
#
# The site keeps its own share-counter.json (see example/). Never edit the copied
# files in the site: change them here and release again, so every site stays identical.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
check=0; [ "${1:-}" = "--check" ] && { check=1; shift; }
docroot="${1:?DOCROOT}"; jsdir="${2:?JS_DIR}"
if [ "$check" -eq 1 ]; then
  cmp -s "$here/src/count.php" "$docroot/count.php" && cmp -s "$here/src/share-count.js" "$jsdir/share-count.js" \
    && echo "share-counter $(cat "$here/VERSION"): in step" \
    || { echo "share-counter: the site's copy differs from release $(cat "$here/VERSION")" >&2; exit 1; }
else
  install -m 644 "$here/src/count.php" "$docroot/count.php"
  install -m 644 "$here/src/share-count.js" "$jsdir/share-count.js"
  echo "installed share-counter $(cat "$here/VERSION") into $docroot and $jsdir"
fi
