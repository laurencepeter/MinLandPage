# Systems Hub

Self-hosted link dashboard with **Authentik SSO**, **group-based visibility**, and an **admin panel** for managing links, categories and icons.

- Sign in once with Authentik; each user sees only the services their groups allow (optionally the rest greyed out, without URLs).
- Admin panel (`/admin`, Authentik admin group only): add/edit/delete links, choose or create categories inline, pick a built-in icon or upload your own.
- Light / dark / system theme toggle, plus a **Display & accessibility** panel: text size, high contrast, readable font (Atkinson Hyperlegible), underlined links, large focus outline, reduced motion. Full keyboard navigation, skip link, screen-reader labels.
- **Branding:** Ministry name, Ministry logo and coat of arms uploaded from the admin panel, shown on the sign-in page and top bar.

## Stack

| Layer | Choice | Why |
|---|---|---|
| Runtime | **Node.js 22 LTS** | Long-term support, one language front to back |
| Web server | **Express 5** | Minimal, well-audited, native async error handling |
| Auth | **openid-client 6** (certified OIDC library) → **Authentik** | Authorization code + PKCE; no passwords stored in the hub |
| Database | **SQLite** via **better-sqlite3** | Single file in `/data`; no DB server to run or secure |
| Frontend | **Vanilla HTML/CSS/JS** (no framework, no build step) | Tiny attack surface, works with a strict CSP, fast |
| Font | Atkinson Hyperlegible (self-hosted) | Designed for low-vision readers |
| Mobile app | **PWA** (web manifest + service worker) | Installable on Android/iOS/desktop from the same code; same SSO |
| Container | Docker (`node:22-bookworm-slim`, non-root) | Deployed via **Coolify**, fronted by **Nginx Proxy Manager** |

Only 3 runtime dependencies (`express`, `openid-client`, `better-sqlite3`).

```
Internet ──► Nginx Proxy Manager (TLS) ──► Systems Hub :3000 ──► /data (SQLite)
                     │                           │
                     └────► Authentik ◄──────────┘  OIDC (code + PKCE)
```

## 1. Authentik

Full step-by-step guide: **[docs/AUTHENTIK.md](docs/AUTHENTIK.md)** — groups, provider/application, Coolify variables, Nginx Proxy Manager, troubleshooting, and SSO for the other services.

## 2. Deploy on Coolify

New Resource → Git repository → branch `main`:

| Setting | Value |
|---|---|
| Build Pack | **Dockerfile** |
| Ports Exposes | `3000` |
| Persistent Storage | volume mounted at **`/data`** (database + uploaded icons — required) |
| Environment Variables | from `.env.example`: `PUBLIC_URL`, `OIDC_ISSUER`, `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET` (mark secret), `ADMIN_GROUP` |

**With Nginx Proxy Manager in front** (your setup): in Coolify set *Ports Mappings* `3000:3000` (or route through Coolify's proxy), then in NPM add a Proxy Host `hub.example.com → http://<coolify-vm-ip>:3000` with Let's Encrypt, **Force SSL**, **HTTP/2** and **HSTS** on. Firewall the VM so port 3000 is only reachable from NPM.

## 3. Use it

Sign in as a member of `ADMIN_GROUP`, open **Admin**:
- **Branding**: Ministry name, coat of arms (top of sign-in page) and Ministry logo (top bar + sign-in page). PNG, JPEG, WebP or SVG, max 1 MB.
- **Visible to groups**: comma-separated Authentik group names. Empty = everyone who can sign in. Admins see everything.
- **Dashboard settings → Show locked services greyed out**: off = hidden; on = name + icon only, never the URL.
- First run seeds the original 12 services with placeholder `*.example.lan` URLs — edit them.

## Mobile app (install)

Systems Hub is an installable app (PWA) — no app store needed.

- **Android (Chrome/Edge):** open the hub → tap **Install app** in the top bar (or browser menu → *Install app*).
- **iPhone/iPad (Safari):** tap **Share → Add to Home Screen** (the dashboard shows this tip once).
- **Desktop (Chrome/Edge):** install icon in the address bar.

It opens full-screen with its own icon, signs in through Authentik like the website, and opens each service in the browser. Only the static app shell (CSS/JS/fonts/logos) is cached — link lists, sessions and uploads are never stored on the device. Requires HTTPS (NPM provides it).

## Security model

- **The hub is a directory, not a gate.** Hiding a link doesn't stop someone who knows the URL. Enforce access on each service:
  - Apps with native OIDC/OAuth (Nextcloud, Moodle, NetBox, MeshCentral, GLPI, Oracle APEX): add each as its own Authentik application and restrict it with group bindings.
  - Apps without SSO (Printer Logs, ICT Tracker, etc.): Authentik **Proxy Provider (forward auth)** in front of them via NPM's advanced config.
  - Because everything uses the same Authentik session, users sign in once and every app recognises them.
- OIDC authorization code flow with **PKCE, state and nonce**; tokens never reach the browser.
- Server-side sessions: random 256-bit token in an `HttpOnly`, `SameSite=Lax`, `Secure` (`__Host-` prefixed) cookie; only its SHA-256 is stored. Session ID rotated at login.
- CSRF: all state-changing requests must carry our own `Origin`.
- Strict CSP (`default-src 'none'`, no inline script/style), `frame-ancestors 'none'`, HSTS, `nosniff`, `no-referrer`.
- Admin API checks the admin group server-side on every request.
- Uploads: type detected from file bytes (PNG/JPEG/WebP/ICO/SVG), 1 MB max, SVGs with scripts/handlers refused, served with a `sandbox` CSP.
- Input validation on every field; only `http(s)` URLs without embedded credentials.
- Container runs as non-root; `OIDC_ALLOW_INSECURE` is refused when `NODE_ENV=production`.
- Back up the `/data` volume.

## Local development

```bash
npm install
cp .env.example .env   # fill in, set PUBLIC_URL=http://localhost:3000
node --env-file=.env server/index.js
```
Add `http://localhost:3000/auth/callback` as a redirect URI in a dev Authentik provider.

## Icons

Systems Hub logo: `public/assets/logo.svg` (also the favicon). Built-in icons live in `public/assets/icons/` (Authentik, Nextcloud, NGINX, Moodle from [Simple Icons](https://simpleicons.org), CC0; trademarks belong to their owners; the rest are custom). Atkinson Hyperlegible font © Braille Institute, SIL OFL 1.1 (`public/fonts/`).
