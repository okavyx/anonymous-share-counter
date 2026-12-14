# ![Anonymous Share Counter](docs/images/banner.png)

Count visits, share button clicks and downloads on your own PHP site. A monthly JSON file keeps totals by day, page, action and source. For instance, a record of `2026-11-01|about|copy_link|reddit` with a value of 3 means three copy actions attributed to Reddit. It cannot tell you whether anyone sent the link.

## Example report

The command below reads sample data for a 28-day period. The 311 events include 281 page views, 18 link copies and 12 share clicks. One person can trigger several events.

![Sample report showing visits by source, popular pages and button clicks](docs/images/report.png)

## Try it on a test site

Use PHP 8.1 or newer on a supported PHP release. Start with an empty document root and a writable stats directory outside it. No database or external analytics account is required.

1. Create an `assets/js` folder under the document root. Run `scripts/install.sh /path/to/public /path/to/public/assets/js` from this checkout. This replaces any existing files of the same names.
2. Put the following in `public/share-counter.json`, replacing the example origin with your exact HTTPS origin.

```json
{"origins":["https://example.com"],"pages":["about"],"events":["view","copy_link"],"stats_dir":"../stats","timezone":"UTC"}
```

3. Add this to the page and reload in a fresh tab.

```html
<script src="/assets/js/share-count.js" defer data-page="about"></script>
```

4. Check for a view in the current month’s JSON file. After a successful copy action, your button handler can call `window.ShareCount?.send?.("about", "copy_link")`. Read totals with `python3 scripts/sharing-report.py --stats-dir /path/to/stats`.

The script respects Do Not Track and Global Privacy Control. It uses tab storage to avoid duplicate views. Counts are approximate. Existing cookies and request headers can reach your web server, whose access logs are separate. Keep personal data out of page keys.

See [integration](docs/INTEGRATION.md), [limits](docs/TECHNICAL-SPEC.md) and [testing](CONTRIBUTING.md).

## Licence

[MIT](LICENSE).
