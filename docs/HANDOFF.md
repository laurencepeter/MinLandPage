# RDLG Apps — handoff (copy & send)

> **Current design (Dec 2026):** Authentik is **internal-only** and relayed by RDLG Apps at `https://rdlgapps.gov.tt/sso/` — no DNS record or NPM entry for Authentik. The request to send is **[AUTHENTIK-REQUEST.md](AUTHENTIK-REQUEST.md)**. Where this document mentions `auth.example.gov` or NPM forward-auth gates, the internal design replaces it.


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
- Users/groups: Active Directory -> Authentik (LDAP source)
- CI: GitHub Actions builds the web app and the Android APK

=====================================================================
AUTHENTIK — 2 providers (Applications > Create with Provider > OAuth2/OpenID)
=====================================================================

[1] WEB — "RDLG Apps"                      (needed now)
  Slug:                 rdlg-apps
  Launch URL:           https://hub.example.gov
  Authorization flow:   default-provider-authorization-implicit-consent
  Client type:          Confidential
  Redirect URI:         https://hub.example.gov/auth/callback     (Strict)
  Signing key:          authentik Self-signed Certificate (or ours) — must be set
  Scopes:               openid, email, profile   (profile must include "groups")
  Include claims in id_token: ON

[2] ANDROID — "RDLG Apps Android"          (when we test the app)
  Slug:                 rdlg-apps-android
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
    OIDC_ISSUER            = https://auth.example.gov/application/o/rdlg-apps/
    OIDC_CLIENT_ID         = <web client id>
    OIDC_CLIENT_SECRET     = <web client secret>        (mark as Secret)
    ADMIN_GROUP            = authentik Admins
    MOBILE_OIDC_ISSUER     = https://auth.example.gov/application/o/rdlg-apps-android/
    MOBILE_OIDC_CLIENT_ID  = <android client id>

=====================================================================
NGINX PROXY MANAGER  (DNS already working)
=====================================================================
  Proxy Host:  hub.example.gov -> http://<coolify-vm-ip>:3000
  SSL:         Let's Encrypt, Force SSL, HTTP/2, HSTS
  Firewall:    port 3000 reachable from NPM only

=====================================================================
EVERY OTHER SERVICE — one login, per-app permissions
=====================================================================
  Rule: visiting ANY app (via the hub or by URL) must go through Authentik:
  not signed in -> Authentik login; not allowed -> Access denied; allowed -> in.

  Per service = its own Authentik Application + bindings (AD groups):
  1) GATE (all services except the hub and Authentik itself):
     Proxy Provider, mode "Forward auth (single application)"
     -> add to Embedded Outpost -> paste the NPM snippet into the proxy
        host's Advanced tab. Use "Unauthenticated Paths" for API/agent
        endpoints (e.g. MeshCentral /agent.ashx, Nextcloud /remote.php).
  2) IN-APP SSO where supported (OIDC provider + app settings):
     Nextcloud (user_oidc), Moodle (OAuth 2 services), NetBox (social auth),
     MeshCentral (authStrategies.oidc), GLPI (SSO plugin), Oracle APEX
     (Social Sign-In). Switch apps to SSO-only/auto-redirect where possible.
  - RDLG Apps: NO gate (it enforces Authentik itself; a gate would block
    the Android app's API calls).
  - Per-app checklist with paths: docs/AUTHENTIK.md Part G.

=====================================================================
ACTIVE DIRECTORY
=====================================================================
  - Users come from AD via Authentik LDAP Source: Sync users AND Sync groups ON
  - Login = AD email + AD password (identification: Email; password: LDAP)
  - Use AD group names (exact, case-sensitive) for app bindings, the hub's
    ADMIN_GROUP and the hub's per-link "Visible to groups"

=====================================================================
NETWORK
=====================================================================
  - All public traffic via NPM (already the case)
  - Firewall each backend (apps, Coolify :3000, Authentik) to accept only
    from the NPM host — no direct IP:port access, also from the LAN
  - Internal DNS for app hostnames -> NPM (split DNS)
  - NPM admin (port 81) internal only

Full step-by-step guide: docs/AUTHENTIK.md · All variables & where to get them: docs/SETUP-CHECKLIST.md
```
