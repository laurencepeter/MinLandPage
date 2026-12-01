import fs from "node:fs";
import path from "node:path";
import Database from "better-sqlite3";

export function openDb(dataDir) {
  fs.mkdirSync(dataDir, { recursive: true, mode: 0o700 });
  const db = new Database(path.join(dataDir, "hub.db"));
  db.pragma("journal_mode = WAL");
  db.pragma("foreign_keys = ON");

  db.exec(`
    CREATE TABLE IF NOT EXISTS categories (
      id    INTEGER PRIMARY KEY,
      name  TEXT NOT NULL UNIQUE COLLATE NOCASE,
      sort  INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE IF NOT EXISTS icons (
      id         INTEGER PRIMARY KEY,
      name       TEXT NOT NULL,
      mime       TEXT NOT NULL,
      data       BLOB NOT NULL,
      created_at INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS links (
      id          INTEGER PRIMARY KEY,
      name        TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      url         TEXT NOT NULL,
      category_id INTEGER NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
      icon        TEXT,
      groups      TEXT NOT NULL DEFAULT '[]',
      sort        INTEGER NOT NULL DEFAULT 0,
      updated_at  INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS sessions (
      id         TEXT PRIMARY KEY,
      data       TEXT NOT NULL,
      expires_at INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS sessions_expiry ON sessions(expires_at);
    CREATE TABLE IF NOT EXISTS settings (
      key   TEXT PRIMARY KEY,
      value TEXT NOT NULL
    );
  `);

  // Migrations
  const linkCols = db.prepare("PRAGMA table_info(links)").all().map((c) => c.name);
  if (!linkCols.includes("sso_in_app")) db.exec("ALTER TABLE links ADD COLUMN sso_in_app INTEGER NOT NULL DEFAULT 0");

  seed(db);
  return db;
}

// First run only: start with the original service list so the dashboard isn't empty.
function seed(db) {
  if (db.prepare("SELECT COUNT(*) AS n FROM categories").get().n > 0) return;

  const cats = ["Internal Tools", "Infrastructure", "Apps"];
  const links = [
    ["Printer Logs", "Print job & device logs", "Internal Tools", "printerlogs.svg", "https://printerlogs.example.lan"],
    ["ICT Equipment Tracker", "Asset check-in / check-out", "Internal Tools", "ict-tracker.svg", "https://ict-tracker.example.lan"],
    ["TriniHub", "Internal portal", "Internal Tools", "trinihub.svg", "https://trinihub.example.lan"],
    ["Xiao", "Assistant", "Internal Tools", "xiao.svg", "https://xiao.example.lan"],
    ["Authentik", "Identity provider & SSO", "Infrastructure", "authentik.svg", "https://auth.example.lan"],
    ["NGINX Reverse Proxy", "Proxy hosts & TLS certs", "Infrastructure", "nginx.svg", "https://proxy.example.lan"],
    ["NetBox", "IPAM & DCIM source of truth", "Infrastructure", "netbox.svg", "https://netbox.example.lan"],
    ["MeshCentral", "Remote device management", "Infrastructure", "meshcentral.svg", "https://mesh.example.lan"],
    ["Nextcloud", "Files, calendar & collaboration", "Apps", "nextcloud.svg", "https://cloud.example.lan"],
    ["Oracle APEX", "Low-code database apps", "Apps", "oracle-apex.svg", "https://apex.example.lan"],
    ["GLPI", "IT service desk & inventory", "Apps", "glpi.svg", "https://glpi.example.lan"],
    ["Moodle", "Learning management", "Apps", "moodle.svg", "https://moodle.example.lan"],
  ];

  db.transaction(() => {
    const ids = {};
    const insCat = db.prepare("INSERT INTO categories (name, sort) VALUES (?, ?)");
    cats.forEach((c, i) => (ids[c] = insCat.run(c, i * 10).lastInsertRowid));
    const insLink = db.prepare(
      "INSERT INTO links (name, description, url, category_id, icon, sort, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)"
    );
    links.forEach(([name, desc, cat, icon, url], i) => insLink.run(name, desc, url, ids[cat], icon, i * 10, Date.now()));
  })();
}
