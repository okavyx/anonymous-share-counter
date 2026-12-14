#!/usr/bin/env bash
#
# Proves count.php does what the privacy promise says, against real PHP in a
# throwaway container, using example/share-counter.json. Exits non-zero when it
# does not: a valid event is counted, anything forged or oversized is not,
# nothing but day|page|event|source is ever stored, the daily ceiling holds, and
# pages named by a site's own data files are accepted while others are not.
#
#   scripts/probe-count.sh

set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

FAILURES=0
pass() { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1" >&2; FAILURES=$((FAILURES + 1)); }

if ! docker info >/dev/null 2>&1; then
  echo "FAIL  docker is not running; cannot run PHP to verify the counter" >&2
  exit 1
fi

PORT=$((20000 + RANDOM % 20000))
WORK=$(mktemp -d) || exit 1
trap 'rm -rf "$WORK"' EXIT
STATS="$WORK/stats"
DOCROOT="$WORK/public"
mkdir "$STATS" "$DOCROOT" || exit 1
cp src/count.php example/share-counter.json "$DOCROOT/" || exit 1
cp -R example/data example/_posts "$DOCROOT/" || exit 1

CONTAINER=$(docker run -d --rm --user "$(id -u):$(id -g)" -p "127.0.0.1:$PORT:8080" \
  -e SHARE_COUNTER_STATS_DIR=/stats -e SHARE_COUNTER_CAP=3 \
  -v "$DOCROOT:/app:ro" -v "$STATS:/stats" "php:${PHP_VERSION:-8.3}-cli" php -S 0.0.0.0:8080 -t /app) || exit 1
trap 'docker rm -f "$CONTAINER" >/dev/null 2>&1; rm -rf "$WORK"' EXIT
for _ in $(seq 1 30); do
  curl -s -o /dev/null "http://127.0.0.1:$PORT/count.php" && break
  sleep 0.5
done

URL="http://127.0.0.1:$PORT/count.php"
OK_ORIGIN="https://example.com"

post() { # origin body -> status
  curl -s -o /dev/null -w '%{http_code}' -X POST -H "Origin: $1" -H 'Content-Type: text/plain' \
    -H 'User-Agent: probe-agent-12345' -H 'Cookie: sid=secret-cookie-678' --data "$2" "$URL"
}
total() { # sum of all counters, 0 if no file yet
  python3 - "$STATS" <<'PY'
import glob, json, sys
print(sum(sum(json.load(open(f)).values()) for f in glob.glob(sys.argv[1] + "/*.json")))
PY
}

[ "$(curl -s -o /dev/null -w '%{http_code}' "$URL")" = 405 ] && pass "GET is refused (405)" || fail "GET should be 405"

counted() { # label origin body
  local b a code; b=$(total); code=$(post "$2" "$3"); a=$(total)
  [ "$code" = 204 ] && [ "$a" -eq $((b + 1)) ] && pass "$1 is counted" || fail "$1 not counted (status $code, $b -> $a)"
}
rejected() { # label origin body
  local b a; b=$(total); post "$2" "$3" >/dev/null; a=$(total)
  [ "$a" -eq "$b" ] && pass "$1 is not counted" || fail "$1 was counted"
}

counted "a valid event" "$OK_ORIGIN" '{"p":"home","e":"view","s":"facebook"}'
counted "a page named in the config" "$OK_ORIGIN" '{"p":"about","e":"view","s":"x"}'
counted "a page from the site's own data file (padded number)" "$OK_ORIGIN" '{"p":"01","e":"read","s":"direct"}'
counted "a page from the site's own data file (text key)" "$OK_ORIGIN" '{"p":"bonus-1","e":"view","s":"direct"}'
counted "a prefixed page from the second data file" "$OK_ORIGIN" '{"p":"sticker-never-wrong","e":"copy_image","s":"x"}'
counted "the probe's own page" "$OK_ORIGIN" '{"p":"probe","e":"view","s":"direct"}'
counted "a page named by a file under the docroot" "$OK_ORIGIN" '{"p":"post-2026-hello-world","e":"view","s":"ai"}'
rejected "a file name that is not a safe slug" "$OK_ORIGIN" '{"p":"post-bad name!","e":"view","s":"x"}'
rejected "a foreign origin" "https://evil.example" '{"p":"home","e":"view","s":"x"}'
rejected "an unknown page" "$OK_ORIGIN" '{"p":"nope","e":"view","s":"x"}'
rejected "an unpadded number the data file pads" "$OK_ORIGIN" '{"p":"1","e":"view","s":"x"}'
rejected "an event the site config does not allow" "$OK_ORIGIN" '{"p":"home","e":"dl_gif","s":"x"}'
rejected "an unknown event" "$OK_ORIGIN" '{"p":"home","e":"hack","s":"x"}'
rejected "a raw value as the source" "$OK_ORIGIN" '{"p":"home","e":"view","s":"1.2.3.4"}'
rejected "a body that is not JSON" "$OK_ORIGIN" 'not json'
rejected "an oversized body" "$OK_ORIGIN" "{\"p\":\"home\",\"e\":\"view\",\"s\":\"x\",\"pad\":\"$(printf 'a%.0s' $(seq 1 600))\"}"

# Only the four allowed fields may ever be stored, and nothing from the request headers.
if python3 - "$STATS" <<'PY'
import glob, json, re, sys
for f in glob.glob(sys.argv[1] + "/*.json"):
    for key in json.load(open(f)):
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}\|[a-z0-9-]+\|[a-z_]+\|[a-z]+", key):
            sys.exit(1)
text = "".join(open(f).read() for f in glob.glob(sys.argv[1] + "/*"))
sys.exit(1 if any(s in text for s in ("probe-agent", "secret-cookie", "127.0.0.1", "172.")) else 0)
PY
then pass "only day|page|event|source is stored: no address, agent or cookie"; else fail "stored data carries more than the four allowed fields"; fi

# Daily ceiling (set to 3 for this probe): the fourth identical event is dropped.
for _ in 1 2 3 4 5; do post "$OK_ORIGIN" '{"p":"about","e":"share","s":"x"}' >/dev/null; done
n=$(python3 - "$STATS" <<'PY'
import glob, json, sys
print(sum(v for f in glob.glob(sys.argv[1] + "/*.json") for k, v in json.load(open(f)).items() if "|about|share|" in k))
PY
)
[ "$n" -eq 3 ] && pass "the daily ceiling holds (5 sent, 3 kept)" || fail "daily ceiling broken: kept $n of 5"

echo
if [ "$FAILURES" -eq 0 ]; then echo "COUNTER PROBE PASSED"; exit 0; fi
echo "COUNTER PROBE FAILED: $FAILURES check(s)" >&2
exit 1
