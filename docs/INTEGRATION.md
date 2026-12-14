# Adding the counter to a site

## 1. Install the two files

```bash
scripts/install.sh /path/to/docroot /path/to/docroot/assets/js
```

Commit the copies in the site's repo, and have the site's probe run
`scripts/install.sh --check ...` so a hand-edited copy is caught. Never edit the copies in the site:
change them here, bump `VERSION`, release, reinstall.

## 2. Write the site's config

`share-counter.json` beside `count.php` (copy `example/share-counter.json`). It holds no secrets.

| Key | Meaning |
|---|---|
| `origins` | The site's own origins; requests from anywhere else are ignored. Include `www` and any alias domains. |
| `pages` | Fixed page keys, e.g. `home`, `about`. Lowercase letters, digits, hyphens. |
| `pages_from_files` | Page keys read from a JSON file the site already serves: `{file, list, key, pad?, prefix?}`. |
| `pages_from_globs` | Page keys from file names under the docroot: `{glob, prefix?}`, e.g. `_posts/*.md` with prefix `post-`. Unsafe names are skipped. |
| `events` | Optional subset of events to accept (default all: `view read copy_link copy_image share dl_png dl_webp dl_gif`). A text site wants `["view"]`. |
| `stats_dir` | Where totals are kept, relative to the docroot. **Outside the docroot** (`../stats`). |
| `daily_cap` | Most events one page and event can add in a day (default 5000). |
| `timezone` | PHP timezone name that decides what "a day" is, e.g. `Australia/Perth`, `Australia/Adelaide`. |

`probe` is always an allowed page: the site's live probe sends it.

## 3. Add the script to each page

```html
<script src="/assets/js/share-count.js" defer data-page="about"></script>
```

- `data-page` names the page (the key must be allowed by the config).
- `data-page-param="episode"` reads the key from `?episode=3` instead; `data-event="read"` says what
  opening it means (default `view`).
- `data-endpoint` if `count.php` is not at `/count.php`.
- Buttons call `window.ShareCount.send("page-key", "copy_link")`.

CSP: the script and the beacon are same-origin, so `script-src 'self'` and `connect-src 'self'` suffice.

## 4. Say so on the privacy page

Describe the events you collect, how long you retain totals and any separate web server logs.
The browser script uses session storage for the source category and counted pages. It respects
Do Not Track and Global Privacy Control. Keep page keys free of personal information.

## 5. Probe it

In the site's probe: `./probe.sh`-style check that `GET /count.php` is `405` on the live host (it runs
as PHP, not served as text) and that a POST from the site's origin with page `probe` returns `204`.
Prove the probe can fail once.

## Reading the numbers

Run on the host or copy monthly JSON files to a local folder. Dates use the reporting computer’s clock.

```bash
python3 scripts/sharing-report.py --stats-dir ./stats --days 28
```

Tagged links supply a source label even where an app hides the referrer:
`https://site.example/page?from=x` (`x facebook instagram reddit whatsapp linkedin bluesky threads
search ai direct site other`).

## Operating it

- **Reset:** delete a month's file in the stats folder.
- **Host move:** copy the stats folder; nothing else is stateful.
- **A site stops counting:** check `GET /count.php` is 405, the stats folder is writable by PHP, and
  the page's `data-page` key is in the config.
