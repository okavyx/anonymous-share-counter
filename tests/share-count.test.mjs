import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const source = await readFile(path.join(root, "src/share-count.js"), "utf8");

/** Run share-count.js against a fake page; returns what it sent. */
function load({ referrer = "", search = "", dataset = {}, dnt = "0", gpc = false } = {}) {
  const window = {};
  const sent = [];
  const memory = new Map();
  const store = { getItem: (k) => memory.get(k) ?? null, setItem: (k, v) => memory.set(k, v) };
  const navigator = {
    doNotTrack: dnt, globalPrivacyControl: gpc,
    sendBeacon: (url, blob) => { sent.push({ url, blob }); return true; },
  };
  new Function("window", "document", "navigator", "location", "sessionStorage", "URLSearchParams", "URL", "Blob",
    "fetch", source)(
    window, { referrer, currentScript: { dataset } }, navigator,
    { search, hostname: "example.com" }, store, URLSearchParams, URL, Blob, () => Promise.resolve());
  return { window, sent };
}
const body = async (message) => JSON.parse(await message.blob.text());

test("sources are named from a fixed list, never raw addresses", () => {
  const { classify } = load().window.ShareCount;
  const own = "example.com";
  assert.equal(classify("t.co", own, null), "x");
  assert.equal(classify("l.facebook.com", own, null), "facebook");
  assert.equal(classify("www.google.com.au", own, null), "search");
  assert.equal(classify("chatgpt.com", own, null), "ai");
  assert.equal(classify("www.perplexity.ai", own, null), "ai");
  assert.equal(classify("", own, null), "direct");
  assert.equal(classify("example.com", own, null), "site");
  assert.equal(classify("some-blog.example", own, null), "other");
  assert.equal(classify("", own, "x"), "x", "a ?from= tag names the platform");
  assert.equal(classify("", own, "1.2.3.4"), "direct", "an unknown ?from= is ignored, never passed on");
});

test("a page view is sent once, to the configured endpoint, with only page, event and source", async () => {
  const { sent } = load({ referrer: "https://t.co/abc?secret=1", dataset: { page: "home", endpoint: "/c.php" } });
  assert.equal(sent.length, 1);
  assert.equal(sent[0].url, "/c.php");
  assert.deepEqual(await body(sent[0]), { p: "home", e: "view", s: "x" });
});

test("data-page-param reads the page from the address; data-event names the event", async () => {
  const { sent } = load({ search: "?episode=3", dataset: { pageParam: "episode", event: "read" } });
  assert.deepEqual(await body(sent[0]), { p: "03", e: "read", s: "direct" });
});

test("Do Not Track and Global Privacy Control send nothing", () => {
  assert.equal(load({ dnt: "1", dataset: { page: "home" } }).sent.length, 0);
  assert.equal(load({ gpc: true, dataset: { page: "home" } }).sent.length, 0);
});

test("an unsafe page key is never sent", () => {
  assert.equal(load({ dataset: { page: "Home?x=1" } }).sent.length, 0);
});
