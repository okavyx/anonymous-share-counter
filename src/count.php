<?php
// Anonymous share counter. Stores totals only.
//
// One counter per day, page, event and source, for example
//   2026-11-02|12|view|facebook => 7
// Nothing else is kept: no address, no user agent, no cookie, no identifier of
// any kind, and no raw referrer (share-count.js reduces it to one of a fixed list
// of platform names before it is sent). Every field is checked against an
// allowlist, so a forged request can only add to a real counter, never create a
// new kind of record. See docs/TECHNICAL-SPEC.md.
//
// Configured by share-counter.json beside this file (override the path with the
// SHARE_COUNTER_CONFIG environment variable).

declare(strict_types=1);

header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');

const MAX_BODY = 512;
const EVENTS = ['view', 'read', 'copy_link', 'copy_image', 'share', 'dl_png', 'dl_webp', 'dl_gif'];
const SOURCES = ['x', 'facebook', 'instagram', 'reddit', 'whatsapp', 'linkedin', 'bluesky',
                 'threads', 'search', 'ai', 'direct', 'site', 'other'];

function done(int $status = 204): never
{
    http_response_code($status);
    exit;
}

/** Read a list out of a JSON file the site already serves, e.g. its episode manifest. */
function pagesFromFile(array $source, string $base): array
{
    $data = json_decode((string) @file_get_contents($base . '/' . ltrim((string) ($source['file'] ?? ''), '/')), true);
    foreach (explode('.', (string) ($source['list'] ?? '')) as $part) {
        $data = is_array($data) ? ($data[$part] ?? null) : null;
    }
    $keys = [];
    foreach ((array) $data as $item) {
        $key = (string) ($item[$source['key'] ?? 'key'] ?? '');
        if ($key === '') {
            continue;
        }
        $pad = (int) ($source['pad'] ?? 0);
        if ($pad > 0 && preg_match('/^\d+$/', $key)) {
            $key = str_pad($key, $pad, '0', STR_PAD_LEFT);
        }
        $keys[] = ((string) ($source['prefix'] ?? '')) . $key;
    }
    return $keys;
}

/** Page keys from the names of files under the docroot, e.g. _posts/*.md -> post-<slug>. */
function pagesFromGlob(array $spec, string $base): array
{
    $pattern = (string) ($spec['glob'] ?? '');
    if ($pattern === '' || str_contains($pattern, '..')) {
        return [];
    }
    $keys = [];
    foreach ((array) glob($base . '/' . ltrim($pattern, '/')) as $path) {
        $slug = strtolower(pathinfo($path, PATHINFO_FILENAME));
        if (preg_match('/^[a-z0-9][a-z0-9-]{0,60}$/', $slug)) {
            $keys[] = ((string) ($spec['prefix'] ?? '')) . $slug;
        }
    }
    return $keys;
}

if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    done(405);
}

$config = json_decode((string) @file_get_contents(getenv('SHARE_COUNTER_CONFIG') ?: __DIR__ . '/share-counter.json'), true);
if (!is_array($config) || !is_array($config['origins'] ?? null)) {
    done();
}
// Answer 204 to everything else so a probe cannot tell what was rejected.
if (!in_array($_SERVER['HTTP_ORIGIN'] ?? '', $config['origins'], true)) {
    done();
}
$raw = file_get_contents('php://input', false, null, 0, MAX_BODY + 1);
if ($raw === false || strlen($raw) > MAX_BODY) {
    done();
}
$in = json_decode($raw, true);
if (!is_array($in) || !is_string($in['p'] ?? null) || !is_string($in['e'] ?? null) || !is_string($in['s'] ?? null)) {
    done();
}
[$page, $event, $source] = [$in['p'], $in['e'], $in['s']];

// Allowed pages: the config's list, any lists read from files the site serves,
// and "probe" (the live probe's own key).
$base = rtrim((string) ($config['docroot'] ?? __DIR__), '/');
$pages = array_merge(['probe'], array_map('strval', (array) ($config['pages'] ?? [])));
foreach ((array) ($config['pages_from_files'] ?? []) as $source_spec) {
    $pages = array_merge($pages, pagesFromFile((array) $source_spec, $base));
}
foreach ((array) ($config['pages_from_globs'] ?? []) as $glob_spec) {
    $pages = array_merge($pages, pagesFromGlob((array) $glob_spec, $base));
}
// A site may allow fewer events than the full list (a text site only needs "view").
$events = isset($config['events']) ? array_values(array_intersect(EVENTS, (array) $config['events'])) : EVENTS;
if (!in_array($page, $pages, true) || !in_array($event, $events, true) || !in_array($source, SOURCES, true)) {
    done();
}

$dir = getenv('SHARE_COUNTER_STATS_DIR')
    ?: $base . '/' . ltrim((string) ($config['stats_dir'] ?? '../stats'), '/');
$cap = (int) (getenv('SHARE_COUNTER_CAP') ?: ($config['daily_cap'] ?? 5000));
if (!is_dir($dir) && !@mkdir($dir, 0750, true) && !is_dir($dir)) {
    done();
}
try {
    $zone = new DateTimeZone((string) ($config['timezone'] ?? 'UTC'));
} catch (Exception $e) {
    $zone = new DateTimeZone('UTC');
}
$now = new DateTimeImmutable('now', $zone);
$day = $now->format('Y-m-d');
$file = $dir . '/' . $now->format('Y-m') . '.json';

$handle = @fopen($file, 'c+');
if ($handle === false || !flock($handle, LOCK_EX)) {
    done();
}
$counts = json_decode((string) stream_get_contents($handle), true);
if (!is_array($counts)) {
    $counts = [];
}
// A daily ceiling per page and event: a flood cannot inflate the numbers without
// limit or grow the file, because the set of keys is fixed anyway.
$prefix = "$day|$page|$event|";
$today = 0;
foreach ($counts as $key => $n) {
    if (str_starts_with((string) $key, $prefix)) {
        $today += (int) $n;
    }
}
if ($today < $cap) {
    $key = $prefix . $source;
    $counts[$key] = (int) ($counts[$key] ?? 0) + 1;
    ksort($counts);
    rewind($handle);
    ftruncate($handle, 0);
    fwrite($handle, json_encode($counts, JSON_UNESCAPED_SLASHES));
    fflush($handle);
}
flock($handle, LOCK_UN);
fclose($handle);
done();
