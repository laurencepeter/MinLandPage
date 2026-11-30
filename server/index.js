import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import express from "express";
import { config } from "./config.js";
import { openDb } from "./db.js";
import { createSessions } from "./session.js";
import { createAuth } from "./auth.js";
import { HttpError, str, int, httpUrl, groupList, sniffImage } from "./validate.js";

const root = path.dirname(fileURLToPath(import.meta.url));
const publicDir = path.join(root, "..", "public");
const builtinIcons = fs.readdirSync(path.join(publicDir, "assets", "icons")).filter((f) => /^[a-z0-9-]+\.svg$/.test(f)).sort();

const db = openDb(config.dataDir);
const sessions = createSessions(db, { ttlMs: config.sessionTtlMs, secure: config.secureCookies });
const auth = createAuth({ config, sessions });

const app = express();
app.disable("x-powered-by");
app.set("trust proxy", "loopback, linklocal, uniquelocal"); // Coolify/Traefik on the Docker network

// ---------- Security headers ----------
const CSP = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self'",
  "img-src 'self'",
  "font-src 'self'",
  "manifest-src 'self'",
  "worker-src 'self'",
  "connect-src 'self'",
  "base-uri 'none'",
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

// ---------- CSRF: state-changing requests must come from our own origin ----------
app.use((req, res, next) => {
  if (["GET", "HEAD", "OPTIONS"].includes(req.method)) return next();
  const origin = req.get("origin");
  const site = req.get("sec-fetch-site");
  if (origin === config.origin || (!origin && site === "same-origin")) return next();
  res.status(403).json({ error: "Cross-origin request blocked" });
});

// ---------- Auth helpers ----------
const currentUser = (req) => sessions.get(req)?.user ?? null;

function requireUser(req, res, next) {
  const user = currentUser(req);
  if (user) return (req.user = user), next();
  if (req.originalUrl.startsWith("/api/") || req.originalUrl.startsWith("/icons/")) return res.status(401).json({ error: "Not signed in" });
  res.redirect(303, `/login?returnTo=${encodeURIComponent(req.originalUrl)}`);
}

function requireAdmin(req, res, next) {
  if (req.user?.isAdmin) return next();
  if (req.originalUrl.startsWith("/api/")) return res.status(403).json({ error: "Admin access required" });
  res.redirect(303, "/?denied=admin");
}

const page = (name) => (req, res) => {
  res.set("Cache-Control", "no-store");
  res.sendFile(path.join(publicDir, name));
};

// ---------- Public routes ----------
app.get("/healthz", (req, res) => res.type("text").send("ok"));

// Service worker must be revalidated on every load so updates roll out promptly.
app.get("/sw.js", (req, res) => {
  res.set({ "Cache-Control": "no-cache", "Content-Type": "text/javascript; charset=utf-8" });
  res.sendFile(path.join(publicDir, "sw.js"));
});
app.use(
  express.static(publicDir, {
    index: false,
    dotfiles: "deny",
    setHeaders: (res) => res.set("Cache-Control", "public, max-age=300"),
  })
);

app.get("/login", (req, res, next) => (currentUser(req) ? res.redirect(303, "/") : page("login.html")(req, res, next)));
app.get("/auth/login", auth.login);
app.get("/auth/callback", auth.callback);
app.post("/auth/logout", auth.logout);

// ---------- Signed-in routes ----------
app.get("/", requireUser, page("index.html"));
app.get("/admin", requireUser, requireAdmin, page("admin.html"));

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

// Installable app (PWA) manifest — name follows the Ministry branding.
app.get("/manifest.webmanifest", (req, res) => {
  const { ministryName } = branding();
  res.set({ "Content-Type": "application/manifest+json", "Cache-Control": "no-cache" });
  res.send(JSON.stringify({
    id: "/",
    name: ministryName ? `Systems Hub — ${ministryName}` : "Systems Hub",
    short_name: "Hub",
    description: "All your services in one place, with single sign-on.",
    start_url: "/",
    scope: "/",
    display: "standalone",
    background_color: "#f6f7f9",
    theme_color: "#1e3a8a",
    icons: [
      { src: "/assets/app/icon-192.png", sizes: "192x192", type: "image/png", purpose: "any" },
      { src: "/assets/app/icon-512.png", sizes: "512x512", type: "image/png", purpose: "any" },
      { src: "/assets/app/maskable-512.png", sizes: "512x512", type: "image/png", purpose: "maskable" },
      { src: "/assets/logo.svg", sizes: "any", type: "image/svg+xml", purpose: "any" },
    ],
  }));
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
    if (allowed) links.push({ ...l, groups: undefined });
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
    links: q.links.all().map(rowToLink),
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
  };
}

admin.post("/links", express.json({ limit: "16kb" }), (req, res) => {
  const id = db.transaction(() => {
    const f = linkFields(req.body ?? {});
    const categoryId = resolveCategory(req.body ?? {});
    return db
      .prepare("INSERT INTO links (name, description, url, category_id, icon, groups, sort, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
      .run(f.name, f.description, f.url, categoryId, f.icon, f.groups, f.sort, Date.now()).lastInsertRowid;
  })();
  res.status(201).json(rowToLink(q.link.get(id)));
});

admin.put("/links/:id", express.json({ limit: "16kb" }), (req, res) => {
  const id = int(req.params.id, "id", { min: 1 });
  if (!q.link.get(id)) throw new HttpError(404, "Link not found");
  db.transaction(() => {
    const f = linkFields(req.body ?? {});
    const categoryId = resolveCategory(req.body ?? {});
    db.prepare("UPDATE links SET name=?, description=?, url=?, category_id=?, icon=?, groups=?, sort=?, updated_at=? WHERE id=?")
      .run(f.name, f.description, f.url, categoryId, f.icon, f.groups, f.sort, Date.now(), id);
  })();
  res.json(rowToLink(q.link.get(id)));
});

admin.delete("/links/:id", (req, res) => {
  const info = db.prepare("DELETE FROM links WHERE id = ?").run(int(req.params.id, "id", { min: 1 }));
  if (!info.changes) throw new HttpError(404, "Link not found");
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

// ---------- Errors ----------
app.use((req, res) => res.status(404).json({ error: "Not found" }));
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  const status = err.status || err.statusCode || 500;
  if (status >= 500) console.error(err);
  const message = status >= 500 ? "Server error" : err.type === "entity.too.large" ? "Upload too large (max 1 MB)" : err.message;
  res.status(status).json({ error: message });
});

app.listen(config.port, () => {
  console.log(`Systems Hub listening on :${config.port} — public URL ${config.publicUrl.href}`);
});
