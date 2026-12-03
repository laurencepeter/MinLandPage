import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import express from "express";
import { config } from "./config.js";
import { openDb } from "./db.js";
import { createSessions } from "./session.js";
import { createAuth } from "./auth.js";
import { createBearerAuth } from "./bearer.js";
import { createStatusChecker, publicStatus } from "./status.js";
import { createSso, ROOT_MOUNTS } from "./sso.js";
import { HttpError, str, int, httpUrl, groupList, sniffImage } from "./validate.js";

const root = path.dirname(fileURLToPath(import.meta.url));
const staticDir = path.join(root, "static");
const webDir = config.webDir;
const builtinIcons = fs.readdirSync(path.join(staticDir, "icons")).filter((f) => /^[a-z0-9-]+\.svg$/.test(f)).sort();

const db = openDb(config.dataDir);
const sessions = createSessions(db, { ttlMs: config.sessionTtlMs, secure: config.secureCookies });
const auth = createAuth({ config, sessions });
const bearer = createBearerAuth(config);
const statusChecker = createStatusChecker({ db, config });
const sso = config.sso ? createSso({ config, hubCookieName: sessions.cookieName }) : null;

const app = express();
app.disable("x-powered-by");
app.set("trust proxy", "loopback, linklocal, uniquelocal");

// ---------- Security headers ----------
// Flutter web needs: 'wasm-unsafe-eval' (CanvasKit/Skwasm WebAssembly) and inline styles (it positions
// its own DOM). Scripts still load only from our origin — no inline or eval'd JavaScript.
const CSP = [
  "default-src 'none'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "font-src 'self' data:",
  "connect-src 'self'",
  "worker-src 'self' blob:",
  "manifest-src 'self'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
].join("; ");

app.use((req, res, next) => {
  res.set({
    "Content-Security-Policy": CSP,
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cross-Origin-Resource-Policy": "same-origin",
    "X-Robots-Tag": "noindex, nofollow",
  });
  if (config.secureCookies) res.set("Strict-Transport-Security", "max-age=31536000; includeSubDomains");
  next();
});

// ---------- /sso/: relayed Authentik sign-in (before CSRF: Authentik has its own CSRF protection,
// and other apps' servers call its token endpoint without an Origin header) ----------
if (sso && config.sso.prefix === "/") app.use(ROOT_MOUNTS, sso.handler);
else if (sso) app.use("/sso", sso.handler);
else app.use("/sso", (req, res) => res.status(404).type("text").send("Not found"));

const bearerToken = (req) => {
  const h = req.get("authorization");
  return h && /^Bearer\s+/i.test(h) ? h.replace(/^Bearer\s+/i, "").trim() : null;
};

// ---------- CSRF: cookie-authenticated writes must come from our own origin ----------
// Bearer-token requests (mobile app) don't use cookies, so they aren't CSRF-able.
app.use((req, res, next) => {
  if (["GET", "HEAD", "OPTIONS"].includes(req.method) || bearerToken(req)) return next();
  const origin = req.get("origin");
  const site = req.get("sec-fetch-site");
  if (origin === config.origin || (!origin && site === "same-origin")) return next();
  res.status(403).json({ error: "Cross-origin request blocked" });
});

// ---------- Auth helpers ----------
// Web: server-side session cookie. Mobile: Authentik access token (Authorization: Bearer).
async function resolveUser(req) {
  const token = bearerToken(req);
  if (token) return bearer ? bearer.verify(token) : null;
  return sessions.get(req)?.user ?? null;
}

async function requireUser(req, res, next) {
  const user = await resolveUser(req);
  if (!user) return res.status(401).json({ error: "Not signed in" });
  req.user = user;
  next();
}

function requireAdmin(req, res, next) {
  if (req.user?.isAdmin) return next();
  res.status(403).json({ error: "Admin access required" });
}

// ---------- Public routes ----------
app.get("/healthz", (req, res) => res.type("text").send("ok"));

app.use("/hub-static", express.static(staticDir, { index: false, dotfiles: "deny", setHeaders: (res) => res.set("Cache-Control", "public, max-age=86400") }));

app.get("/auth/login", auth.login);
app.get("/auth/callback", auth.callback);
app.post("/auth/logout", auth.logout);

// Lets the mobile app discover its Authentik client without rebuilding when settings change.
app.get("/api/config", (req, res) => {
  res.set("Cache-Control", "no-cache");
  // Setting names only (never values), so the sign-in page can explain what's missing.
  res.json({ mobile: bearer?.publicConfig ?? null, signIn: !!config.oidc, setupIssues: config.setupIssues });
});

app.get("/api/me", requireUser, (req, res) => {
  const { name, email, groups, isAdmin } = req.user;
  res.json({ name, email, groups, isAdmin });
});

const rowToLink = (r) => ({
  id: r.id,
  name: r.name,
  description: r.description,
  url: r.url,
  categoryId: r.category_id,
  icon: r.icon,
  groups: JSON.parse(r.groups),
  sort: r.sort,
  ssoInApp: !!r.sso_in_app,
});

const q = {
  links: db.prepare("SELECT * FROM links ORDER BY sort, name COLLATE NOCASE"),
  link: db.prepare("SELECT * FROM links WHERE id = ?"),
  categories: db.prepare("SELECT id, name, sort FROM categories ORDER BY sort, name COLLATE NOCASE"),
  category: db.prepare("SELECT id FROM categories WHERE id = ?"),
  categoryByName: db.prepare("SELECT id FROM categories WHERE name = ?"),
  icons: db.prepare("SELECT id, name, mime, length(data) AS size FROM icons ORDER BY id DESC"),
  icon: db.prepare("SELECT mime, data FROM icons WHERE id = ?"),
  iconExists: db.prepare("SELECT 1 FROM icons WHERE id = ?"),
};

const getSetting = (key, fallback) => {
  const row = db.prepare("SELECT value FROM settings WHERE key = ?").get(key);
  return row ? JSON.parse(row.value) : fallback;
};
const setSetting = (key, value) =>
  db.prepare("INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value").run(key, JSON.stringify(value));
const settings = () => ({ showLocked: getSetting("showLocked", false) });

// ---------- Branding (public: shown on the login page) ----------
const DEFAULT_BRANDING = { ministryName: "", logo: null, coatOfArms: null, updatedAt: 0 };
const branding = () => ({ ...DEFAULT_BRANDING, ...getSetting("branding", {}) });
const BRAND_SLOTS = { logo: "logo", "coat-of-arms": "coatOfArms" };

app.get("/api/branding", (req, res) => {
  const b = branding();
  res.set("Cache-Control", "no-cache");
  res.json({ ministryName: b.ministryName, logo: !!b.logo, coatOfArms: !!b.coatOfArms, v: b.updatedAt });
});

app.get("/brand/:slot", (req, res) => {
  const key = BRAND_SLOTS[req.params.slot];
  const ref = key && branding()[key];
  const m = ref && /^upload:(\d+)$/.exec(ref);
  const row = m && q.icon.get(Number(m[1]));
  if (!row) return res.status(404).end();
  res.set({
    "Content-Type": row.mime,
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; sandbox",
    "Content-Disposition": "inline",
    "Cache-Control": "public, max-age=300",
  });
  res.send(row.data);
});

app.get("/api/links", requireUser, (req, res) => {
  const mine = new Set(req.user.groups);
  const showLocked = settings().showLocked;
  const links = [];
  for (const l of q.links.all().map(rowToLink)) {
    const allowed = req.user.isAdmin || l.groups.length === 0 || l.groups.some((g) => mine.has(g));
    if (allowed) links.push({ ...l, groups: undefined, ssoInApp: undefined, status: publicStatus(statusChecker.get(l.id)) });
    // Locked entries never include the URL, description or group names — only what's needed to grey them out.
    else if (showLocked) links.push({ id: l.id, name: l.name, categoryId: l.categoryId, icon: l.icon, sort: l.sort, locked: true });
  }
  const used = new Set(links.map((l) => l.categoryId));
  res.json({ categories: q.categories.all().filter((c) => used.has(c.id)), links });
});

app.get("/icons/:id", requireUser, (req, res) => {
  const row = q.icon.get(int(req.params.id, "id", { min: 1 }));
  if (!row) return res.status(404).end();
  res.set({
    "Content-Type": row.mime,
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; sandbox",
    "Content-Disposition": "inline",
    "Cache-Control": "private, max-age=86400",
  });
  res.send(row.data);
});

// ---------- Admin API ----------
const admin = express.Router();
admin.use(requireUser, requireAdmin);

admin.get("/data", (req, res) => {
  res.json({
    links: q.links.all().map((r) => ({ ...rowToLink(r), status: statusChecker.get(r.id) })),
    categories: q.categories.all(),
    icons: q.icons.all(),
    builtinIcons,
    adminGroup: config.adminGroup,
    settings: settings(),
    branding: branding(),
  });
});

admin.put("/branding", express.json({ limit: "4kb" }), (req, res) => {
  const body = req.body ?? {};
  const upload = (v, field) => {
    if (v == null || v === "") return null;
    const m = typeof v === "string" && /^upload:(\d+)$/.exec(v);
    if (!m || !q.iconExists.get(Number(m[1]))) throw new HttpError(400, `${field}: image not found`);
    return v;
  };
  const next = {
    ministryName: str(body.ministryName, "Ministry name", { max: 120 }),
    logo: upload(body.logo, "Ministry logo"),
    coatOfArms: upload(body.coatOfArms, "Coat of arms"),
    updatedAt: Date.now(),
  };
  setSetting("branding", next);
  res.json(next);
});

admin.post("/status/check", async (req, res) => {
  await statusChecker.checkAll();
  res.json({ checkedAt: Date.now() });
});

admin.put("/settings", express.json({ limit: "4kb" }), (req, res) => {
  if (typeof req.body?.showLocked !== "boolean") throw new HttpError(400, "showLocked must be true or false");
  setSetting("showLocked", req.body.showLocked);
  res.json(settings());
});

function resolveIcon(v) {
  if (v == null || v === "") return null;
  if (typeof v !== "string") throw new HttpError(400, "Invalid icon");
  if (builtinIcons.includes(v)) return v;
  const m = /^upload:(\d+)$/.exec(v);
  if (m && q.iconExists.get(Number(m[1]))) return v;
  throw new HttpError(400, "Icon not found");
}

function resolveCategory(body) {
  if (body.newCategory != null && String(body.newCategory).trim()) {
    const name = str(body.newCategory, "Category", { min: 1, max: 60 });
    const existing = q.categoryByName.get(name);
    if (existing) return existing.id;
    const max = db.prepare("SELECT COALESCE(MAX(sort), 0) AS m FROM categories").get().m;
    return db.prepare("INSERT INTO categories (name, sort) VALUES (?, ?)").run(name, max + 10).lastInsertRowid;
  }
  const id = int(body.categoryId, "Category", { min: 1, fallback: 0 });
  if (!id || !q.category.get(id)) throw new HttpError(400, "Choose a category");
  return id;
}

function linkFields(body) {
  return {
    name: str(body.name, "Name", { min: 1, max: 80 }),
    description: str(body.description, "Description", { max: 160 }),
    url: httpUrl(body.url),
    icon: resolveIcon(body.icon),
    groups: JSON.stringify(groupList(body.groups)),
    sort: int(body.sort, "Sort order"),
    ssoInApp: body.ssoInApp === true ? 1 : 0,
  };
}

admin.post("/links", express.json({ limit: "16kb" }), (req, res) => {
  const id = db.transaction(() => {
    const f = linkFields(req.body ?? {});
    const categoryId = resolveCategory(req.body ?? {});
    return db
      .prepare("INSERT INTO links (name, description, url, category_id, icon, groups, sort, sso_in_app, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)")
      .run(f.name, f.description, f.url, categoryId, f.icon, f.groups, f.sort, f.ssoInApp, Date.now()).lastInsertRowid;
  })();
  statusChecker.checkLink(id);
  res.status(201).json(rowToLink(q.link.get(id)));
});

admin.put("/links/:id", express.json({ limit: "16kb" }), (req, res) => {
  const id = int(req.params.id, "id", { min: 1 });
  if (!q.link.get(id)) throw new HttpError(404, "Link not found");
  db.transaction(() => {
    const f = linkFields(req.body ?? {});
    const categoryId = resolveCategory(req.body ?? {});
    db.prepare("UPDATE links SET name=?, description=?, url=?, category_id=?, icon=?, groups=?, sort=?, sso_in_app=?, updated_at=? WHERE id=?")
      .run(f.name, f.description, f.url, categoryId, f.icon, f.groups, f.sort, f.ssoInApp, Date.now(), id);
  })();
  statusChecker.checkLink(id);
  res.json(rowToLink(q.link.get(id)));
});

admin.delete("/links/:id", (req, res) => {
  const linkId = int(req.params.id, "id", { min: 1 });
  const info = db.prepare("DELETE FROM links WHERE id = ?").run(linkId);
  if (!info.changes) throw new HttpError(404, "Link not found");
  statusChecker.forget(linkId);
  res.status(204).end();
});

admin.post("/categories", express.json({ limit: "4kb" }), (req, res) => {
  const name = str(req.body?.name, "Category", { min: 1, max: 60 });
  if (q.categoryByName.get(name)) throw new HttpError(409, "Category already exists");
  const max = db.prepare("SELECT COALESCE(MAX(sort), 0) AS m FROM categories").get().m;
  const sort = int(req.body?.sort, "Sort order", { fallback: max + 10 });
  const id = db.prepare("INSERT INTO categories (name, sort) VALUES (?, ?)").run(name, sort).lastInsertRowid;
  res.status(201).json({ id, name, sort });
});

admin.put("/categories/:id", express.json({ limit: "4kb" }), (req, res) => {
  const id = int(req.params.id, "id", { min: 1 });
  const name = str(req.body?.name, "Category", { min: 1, max: 60 });
  const clash = q.categoryByName.get(name);
  if (clash && clash.id !== id) throw new HttpError(409, "Category already exists");
  const info = db.prepare("UPDATE categories SET name = ?, sort = ? WHERE id = ?").run(name, int(req.body?.sort, "Sort order"), id);
  if (!info.changes) throw new HttpError(404, "Category not found");
  res.json({ id, name });
});

admin.delete("/categories/:id", (req, res) => {
  const id = int(req.params.id, "id", { min: 1 });
  const n = db.prepare("SELECT COUNT(*) AS n FROM links WHERE category_id = ?").get(id).n;
  if (n) throw new HttpError(409, `Category still has ${n} link${n === 1 ? "" : "s"} — move or delete them first`);
  const info = db.prepare("DELETE FROM categories WHERE id = ?").run(id);
  if (!info.changes) throw new HttpError(404, "Category not found");
  res.status(204).end();
});

admin.post("/icons", express.raw({ type: () => true, limit: "1mb" }), (req, res) => {
  const mime = sniffImage(req.body);
  if (mime === "unsafe-svg") throw new HttpError(400, "SVG contains scripts or event handlers — not allowed");
  if (!mime) throw new HttpError(400, "Upload a PNG, JPEG, WebP, ICO or SVG image");
  const name = str(String(req.query.name ?? "icon"), "Icon name", { max: 120 }).replace(/[^\w .-]/g, "") || "icon";
  const id = db.prepare("INSERT INTO icons (name, mime, data, created_at) VALUES (?, ?, ?, ?)").run(name, mime, req.body, Date.now()).lastInsertRowid;
  res.status(201).json({ id, name, mime, size: req.body.length });
});

admin.delete("/icons/:id", (req, res) => {
  const id = int(req.params.id, "id", { min: 1 });
  const n = db.prepare("SELECT COUNT(*) AS n FROM links WHERE icon = ?").get(`upload:${id}`).n;
  if (n) throw new HttpError(409, `Icon is used by ${n} link${n === 1 ? "" : "s"}`);
  const b = branding();
  if (b.logo === `upload:${id}` || b.coatOfArms === `upload:${id}`) throw new HttpError(409, "Image is used in Branding — replace it there first");
  const info = db.prepare("DELETE FROM icons WHERE id = ?").run(id);
  if (!info.changes) throw new HttpError(404, "Icon not found");
  res.status(204).end();
});

app.use("/api/admin", admin);

// ---------- Flutter web app ----------
const NO_CACHE = new Set(["index.html", "flutter_bootstrap.js", "flutter_service_worker.js", "version.json", "manifest.json"]);
app.use(
  express.static(webDir, {
    index: false,
    dotfiles: "deny",
    setHeaders: (res, file) => res.set("Cache-Control", NO_CACHE.has(path.basename(file)) ? "no-cache" : "public, max-age=3600"),
  })
);
// Client-side routes all load the app shell.
app.get(["/", "/login", "/admin"], (req, res) => {
  const index = path.join(webDir, "index.html");
  if (!fs.existsSync(index)) return res.status(503).type("text").send("Web app not built. Run: cd app && flutter build web");
  res.set("Cache-Control", "no-cache");
  res.sendFile(index);
});

// ---------- Errors ----------
app.use((req, res) => res.status(404).json({ error: "Not found" }));
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  const status = err.status || err.statusCode || 500;
  if (status >= 500) console.error(err);
  const message = status >= 500 ? "Server error" : err.type === "entity.too.large" ? "Upload too large (max 1 MB)" : err.message;
  res.status(status).json({ error: message });
});

if (config.setupIssues.length) {
  console.warn(`WARNING: sign-in disabled — ${config.setupIssues.join("; ")}. Set them in Coolify → Environment Variables and redeploy.`);
}

statusChecker.start();

const webIndex = path.join(webDir, "index.html");
console.log(fs.existsSync(webIndex) && fs.existsSync(path.join(webDir, "main.dart.js"))
  ? `Web app: found (${webDir})`
  : `WARNING: Web app files missing in ${webDir} — the page will not load. Rebuild the image.`);

const server = app.listen(config.port, () => {
  const where = config.setupMode ? "SETUP MODE (no public URL yet)" : `public URL ${config.publicUrl.href} (from ${config.publicUrlSource ?? "default"})`;
  console.log(`RDLG Apps listening on :${config.port} — ${where}${bearer ? " — mobile tokens enabled" : ""}`);
  if (sso) {
    const at = config.sso.prefix === "/" ? `${config.publicUrl.origin}/{${ROOT_MOUNTS.map((m) => m.slice(1)).join(",")}}/…` : new URL("/sso/", config.publicUrl).href;
    console.log(`Sign-in relay: ${at} -> ${config.sso.internal.origin} (Authentik stays internal)`);
  }
});
server.on("upgrade", (req, socket, head) => {
  if (!sso || !sso.upgrade(req, socket, head)) socket.destroy();
});
