import crypto from "node:crypto";

// Server-side sessions. The cookie holds a random 256-bit token; the DB stores only its SHA-256,
// so a leaked DB file can't be replayed as live sessions.
export function createSessions(db, { ttlMs, secure }) {
  const cookieName = secure ? "__Host-hub_sid" : "hub_sid";
  const hash = (t) => crypto.createHash("sha256").update(t).digest("hex");

  const ins = db.prepare("INSERT INTO sessions (id, data, expires_at) VALUES (?, ?, ?)");
  const sel = db.prepare("SELECT data FROM sessions WHERE id = ? AND expires_at > ?");
  const del = db.prepare("DELETE FROM sessions WHERE id = ?");
  const purge = db.prepare("DELETE FROM sessions WHERE expires_at <= ?");

  setInterval(() => purge.run(Date.now()), 15 * 60_000).unref();

  function readToken(req) {
    const header = req.headers.cookie || "";
    for (const part of header.split(";")) {
      const i = part.indexOf("=");
      if (i > -1 && part.slice(0, i).trim() === cookieName) {
        const v = part.slice(i + 1).trim();
        return /^[A-Za-z0-9_-]{43}$/.test(v) ? v : null;
      }
    }
    return null;
  }

  function setCookie(res, token, maxAgeMs) {
    const attrs = [
      `${cookieName}=${token}`,
      "Path=/",
      "HttpOnly",
      "SameSite=Lax", // Lax so the top-level redirect back from Authentik carries the cookie
      `Max-Age=${Math.floor(maxAgeMs / 1000)}`,
    ];
    if (secure) attrs.push("Secure");
    res.append("Set-Cookie", attrs.join("; "));
  }

  return {
    cookieName,
    get(req) {
      const token = readToken(req);
      if (!token) return null;
      const row = sel.get(hash(token), Date.now());
      return row ? JSON.parse(row.data) : null;
    },
    // Always issues a fresh token (prevents session fixation across the login boundary).
    start(req, res, data, ttl = ttlMs) {
      this.destroy(req, res, { keepCookie: true });
      const token = crypto.randomBytes(32).toString("base64url");
      ins.run(hash(token), JSON.stringify(data), Date.now() + ttl);
      setCookie(res, token, ttl);
    },
    destroy(req, res, { keepCookie = false } = {}) {
      const token = readToken(req);
      if (token) del.run(hash(token));
      if (!keepCookie) setCookie(res, "", 0);
    },
  };
}
