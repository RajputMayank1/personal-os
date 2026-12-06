/* Selfstacker service worker: opens the app with no signal and keeps it fast. */
const VERSION = "v14";
const STATIC = `static-${VERSION}`;
const PAGES = `pages-${VERSION}`;
const WARM = ["/", "/health", "/money", "/history", "/insights", "/habits", "/trackers", "/life", "/food", "/study", "/focus", "/goals", "/learn", "/media", "/travel", "/stuff", "/report", "/more", "/journal", "/family", "/money/budgets", "/money/recurring", "/money/savings", "/money/net-worth"];
const WARM_EVERY_MS = 30 * 60 * 1000;
// A page that hasn't started answering in this long is treated as stuck: open
// the saved copy if there is one. With no saved copy, wait a while longer, then
// show the offline page (it has a "Try again" button) instead of hanging.
// Short, so a weak signal never keeps you staring at a blank screen: the saved
// copy opens, and the app fetches fresh data behind it (see markSaved).
const NAV_SLOW_MS = 2500;
const NAV_GIVE_UP_MS = 25000;
let lastWarm = 0;
const SHELL = ["/offline.html", "/icons/icon-192.png", "/icon.svg", "/manifest.webmanifest"];
// With a privacy PIN on, no copies of your screens are kept (they'd open without the PIN).
const PRIVATE_FLAG = "/__private";
const isPrivate = () => caches.open(STATIC).then((c) => c.match(PRIVATE_FLAG)).then((hit) => !!hit);

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(STATIC).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== STATIC && k !== PAGES).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (url.pathname.startsWith("/auth/") || url.pathname.startsWith("/api/") || url.pathname === "/login") return;

  // Built files never change once published (their names include a hash): cache first.
  if (url.pathname.startsWith("/_next/static/") || url.pathname.startsWith("/icons/") || /\.(?:png|svg|woff2?)$/.test(url.pathname)) {
    event.respondWith(
      caches.match(req).then(
        (hit) =>
          hit ||
          fetch(req).then((res) => {
            if (res.ok) {
              const copy = res.clone();
              caches.open(STATIC).then((c) => c.put(req, copy));
            }
            return res;
          }),
      ),
    );
    return;
  }

  // Full page loads (opening the app). If this phone has today's copy of the
  // screen, it opens instantly and the app fetches fresh data behind it.
  // Otherwise try the network, keep a copy, and fall back to the saved copy
  // or the offline page. A network that never answers counts as no signal.
  if (req.mode === "navigate") {
    event.respondWith(instantPage(event, req, url).then((res) => res || openPage(req, url)));
  }
});

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms, "timeout"));

// When a screen last opened instantly. If the same screen is asked for again
// straight away (a reload because the app was updated), go to the network, so
// an old copy can never keep reloading itself.
const instantAt = new Map();
const INSTANT_AGAIN_MS = 15000;

/** Today's saved copy of this screen, served at once, while the network refreshes it in the background. */
async function instantPage(event, req, url) {
  const key = url.pathname + url.search;
  if (Date.now() - (instantAt.get(key) ?? 0) < INSTANT_AGAIN_MS) return undefined;
  if (await isPrivate()) return undefined;
  const hit = (await caches.match(key)) || (await caches.match(url.pathname));
  if (!hit || !savedToday(hit)) return undefined;
  instantAt.set(key, Date.now());
  // Keep the saved copy up to date for next time (and its files).
  event.waitUntil(
    fetch(req)
      .then((res) => savePage(key, res))
      .catch(() => undefined),
  );
  return markSaved(hit);
}

// Only a copy from today opens instantly: yesterday's would briefly show the wrong day.
function savedToday(res) {
  const at = Date.parse(res.headers.get("date") || "");
  return !Number.isNaN(at) && Date.now() - at < 12 * 3600 * 1000 && new Date(at).toDateString() === new Date().toDateString();
}

/** Saves a page and the built files it uses, so the saved copy still opens after an app update. */
async function savePage(key, res) {
  if (!res.ok || res.redirected || !res.headers.get("content-type")?.includes("text/html")) return;
  if (await isPrivate()) return;
  const html = await res.clone().text();
  await caches.open(PAGES).then((c) => c.put(key, res));
  const files = [...new Set(html.match(/\/_next\/static\/[^"'\s)\\]+\.(?:js|css)/g) || [])];
  const stat = await caches.open(STATIC);
  await Promise.all(
    files.map((f) =>
      stat.match(f).then((have) => have || fetch(f).then((r) => (r.ok ? stat.put(f, r) : undefined)).catch(() => undefined)),
    ),
  );
}

function savedCopy(url) {
  return isPrivate().then((p) =>
    p ? undefined : caches.match(url.pathname + url.search).then((hit) => hit || caches.match(url.pathname)).then((hit) => hit && markSaved(hit)),
  );
}

// Tells the page it's a saved copy (a <meta> tag), so it loads fresh data as soon as it can.
async function markSaved(res) {
  try {
    const html = (await res.text()).replace(
      /<head[^>]*>/i,
      (h) => `${h}<meta name="pos-saved-copy" content="1"><style>[data-boot-splash]{display:none!important}</style>`,
    );
    const headers = new Headers(res.headers);
    headers.delete("content-length");
    return new Response(html, { status: res.status, statusText: res.statusText, headers });
  } catch {
    return res;
  }
}

async function openPage(req, url) {
  const network = fetch(req).then((res) => {
    savePage(url.pathname + url.search, res.clone()).catch(() => undefined);
    return res;
  });
  network.catch(() => undefined); // if a saved copy is served instead, a later failure is fine
  try {
    const first = await Promise.race([network, wait(NAV_SLOW_MS)]);
    if (first !== "timeout") return first;
    const saved = await savedCopy(url);
    if (saved) return saved;
    const second = await Promise.race([network, wait(NAV_GIVE_UP_MS - NAV_SLOW_MS)]);
    if (second !== "timeout") return second;
    return (await caches.match("/offline.html")) || Response.error();
  } catch {
    return (await savedCopy(url)) || (await caches.match("/offline.html")) || Response.error();
  }
}

// Once the app has opened with a connection, quietly save the main screens so
// they also open with no signal. At most every 30 minutes.
self.addEventListener("message", (event) => {
  // The privacy PIN was turned on (or is on): drop saved screens and keep none.
  if (event.data === "private") {
    event.waitUntil(Promise.all([caches.delete(PAGES), caches.open(STATIC).then((c) => c.put(PRIVATE_FLAG, new Response("1")))]));
    return;
  }
  if (event.data === "public") {
    event.waitUntil(caches.open(STATIC).then((c) => c.delete(PRIVATE_FLAG)));
    return;
  }
  if (event.data !== "warm" || Date.now() - lastWarm < WARM_EVERY_MS) return;
  lastWarm = Date.now();
  event.waitUntil(
    isPrivate().then((p) => p || caches.open(PAGES).then(async (cache) => {
      // Two at a time, so saving copies never crowds out the screens you're opening.
      const queue = [...WARM];
      const worker = async () => {
        for (let path = queue.shift(); path; path = queue.shift()) {
          await fetch(path, { credentials: "same-origin", signal: AbortSignal.timeout(20000) })
            .then((res) => savePage(path, res))
            .catch(() => undefined);
        }
      };
      await Promise.all([worker(), worker()]);
    })),
  );
});

// Reminder notifications sent by the server (see /api/cron/reminders).
self.addEventListener("push", (event) => {
  let msg = { title: "Selfstacker", body: "", url: "/" };
  try {
    msg = { ...msg, ...event.data.json() };
  } catch {
    if (event.data) msg.body = event.data.text();
  }
  event.waitUntil(
    self.registration.showNotification(msg.title, {
      body: msg.body,
      tag: msg.tag,
      icon: "/icons/icon-192.png",
      badge: "/icons/icon-192.png",
      data: { url: msg.url },
    }),
  );
});

self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const target = new URL(event.notification.data?.url || "/", self.location.origin);
  if (target.origin !== self.location.origin) return;
  event.waitUntil(
    self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((list) => {
      const open = list.find((c) => new URL(c.url).origin === self.location.origin);
      if (open) return open.navigate(target.href).then((c) => (c || open).focus());
      return self.clients.openWindow(target.href);
    }),
  );
});
