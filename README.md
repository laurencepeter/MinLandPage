# Systems Hub

Self-hosted link dashboard with **Authentik SSO**, **group-based visibility**, and an **admin panel** for managing links, categories and icons.

- Sign in once with Authentik; each user sees only the services their groups allow (optionally the rest greyed out, without URLs).
- Admin panel (`/admin`, Authentik admin group only): add/edit/delete links, choose or create categories inline, pick a built-in icon or upload your own.
- Light / dark / system theme toggle, plus a **Display & accessibility** panel: text size, high contrast, readable font (Atkinson Hyperlegible), underlined links, large focus outline, reduced motion. Full keyboard navigation, skip link, screen-reader labels.
- Node 22 + Express 5 + SQLite. One container, one `/data` volume. No external CDNs.

```
Internet ──► Nginx Proxy Manager (TLS) ──► Systems Hub :3000 ──► /data (SQLite)
                     │                           │
                     └────► Authentik ◄──────────┘  OIDC (code + PKCE)
```

## 1. Authentik

1. **Applications → Providers → Create → OAuth2/OpenID Provider**
   - Client type: **Confidential**
   - Redirect URIs: `https://hub.example.com/auth/callback` (strict)
   - Signing key: select your certificate (RS256)
   - Scopes: keep the defaults `openid`, `email`, `profile` (the `profile` mapping includes the `groups` claim)
2. **Applications → Create**: name `Systems Hub`, slug `systems-hub`, provider = the one above, launch URL `https://hub.example.com`.
3. Copy the **Client ID**, **Client Secret**. Issuer is `https://auth.example.com/application/o/systems-hub/`.
4. Optional: bind a policy/group to the application to control who may sign in at all.

Groups are read at sign-in. Group changes apply on the user's next login (sessions last 8 h by default).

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
- **Visible to groups**: comma-separated Authentik group names. Empty = everyone who can sign in. Admins see everything.
- **Dashboard settings → Show locked services greyed out**: off = hidden; on = name + icon only, never the URL.
- First run seeds the original 12 services with placeholder `*.example.lan` URLs — edit them.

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
- Uploads: type detected from file bytes (PNG/JPEG/WebP/ICO/SVG), 512 KB max, SVGs with scripts/handlers refused, served with a `sandbox` CSP.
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

Built-in icons live in `public/assets/icons/` (Authentik, Nextcloud, NGINX, Moodle from [Simple Icons](https://simpleicons.org), CC0; trademarks belong to their owners; the rest are custom). Atkinson Hyperlegible font © Braille Institute, SIL OFL 1.1 (`public/fonts/`).
