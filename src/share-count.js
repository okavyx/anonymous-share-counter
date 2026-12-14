// Anonymous share counter: tells /count.php which page was opened or which
// sticker button was used, and which platform the visitor arrived from, as one
// word from a fixed list. The event body contains no visitor ID or raw URL (docs/TECHNICAL-SPEC.md). Honours Do Not Track and Global Privacy
// Control. Nothing on the site depends on it: any failure is silent.

(() => {
  "use strict";

  const SOURCES = ["x", "facebook", "instagram", "reddit", "whatsapp", "linkedin",
    "bluesky", "threads", "search", "ai", "direct", "site", "other"];

  // Hostname of the page the visitor came from, reduced to a platform name.
  const REFERRERS = [
    ["x", /^(t\.co|x\.com|twitter\.com|mobile\.twitter\.com)$/],
    ["facebook", /(^|\.)(facebook\.com|fb\.com|fb\.me|messenger\.com)$/],
    ["instagram", /(^|\.)instagram\.com$/],
    ["reddit", /(^|\.)(reddit\.com|redd\.it)$/],
    ["whatsapp", /(^|\.)(whatsapp\.com|wa\.me)$/],
    ["linkedin", /(^|\.)(linkedin\.com|lnkd\.in)$/],
    ["bluesky", /(^|\.)bsky\.app$/],
    ["threads", /(^|\.)threads\.(net|com)$/],
    ["ai", /(^|\.)(chatgpt\.com|chat\.openai\.com|perplexity\.ai|claude\.ai|gemini\.google\.com|copilot\.microsoft\.com)$/],
    ["search", /(^|\.)(google\.[a-z.]+|bing\.com|duckduckgo\.com|yahoo\.com|ecosia\.org|search\.brave\.com)$/],
  ];

  function classify(referrerHost, ownHost, fromParam) {
    if (fromParam && SOURCES.includes(fromParam)) return fromParam;
    if (!referrerHost) return "direct";
    if (referrerHost === ownHost) return "site";
    for (const [name, pattern] of REFERRERS) {
      if (pattern.test(referrerHost)) return name;
    }
    return "other";
  }

  const hostOf = (url) => {
    try { return new URL(url).hostname.toLowerCase(); } catch (err) { return ""; }
  };

  const store = {
    get(key) { try { return sessionStorage.getItem(key); } catch (err) { return null; } },
    set(key, value) { try { sessionStorage.setItem(key, value); } catch (err) { /* private mode */ }
    },
  };

  const hook = (window.ShareCount = window.ShareCount || {});
  hook.classify = classify;

  const optedOut = navigator.doNotTrack === "1" || window.doNotTrack === "1"
    || navigator.globalPrivacyControl === true;
  if (optedOut) { hook.send = () => {}; return; }

  // Where the visitor came from. An outside referrer or ?from= wins and is kept
  // for the rest of the visit, so a click on from the first page still counts
  // for the platform that brought them.
  const params = new URLSearchParams(location.search);
  let source = classify(hostOf(document.referrer), location.hostname.toLowerCase(), params.get("from"));
  if (source === "site" || source === "direct") {
    const kept = store.get("share-source");
    if (kept && SOURCES.includes(kept)) source = kept;
  } else {
    store.set("share-source", source);
  }
  hook.source = source;

  const script = document.currentScript;
  const endpoint = (script && script.dataset.endpoint) || "/count.php";

  hook.send = (page, event) => {
    const body = JSON.stringify({ p: page, e: event, s: source });
    try {
      const blob = new Blob([body], { type: "text/plain" });
      if (navigator.sendBeacon && navigator.sendBeacon(endpoint, blob)) return;
      fetch(endpoint, { method: "POST", body, keepalive: true, credentials: "omit" }).catch(() => {});
    } catch (err) { /* counting never breaks the page */ }
  };

  // Count this page once per browser tab session, however often it is reloaded.
  const once = (page, event) => {
    const key = `share-count-${page}-${event}`;
    if (store.get(key)) return;
    store.set(key, "1");
    hook.send(page, event);
  };

  // data-page names the page; data-page-param reads it from the address instead
  // (a reader at /read?episode=3); data-event says what opening it means.
  let page = script && script.dataset.page;
  const event = (script && script.dataset.event) || "view";
  const param = script && script.dataset.pageParam;
  if (param) {
    const value = params.get(param) || "";
    page = /^\d+$/.test(value) ? value.padStart(2, "0") : value;
  }
  if (page && /^[a-z0-9-]{1,32}$/.test(page)) once(page, event);
})();
