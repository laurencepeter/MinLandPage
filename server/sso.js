// /sso/ — relays Authentik's sign-in screens through RDLG Apps so Authentik is never exposed directly.
//
//   Browser ──► https://rdlgapps.gov.tt/sso/...  ──► RDLG Apps ──► http://<authentik-internal>:9000/sso/...
//
// Authentik must be configured to serve under /sso/ (AUTHENTIK_WEB__PATH=/sso/) and to trust this VM's
// X-Forwarded-* headers. Only the paths needed to sign in, sign out and complete MFA are allowed through;
// the admin console, user portal and the rest of the API are blocked here.

import http from "node:http";
import https from "node:https";
import { Readable } from "node:stream";

export const SSO_PREFIX = "/sso/";
// In root mode these top-level paths belong to Authentik and are relayed (everything else is RDLG Apps).
export const ROOT_MOUNTS = ["/if", "/flows", "/api/v3", "/application", "/static", "/media"];

// Paths relative to /sso/ (query string excluded) that may be relayed.
const ALLOWED = [
  /^if\/flow\/[\w-]+\/?$/, //                      flow pages: login, MFA, logout, consent
  /^flows\/-\/(default|configure)\/[\w-]+\/?$/, // Authentik's "default flow" redirects
  /^api\/v3\/flows\/executor\/[\w-]+\/?$/, //      the flow engine the login page talks to
  /^api\/v3\/root\/config\/?$/, //                 UI configuration
  /^api\/v3\/core\/brands\/current\/?$/, //        branding (title, logo) for the login page
  /^application\/o\/[\w./-]*$/, //                 OIDC: discovery, authorize, token, userinfo, end-session, JWKS
  /^static\/[\w./@~+-]+$/, //                      UI assets
  /^media\/[\w./@~+-]+$/, //                       uploaded brand logos / icons
];
const WS_ALLOWED = [/^ws\/client\/?$/];

// Sent back to the hub instead of being relayed (Authentik's own portal/admin UI).
const TO_HUB = [/^$/, /^if\/user\//, /^if\/admin\//];

const HOP = new Set([
  "connection", "keep-alive", "proxy-authenticate", "proxy-authorization", "proxy-connection",
  "te", "trailer", "trailers", "transfer-encoding", "upgrade", "host",
]);

const RATE_WINDOW_MS = 60_000;
const RATE_MAX = 40; // login-engine POSTs per IP per minute (Authentik adds its own reputation checks)

export function createSso({ config, hubCookieName }) {
  const internal = config.sso.internal; // URL, e.g. http://10.0.0.5:9000
  const publicUrl = config.publicUrl;
  const transport = internal.protocol === "https:" ? https : http;
  const extra = config.sso.allowExtra; // optional RegExp from SSO_ALLOW_EXTRA
  const blockedLogged = new Set();
  const hits = new Map(); // ip -> { n, reset }

  const prefix = config.sso.prefix; // "/sso/" or "/"
  const relPath = (rawUrl) => {
    const pathname = rawUrl.split("?")[0];
    if (prefix === "/") return pathname.startsWith("/") ? pathname.slice(1) : null;
    return pathname.startsWith(SSO_PREFIX) ? pathname.slice(SSO_PREFIX.length) : pathname === "/sso" ? "" : null;
  };
  // Reject traversal / encoded separators before matching (paths are matched raw, never decoded).
  const unsafe = (rel) => /(^|\/)\.\.?(\/|$)|%2e|%2f|%5c|\\|\/\//i.test(rel);
  const allowed = (rel, list) => list.some((re) => re.test(rel)) || (extra ? extra.test(rel) : false);

  function rateLimited(req) {
    if (req.method !== "POST") return false;
    const ip = req.ip || req.socket.remoteAddress || "?";
    const now = Date.now();
    const h = hits.get(ip);
    if (!h || h.reset < now) {
      hits.set(ip, { n: 1, reset: now + RATE_WINDOW_MS });
      if (hits.size > 10_000) hits.clear();
      return false;
    }
    return ++h.n > RATE_MAX;
  }

  function upstreamHeaders(req) {
    const out = {};
    for (const [k, v] of Object.entries(req.headers)) {
      if (HOP.has(k)) continue;
      if (k === "cookie") {
        // Never hand the hub's own session token to Authentik.
        const kept = String(v).split(";").map((c) => c.trim()).filter((c) => c && !c.startsWith(`${hubCookieName}=`));
        if (kept.length) out.cookie = kept.join("; ");
        continue;
      }
      out[k] = v;
    }
    const client = req.ip || req.socket.remoteAddress || "";
    out.host = publicUrl.host;
    out["x-forwarded-host"] = publicUrl.host;
    out["x-forwarded-proto"] = publicUrl.protocol.replace(":", "");
    out["x-forwarded-for"] = client;
    out["x-real-ip"] = client;
    return out;
  }

  // Absolute redirects to the internal address are rewritten to the public one.
  const publicLocation = (loc) => {
    if (!loc) return loc;
    try {
      const u = new URL(loc, publicUrl);
      if (u.origin === internal.origin) return new URL(u.pathname + u.search + u.hash, publicUrl).href;
    } catch { /* leave as is */ }
    return loc;
  };

  function handler(req, res) {
    const rel = relPath(req.originalUrl);
    if (rel === null) return res.status(404).end();
    if (unsafe(rel)) return res.status(400).type("text").send("Bad request");
    if (TO_HUB.some((re) => re.test(rel))) return res.redirect(303, "/");
    if (!["GET", "HEAD", "POST", "OPTIONS"].includes(req.method) || !allowed(rel, ALLOWED)) {
      if (!blockedLogged.has(rel) && blockedLogged.size < 500) {
        blockedLogged.add(rel);
        console.warn(`SSO relay blocked: ${req.method} ${prefix}${rel}  (add to SSO_ALLOW_EXTRA only if sign-in needs it)`);
      }
      return res.status(404).type("text").send("Not found");
    }
    if (rel.startsWith("api/v3/flows/executor/") && rateLimited(req)) {
      res.set("Retry-After", "60");
      return res.status(429).json({ error: "Too many sign-in attempts. Wait a minute and try again." });
    }

    const up = transport.request(
      {
        protocol: internal.protocol,
        hostname: internal.hostname,
        port: internal.port || (internal.protocol === "https:" ? 443 : 80),
        method: req.method,
        path: req.originalUrl, // same path on Authentik (with /sso/ in prefix mode)
        headers: upstreamHeaders(req),
        timeout: 30_000,
      },
      (upRes) => {
        // Authentik's pages carry their own headers; drop the hub's app CSP for these responses.
        res.removeHeader("Content-Security-Policy");
        res.status(upRes.statusCode || 502);
        for (const [k, v] of Object.entries(upRes.headers)) {
          if (HOP.has(k)) continue;
          res.setHeader(k, k === "location" ? publicLocation(v) : v);
        }
        upRes.pipe(res);
      }
    );
    up.on("timeout", () => up.destroy(new Error("timeout")));
    up.on("error", (err) => {
      console.warn("SSO relay: Authentik unreachable:", err.code || err.message);
      if (!res.headersSent) res.status(502).type("text").send("Sign-in service is unavailable. Please try again shortly.");
      else res.destroy();
    });
    req.pipe(up);
  }

  // WebSocket relay (Authentik's live-update channel), same allow-list rules.
  function upgrade(req, socket, head) {
    const rel = relPath(req.url || "");
    if (rel === null || (prefix === "/" && !rel.startsWith("ws/"))) return false; // not ours
    if (unsafe(rel) || !WS_ALLOWED.some((re) => re.test(rel))) {
      socket.destroy();
      return true;
    }
    const headers = upstreamHeaders(req);
    headers.connection = "Upgrade";
    headers.upgrade = req.headers.upgrade;
    const up = transport.request({
      protocol: internal.protocol, hostname: internal.hostname, port: internal.port || 80,
      method: "GET", path: req.url, headers,
    });
    up.on("upgrade", (upRes, upSocket, upHead) => {
      const lines = [`HTTP/1.1 ${upRes.statusCode} ${upRes.statusMessage}`];
      for (const [k, v] of Object.entries(upRes.headers)) lines.push(`${k}: ${v}`);
      socket.write(lines.join("\r\n") + "\r\n\r\n");
      if (upHead?.length) socket.write(upHead);
      if (head?.length) upSocket.write(head);
      upSocket.pipe(socket).pipe(upSocket);
      upSocket.on("error", () => socket.destroy());
      socket.on("error", () => upSocket.destroy());
    });
    up.on("response", () => socket.destroy());
    up.on("error", () => socket.destroy());
    up.end();
    return true;
  }

  return { handler, upgrade };
}

/**
 * fetch() for the hub's own server-to-server OIDC calls (discovery, token, userinfo, JWKS).
 * Requests to https://<public>/sso/... go straight to the internal Authentik with the public Host,
 * so issuer URLs match without looping out through the proxy. Anything else uses normal fetch.
 */
export function createInternalFetch(config) {
  if (!config.sso) return undefined;
  const internal = config.sso.internal;
  const origin = config.publicUrl.origin;
  const prefix = config.sso.prefix;
  const transport = internal.protocol === "https:" ? https : http;
  // Which public URLs are Authentik's: everything under /sso/ in prefix mode, OIDC endpoints in root mode.
  const isAuthentik = (u) =>
    u.origin === origin && (prefix === "/" ? u.pathname.startsWith("/application/o/") : u.pathname.startsWith(SSO_PREFIX));

  return async function internalFetch(input, init = {}) {
    const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
    const parsed = new URL(url);
    if (!isAuthentik(parsed)) return fetch(input, init);
    const target = new URL(parsed.pathname + parsed.search, internal.origin);

    const headers = Object.fromEntries(new Headers(init.headers || {}).entries());
    headers.host = config.publicUrl.host;
    headers["x-forwarded-host"] = config.publicUrl.host;
    headers["x-forwarded-proto"] = config.publicUrl.protocol.replace(":", "");
    let body = init.body;
    if (body instanceof URLSearchParams) body = body.toString();
    if (body instanceof ArrayBuffer) body = Buffer.from(body);
    if (body != null && typeof body !== "string" && !Buffer.isBuffer(body) && !(body instanceof Uint8Array)) {
      body = Buffer.from(await new Response(body).arrayBuffer());
    }

    return new Promise((resolve, reject) => {
      const req = transport.request(
        { protocol: target.protocol, hostname: target.hostname, port: target.port, method: init.method || "GET", path: target.pathname + target.search, headers, timeout: 15_000 },
        (res) => {
          const h = new Headers();
          for (const [k, v] of Object.entries(res.headers)) {
            if (Array.isArray(v)) v.forEach((x) => h.append(k, x));
            else if (v != null) h.set(k, String(v));
          }
          const status = res.statusCode || 502;
          const noBody = status === 204 || status === 304 || (init.method || "GET") === "HEAD";
          resolve(new Response(noBody ? null : Readable.toWeb(res), { status, statusText: res.statusMessage, headers: h }));
        }
      );
      req.on("timeout", () => req.destroy(new Error("Authentik request timed out")));
      req.on("error", reject);
      init.signal?.addEventListener?.("abort", () => req.destroy(new Error("aborted")));
      if (body != null) req.write(body);
      req.end();
    });
  };
}
