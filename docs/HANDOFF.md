# Systems Hub — handoff (copy & send)

Replace `hub.example.gov`, `auth.example.gov` and `gov.ministry.hub` with real values.

```
SYSTEMS HUB — STACK, AUTHENTIK & COOLIFY CONFIG

WHAT IT IS
A "login to the hub of services". Users sign in once with Authentik (SSO) and see
the services their Authentik groups allow. Admins manage links, categories, icons
and Ministry branding in the app. Mobile first (Android), same app on the web.

STACK
- App: Flutter 3.47.9 / Dart 3.13 — one codebase for Android + web
- Android sign-in: flutter_appauth (OIDC Authorization Code + PKCE, Custom Tab),
  tokens stored in Android Keystore (flutter_secure_storage)
- Web sign-in: server-side session (tokens never reach the browser)
- API server: Node.js 22 LTS + Express 5
- OIDC libraries: openid-client 6 (web), jose 6 (verifies Android tokens:
  signature via JWKS, issuer, audience, expiry)
- Database: SQLite (better-sqlite3) on a persistent /data volume
- No Redis, no separate DB server, no external CDNs
- Hosting: single Docker container on Coolify, behind Nginx Proxy Manager
- CI: GitHub Actions builds the web app and the Android APK

=====================================================================
AUTHENTIK — 2 providers (Applications > Create with Provider > OAuth2/OpenID)
=====================================================================

[1] WEB — "Systems Hub"                      (needed now)
  Slug:                 systems-hub
  Launch URL:           https://hub.example.gov
  Authorization flow:   default-provider-authorization-implicit-consent
  Client type:          Confidential
  Redirect URI:         https://hub.example.gov/auth/callback     (Strict)
  Signing key:          authentik Self-signed Certificate (or ours) — must be set
  Scopes:               openid, email, profile   (profile must include "groups")
  Include claims in id_token: ON

[2] ANDROID — "Systems Hub Android"          (when we test the app)
  Slug:                 systems-hub-android
  Authorization flow:   default-provider-authorization-implicit-consent
  Client type:          Public  (no secret; PKCE)
  Redirect URI:         gov.ministry.hub:/oauth2redirect          (Strict, lowercase)
  Signing key:          SAME certificate — REQUIRED (hub verifies RS256 tokens)
  Scopes:               openid, email, profile, offline_access
                        (offline_access = refresh tokens, users stay signed in)

GROUPS
  - Admin group for the hub's Admin area: "authentik Admins" or create "hub-admins"
  - Audience groups for link visibility, e.g. ict-staff, finance, teachers
    (case-sensitive — send me the exact list)
  - Bind the allowed groups to BOTH applications to control who can sign in.

PLEASE SEND BACK
  Web:      Issuer URL, Client ID, Client Secret (secret via password manager only)
  Android:  Issuer URL, Client ID
  Admin group name + list of group names

=====================================================================
COOLIFY
=====================================================================
  Resource:            Git repository, branch main
  Build Pack:          Dockerfile
  Ports Exposes:       3000
  Persistent Storage:  volume mounted at /data   (required)
  Health check:        built into the image (GET /healthz)
  Environment variables:
    PUBLIC_URL             = https://hub.example.gov
    OIDC_ISSUER            = https://auth.example.gov/application/o/systems-hub/
    OIDC_CLIENT_ID         = <web client id>
    OIDC_CLIENT_SECRET     = <web client secret>        (mark as Secret)
    ADMIN_GROUP            = authentik Admins
    MOBILE_OIDC_ISSUER     = https://auth.example.gov/application/o/systems-hub-android/
    MOBILE_OIDC_CLIENT_ID  = <android client id>

=====================================================================
NGINX PROXY MANAGER  (DNS already working)
=====================================================================
  Proxy Host:  hub.example.gov -> http://<coolify-vm-ip>:3000
  SSL:         Let's Encrypt, Force SSL, HTTP/2, HSTS
  Firewall:    port 3000 reachable from NPM only

=====================================================================
RECOMMENDED (real SSO per service)
=====================================================================
  The hub only shows/hides links; each service must enforce access itself.
  - Apps with OIDC (Nextcloud, Moodle, NetBox, MeshCentral, GLPI, Oracle APEX):
    one Authentik OIDC application each + group bindings.
  - Apps without SSO (Printer Logs, ICT Tracker, TriniHub, Xiao):
    Authentik Proxy Provider (forward auth) + embedded outpost, configured in NPM.
  - Optional: System > Brands — Ministry title/logo on the Authentik login page.

Full step-by-step guide: docs/AUTHENTIK.md in the repo.
```
