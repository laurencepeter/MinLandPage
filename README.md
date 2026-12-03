# RDLG Apps

One sign-in (Authentik SSO) to every service a user is allowed to use — on **Android** and the **web**.

- Users sign in once with Authentik and see the services their **Authentik groups** allow (others hidden, or shown greyed out without their URL).
- **Admin area** (Authentik admin group only): add/edit/delete links, inline new categories, built-in or uploaded icons, Ministry branding (name, logo, coat of arms), visibility settings.
- **Accessibility built in:** light/dark/system theme, text size up to 150 %, high contrast, extra text spacing, underlined links, large focus outline, reduced motion; full screen-reader labels and keyboard support. Font: Atkinson Hyperlegible.
- **Live service status:** each link shows a glowing green **Online** dot (red when offline) and an **Authentik** shield when the service is protected by Authentik; admins also see **Not protected** warnings and can **Check now**.
- **Mobile-first** layout; the same Flutter code runs as the website (for testing and desktop use) and the Android app.

## Stack

| Layer | Technology |
|---|---|
| App (Android + web) | **Flutter 3.47.9 / Dart 3.13** (Material 3) |
| Android sign-in | `flutter_appauth` — Authorization Code + PKCE in a Custom Tab; tokens in Android Keystore (`flutter_secure_storage`) |
| Web sign-in | Server-side session (backend-for-frontend); tokens never reach the browser |
| API server | **Node.js 22 LTS + Express 5** |
| OIDC | `openid-client` 6 (web flow) · `jose` 6 (verifies Android access tokens: signature, issuer, audience, expiry) |
| Identity provider | **Authentik** (2 OAuth2/OIDC providers: web + Android) |
| Database | **SQLite** (`better-sqlite3`) on a `/data` volume — sessions, links, settings, uploaded images |
| Hosting | One Docker container on **Coolify**, behind **Nginx Proxy Manager** (TLS) |
| CI | GitHub Actions: analyze, test, web build, Android APK |

No Redis, no separate database server, no external CDNs.

**Internal Authentik:** set `AUTHENTIK_INTERNAL_URL` and RDLG Apps relays Authentik's sign-in screens (allow-listed: login, logout, MFA; admin console blocked; rate-limited) — at Authentik's normal paths, or under `/sso/` if `OIDC_ISSUER` contains `/sso/`. RDLG Apps' own icons are served from `/hub-static/`. Authentik needs no DNS name or public exposure — RDLG Apps is the only public entry point.

```
 Android app ──(Bearer token)──┐
                               ├─► Nginx Proxy Manager ─► RDLG Apps container :3000 ─► /data (SQLite)
 Browser ─────(session cookie)─┘          │                    │
                                          └──► Authentik ◄─────┘  OIDC (code + PKCE)
```

## Repository layout

```
app/        Flutter app (lib/, web/, android/)
server/     Node API: auth, sessions, links, uploads, branding; serves the Flutter web build
  static/   Built-in service icons + logo (served at /static)
docs/       AUTHENTIK-REQUEST.md (send to Authentik admin), SERVICES.md (our side, per service),
            SETUP-CHECKLIST.md (all variables), AUTHENTIK.md (full reference), HANDOFF.md (summary)
Dockerfile  Builds Flutter web + Node API into one image
docker-compose.yml  Coolify deployment: port 3000, /data volume, all settings listed
.github/    CI: checks, web build, Android APK
```

## Setup

**Start here:** send **[docs/AUTHENTIK-REQUEST.md](docs/AUTHENTIK-REQUEST.md)** to the Authentik admin; follow **[docs/SERVICES.md](docs/SERVICES.md)** per service; tick off **[docs/SETUP-CHECKLIST.md](docs/SETUP-CHECKLIST.md)**.

The hub starts without the Authentik values (sign-in shows "not set up yet"), so you can deploy with just `PUBLIC_URL` first.

1. **Authentik:** follow **[docs/AUTHENTIK.md](docs/AUTHENTIK.md)** (web provider now, Android provider when ready).
2. **Coolify:** New Resource → this Git repo →

   | Setting | Value |
   |---|---|
   | Build Pack | **Docker Compose** (`docker-compose.yml`) — ports, `/data` volume and every variable are predefined |
   | Environment Variables | appear automatically; fill in values (`OIDC_CLIENT_SECRET` marked **secret**) |

   First build takes ~5–8 min (downloads Flutter SDK, checksum-verified); later builds are cached.
3. **Nginx Proxy Manager:** Proxy Host `hub.example.gov` → `http://<coolify-vm-ip>:3000`, Let's Encrypt, Force SSL, HTTP/2, HSTS. Firewall port 3000 to NPM only.
4. Sign in as an admin → **Admin → Branding** and **Links**; replace the seeded `*.example.lan` URLs.

## Android app

Built by GitHub Actions (**Actions → Build & test → artifact `rdlg-apps-android`**). Before building, set repository **Variables**:

| Variable | Example |
|---|---|
| `HUB_URL` | `https://hub.example.gov` |
| `HUB_APP_ID` | `gov.ministry.hub` (also the OAuth redirect scheme) |

For a properly signed release add **Secrets** `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `ANDROID_STORE_PASSWORD`. Without them the APK uses debug keys (fine for testing, not for distribution).

Local build: `cd app && flutter build apk --dart-define=HUB_URL=https://hub.example.gov`

## Local development

```bash
npm install
cd app && flutter pub get && flutter build web --csp --no-web-resources-cdn && cd ..
cp .env.example .env   # fill in; PUBLIC_URL=http://localhost:3000
node --env-file=.env server/index.js     # http://localhost:3000
```
Add `http://localhost:3000/auth/callback` as a redirect URI on a dev Authentik provider.

## Security model

- **The hub is a directory, not a gate:** each service must enforce access itself (its own Authentik application + group bindings, or Authentik forward-auth in NPM). See docs/AUTHENTIK.md Part G.
- Web: OIDC code flow with PKCE/state/nonce; server-side sessions (256-bit token, `HttpOnly`, `SameSite=Lax`, `Secure`, `__Host-`); session rotated at login; CSRF origin checks on writes.
- Android: public client + PKCE; tokens only in Keystore-backed storage; the server verifies every token's signature (JWKS), **issuer**, **audience** (so tokens for other apps are rejected) and expiry; `alg=none`/unknown keys rejected. App backups disabled; cleartext traffic disabled.
- Strict CSP: scripts only from our origin (no inline/eval); Flutter needs `'wasm-unsafe-eval'` and inline styles. No requests to Google/CDNs (renderer and fonts self-hosted).
- Admin checked server-side on every request; locked links never include URLs; group lists never sent to non-admins.
- Uploads: type sniffed from bytes, 1 MB max, active SVG content refused, served with a `sandbox` CSP.
- Container runs as non-root; Flutter SDK download is SHA-256 verified.

## Licences

Atkinson Hyperlegible © Braille Institute (SIL OFL 1.1). Authentik, Nextcloud, NGINX and Moodle icons from Simple Icons (CC0; trademarks belong to their owners).
