/* Personal OS service worker: opens the app with no signal and keeps it fast. */
const VERSION = "v11";
const STATIC = `static-${VERSION}`;
const PAGES = `pages-${VERSION}`;
const WARM = ["/", "/health", "/money", "/history", "/insights", "/habits", "/trackers", "/life", "/food", "/study", "/focus", "/goals", "/learn", "/media", "/travel", "/stuff", "/report", "/more", "/journal", "/family", "/money/budgets", "/money/recurring", "/money/savings", "/money/net-worth"];
const WARM_EVERY_MS = 30 * 60 * 1000;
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

  // Full page loads: always try the network (fresh data), keep a copy for when
  // there's no signal, and fall back to that copy or the offline page.
  if (req.mode === "navigate") {
    event.respondWith(
      fetch(req)
        .then((res) => {
          if (res.ok && !res.redirected && res.headers.get("content-type")?.includes("text/html")) {
            const copy = res.clone();
            isPrivate().then((p) => p || caches.open(PAGES).then((c) => c.put(url.pathname + url.search, copy)));
          }
          return res;
        })
        .catch(() =>
          isPrivate().then((p) =>
            p
              ? caches.match("/offline.html")
              : caches
                  .match(url.pathname + url.search)
                  .then((hit) => hit || caches.match(url.pathname))
                  .then((hit) => hit || caches.match("/offline.html")),
          ),
        ),
    );
  }
});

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
    isPrivate().then((p) => p || caches.open(PAGES).then((cache) =>
      Promise.all(
        WARM.map((path) =>
          fetch(path, { credentials: "same-origin" })
            .then((res) => (res.ok && !res.redirected ? cache.put(path, res) : undefined))
            .catch(() => undefined),
        ),
      ),
    )),
  );
});

// Reminder notifications sent by the server (see /api/cron/reminders).
self.addEventListener("push", (event) => {
  let msg = { title: "Personal OS", body: "", url: "/" };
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
