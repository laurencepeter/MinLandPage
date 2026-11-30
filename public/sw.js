// Systems Hub service worker.
// Caches only the static app shell (CSS/JS/fonts/logos) for fast, installable loading.
// Never caches personal data: /api, /auth, /icons, /brand and pages always go to the network.
const VERSION = "hub-v1";
const SHELL = [
  "/offline.html",
  "/css/styles.css",
  "/js/theme.js",
  "/js/ui.js",
  "/js/dashboard.js",
  "/js/admin.js",
  "/js/login.js",
  "/assets/logo.svg",
  "/assets/app/icon-192.png",
  "/fonts/atkinson-hyperlegible-latin-400-normal.woff2",
  "/fonts/atkinson-hyperlegible-latin-700-normal.woff2",
];
const STATIC = /^\/(css|js|fonts|assets)\//;

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(VERSION).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== VERSION).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;

  // Pages: always live (auth + permissions), offline fallback only when the network is down.
  if (req.mode === "navigate") {
    event.respondWith(fetch(req).catch(() => caches.match("/offline.html")));
    return;
  }

  // Static assets: serve from cache, refresh in the background.
  if (STATIC.test(url.pathname)) {
    event.respondWith(
      caches.open(VERSION).then(async (cache) => {
        const cached = await cache.match(req);
        const network = fetch(req)
          .then((res) => {
            if (res.ok) cache.put(req, res.clone());
            return res;
          })
          .catch(() => cached);
        return cached || network;
      })
    );
  }
  // Everything else (/api, /icons, /brand, /auth): default network handling, never cached.
});
