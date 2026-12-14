# Technical spec

## Record

A counter file per month, `YYYY-MM.json`, one JSON object: `"YYYY-MM-DD|page|event|source": n`.
Nothing else is written. `source` is one of `x facebook instagram reddit whatsapp linkedin bluesky
threads search ai direct site other`; `ai` means a chatbot or AI search (chatgpt.com, perplexity.ai,
claude.ai, gemini.google.com, copilot.microsoft.com).

## Browser (`src/share-count.js`)

1. Stops if `navigator.doNotTrack` is `1` or `navigator.globalPrivacyControl` is true.
2. Source: `?from=<name>` if it is on the list; else the referrer's hostname mapped to a name; the
   site's own hostname gives `site`, no referrer gives `direct`, anything else `other`. An outside
   source is kept in `sessionStorage` so later pages of the same visit keep it. The event body contains no referrer URL.
3. Sends `{"p":page,"e":event,"s":source}` as `text/plain` by `sendBeacon` (fallback `fetch keepalive`,
   credentials omitted on fetch only). Sends the page view once per tab session.

## Server (`src/count.php`, PHP 8.1+)

Accepts only: POST; `Origin` in `config.origins`; body at most 512 bytes; JSON with string `p`, `e`,
`s`; `p` in the allowed pages, `e` in the allowed events, `s` in the sources. Invalid event data gets `204`
(so nothing can be probed). Then, under an exclusive file lock, adds one to the counter unless that
page and event already reached `daily_cap` today. Day boundaries use `config.timezone`. The stats folder
is created `0750` on first use. No request header other than `Origin` is read, and nothing is logged.

## Guarantees and limits

- Cannot create a new kind of record: keys are built only from allowlisted values.
- A forged request can add to a real counter (capped per page and event per day); it cannot read
  anything or write elsewhere.
- Cannot see shares inside platforms, only arrivals from them and our own button use. Apps that hide
  the referrer read as `direct`.
- The host's own web-server logs record connections as for any site; nothing here reads or keeps them.

## Verification

`scripts/check.sh`: `tests/share-count.test.mjs` (source mapping, privacy opt-out, endpoint and page
keys) and `scripts/probe-count.sh` on PHP 8.1 and 8.3 (valid events counted; foreign origin, unknown
page, unsafe file name, disallowed event, raw source, bad JSON and oversize all rejected; only four
fields stored, never address, agent or cookie; cap holds).
