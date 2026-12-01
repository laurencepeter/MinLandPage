// Periodic service status checks: is each link reachable, and is it behind Authentik?
// - Never follows redirects and never reads response bodies (no content is fetched or exposed).
// - Only checks URLs that admins entered (http/https), with short timeouts and limited concurrency.

const TIMEOUT_MS = 8000;
const CONCURRENCY = 4;
const DOWN_STATUSES = new Set([502, 503, 504]); // proxy up, service behind it down

export function createStatusChecker({ db, config }) {
  const results = new Map(); // linkId -> result
  const authOrigins = new Set(
    [config.authentikUrl, config.oidc?.issuer, config.mobile?.issuer]
      .filter(Boolean)
      .map((u) => new URL(u).origin)
  );
  let running = null;

  function isAuthentikRedirect(location, base) {
    let target;
    try {
      target = new URL(location, base);
    } catch {
      return false;
    }
    // Authentik's own domain, or the forward-auth outpost path that NPM serves on the app's host.
    return authOrigins.has(target.origin) || target.pathname.startsWith("/outpost.goauthentik.io/");
  }

  async function checkOne(link) {
    const started = Date.now();
    const r = { online: false, httpStatus: null, latencyMs: null, protection: "unknown", error: null, checkedAt: started };
    try {
      const res = await fetch(link.url, {
        method: "GET",
        redirect: "manual",
        signal: AbortSignal.timeout(TIMEOUT_MS),
        headers: { "User-Agent": "SystemsHub-StatusCheck/1.0", Accept: "text/html" },
      });
      res.body?.cancel().catch(() => {});
      r.httpStatus = res.status;
      r.latencyMs = Date.now() - started;
      r.online = !DOWN_STATUSES.has(res.status);
      const loc = res.headers.get("location");
      if (res.status >= 300 && res.status < 400 && loc && isAuthentikRedirect(loc, link.url)) {
        r.protection = "authentik";
      } else if (link.sso_in_app) {
        r.protection = "in-app";
      } else if (res.status >= 200 && res.status < 300) {
        r.protection = "unprotected";
      }
    } catch (err) {
      r.error = err?.name === "TimeoutError" ? "Timed out" : "Unreachable";
      if (link.sso_in_app) r.protection = "in-app";
    }
    r.checkedAt = Date.now();
    results.set(link.id, r);
    return r;
  }

  const listLinks = db.prepare("SELECT id, url, sso_in_app FROM links");
  const oneLink = db.prepare("SELECT id, url, sso_in_app FROM links WHERE id = ?");

  async function checkAll() {
    if (running) return running;
    running = (async () => {
      const queue = [...listLinks.all()];
      const ids = new Set(queue.map((l) => l.id));
      for (const id of results.keys()) if (!ids.has(id)) results.delete(id);
      await Promise.all(
        Array.from({ length: CONCURRENCY }, async () => {
          for (let l = queue.shift(); l; l = queue.shift()) await checkOne(l);
        })
      );
    })().finally(() => {
      running = null;
    });
    return running;
  }

  function checkLink(id) {
    const l = oneLink.get(id);
    if (l) checkOne(l).catch(() => {});
  }

  function start() {
    if (!config.statusIntervalMs) return;
    setTimeout(() => checkAll().catch(() => {}), 1500).unref();
    setInterval(() => checkAll().catch(() => {}), config.statusIntervalMs).unref();
  }

  return {
    start,
    checkAll,
    checkLink,
    forget: (id) => results.delete(id),
    get: (id) => results.get(id) ?? null,
  };
}

/** What every signed-in user may see. */
export function publicStatus(r) {
  if (!r) return null;
  return { online: r.online, protected: r.protection === "authentik" || r.protection === "in-app", checkedAt: r.checkedAt };
}
