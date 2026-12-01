# Authentik setup — step by step

> **Current design (Dec 2026):** Authentik is **internal-only** and relayed by RDLG Apps at `https://rdlgapps.gov.tt/sso/` — no DNS record or NPM entry for Authentik. The request to send is **[AUTHENTIK-REQUEST.md](AUTHENTIK-REQUEST.md)**. Where this document mentions `auth.example.gov` or NPM forward-auth gates, the internal design replaces it.


This guide connects **RDLG Apps** (Flutter app for Android + web, Node API) to Authentik so staff sign in once (SSO) and see only the services their groups allow.

You create **two** providers:

| Provider | Used by | Client type | When |
|---|---|---|---|
| **RDLG Apps** (`rdlg-apps`) | Website (browser) | Confidential | Now (Part B) |
| **RDLG Apps Android** (`rdlg-apps-android`) | Android app | Public + PKCE | When testing the app (Part B2) |

> Menu names below match Authentik 2024.x / 2025.x. Older versions may label things slightly differently (e.g. *Create with Wizard* instead of *Create with Provider*).

Replace these placeholders throughout:

| Placeholder | Example |
|---|---|
| `auth.example.gov` | your Authentik domain |
| `hub.example.gov` | the domain RDLG Apps will run on |

---

## Part A — Groups (who sees what)

RDLG Apps uses **Authentik group names** for permissions.

1. Open the Authentik **Admin interface** → **Directory → Groups**.
2. Decide your admin group:
   - Use the built-in **`authentik Admins`** group, **or**
   - Click **Create**, name it e.g. **`hub-admins`** (you'll set `ADMIN_GROUP=hub-admins` later).
3. Create groups for each audience, e.g. `ict-staff`, `finance`, `teachers`. Names are case-sensitive — you'll type them exactly in the hub's *Visible to groups* field.
4. Add users: **Directory → Users** → click a user → **Groups** tab → **Add to existing group** → pick the group(s) → **Add**.

---

## Part B — Create the OAuth2/OpenID provider + application

1. **Applications → Applications → Create with Provider**.
2. **Application** step:
   - **Name:** `RDLG Apps`
   - **Slug:** `rdlg-apps` ← remember this, it's part of the Issuer URL
   - **Launch URL** (under UI settings): `https://hub.example.gov`
   - Optional: upload an icon (use `public/assets/logo.svg` from this repo) so it looks right in the Authentik user library.
   - **Next**.
3. **Choose a Provider type:** **OAuth2/OpenID Provider** → **Next**.
4. **Configure Provider:**
   - **Name:** `RDLG Apps (OIDC)`
   - **Authorization flow:** `default-provider-authorization-implicit-consent` (no "Allow access?" prompt — best for internal apps). Use the *explicit-consent* flow if you want users to confirm.
   - **Invalidation flow** (if shown): `default-provider-invalidation-flow`
   - **Client type:** **Confidential**
   - **Client ID / Client Secret:** auto-generated — **copy both now** (you can view them later via *Edit*).
   - **Redirect URIs/Origins:** mode **Strict**, URL:
     ```
     https://hub.example.gov/auth/callback
     ```
   - **Signing Key:** select **authentik Self-signed Certificate** (or your own). Don't leave this empty.
   - **Advanced protocol settings:**
     - **Scopes:** keep `openid`, `email`, `profile` selected. The default *profile* mapping includes the **`groups`** claim the hub needs.
     - **Subject mode:** default (*Based on the User's hashed ID*) is fine.
     - **Include claims in id_token:** on.
   - **Next**.
5. **Configure Bindings** (if your version shows this step) — controls who may sign in to the hub **at all**:
   - Skip it → every Authentik user can sign in (and will only see links visible to their groups).
   - Or **Bind existing group** → choose e.g. `ict-staff`, `hub-admins` → only those groups can sign in.
   - You can also do this later: open the application → **Policy / Group / User Bindings** tab.
6. **Submit**.

---

## Part B2 — Android app provider

Mobile apps can't keep a client secret, so the app gets its own **public** client.

1. **Applications → Applications → Create with Provider**.
2. **Application:** Name `RDLG Apps Android`, Slug **`rdlg-apps-android`**. (Launch URL can be left empty.)
3. **Provider type:** OAuth2/OpenID Provider.
4. **Configure Provider:**
   - **Authorization flow:** `default-provider-authorization-implicit-consent`
   - **Invalidation flow** (if shown): `default-provider-invalidation-flow`
   - **Client type:** **Public** (no secret)
   - **Redirect URIs:** mode **Strict**, URL:
     ```
     gov.ministry.hub:/oauth2redirect
     ```
     (lowercase; must equal the app's ID — change both together if you use a different ID)
   - **Signing Key:** **required** — select the same certificate as the web provider. The hub verifies the app's access tokens with this key (RS256).
   - **Advanced protocol settings → Scopes:** `openid`, `email`, `profile`, **`offline_access`** (refresh tokens, so users stay signed in).
   - Token validity: defaults are fine (short access token, longer refresh token).
5. **Bindings:** bind the **same groups** as the web application.
6. **Submit**, then from **Applications → Providers → RDLG Apps Android** copy the **Issuer** and **Client ID**.

The hub accepts only tokens whose issuer is this provider and whose audience is this Client ID — tokens issued to any other Authentik application are rejected.

---

## Part C — Collect the values for RDLG Apps

1. **Applications → Providers** → click **RDLG Apps (OIDC)**.
2. On the overview page copy:
   - **OpenID Configuration Issuer** → e.g. `https://auth.example.gov/application/o/rdlg-apps/` (keep the trailing slash)
   - **Client ID** (and the **Client Secret** via **Edit** if you didn't copy it)
3. Optional check: if the provider has a **Preview** tab, pick a user and confirm the result contains a `groups` list.

---

## Part D — Configure RDLG Apps (Coolify)

In the Coolify app → **Environment Variables**:

| Variable | Value |
|---|---|
| `PUBLIC_URL` | `https://hub.example.gov` |
| `OIDC_ISSUER` | the Issuer from Part C |
| `OIDC_CLIENT_ID` | Client ID |
| `OIDC_CLIENT_SECRET` | Client Secret — tick **Is secret / Lock** |
| `ADMIN_GROUP` | `authentik Admins` or `hub-admins` |
| `MOBILE_OIDC_ISSUER` | Android provider Issuer (Part B2), e.g. `https://auth.example.gov/application/o/rdlg-apps-android/` |
| `MOBILE_OIDC_CLIENT_ID` | Android provider Client ID |

Also: **Build Pack** `Dockerfile`, **Persistent Storage** → volume mounted at **`/data`**, **Ports Exposes** `3000`. Deploy (first build ~5–8 min).

The two `MOBILE_*` variables can be added later; until then the Android app shows "Mobile sign-in isn't enabled on the hub yet".

---

## Part E — Nginx Proxy Manager

1. **Hosts → Proxy Hosts → Add Proxy Host**
   - **Domain:** `hub.example.gov`
   - **Scheme:** `http`, **Forward host/IP:** the Coolify VM IP, **Port:** `3000`
   - Tick **Block Common Exploits**
2. **SSL** tab: request a Let's Encrypt cert, tick **Force SSL**, **HTTP/2**, **HSTS**.
3. Firewall the Coolify VM so port 3000 only accepts traffic from the NPM host.

---

## Part F — First sign-in & test

1. Visit `https://hub.example.gov` → **Sign in with Authentik**.
2. Sign in as a member of `ADMIN_GROUP` → you should see **Admin** in the top bar.
3. **Admin → Branding:** set the Ministry name, upload the coat of arms and Ministry logo → **Save branding**.
4. Replace the placeholder `*.example.lan` URLs and set **Visible to groups** on each link.
5. Sign in with a non-admin test user in another browser → confirm they only see their links and get no Admin menu.
6. **Android:** install the APK from GitHub Actions (README → Android app), tap **Sign in with Authentik** → a Custom Tab opens Authentik → after sign-in you return to the app with the same links as on the web.

### Troubleshooting

| Symptom | Fix |
|---|---|
| "Sign-in failed" right after Authentik | Redirect URI must be exactly `https://hub.example.gov/auth/callback`; `PUBLIC_URL` must match the domain users visit. Check container logs for `OIDC callback failed`. |
| Server error on *Sign in* | `OIDC_ISSUER` wrong or Authentik unreachable from the container. Test: `curl <issuer>.well-known/openid-configuration` from the VM. |
| No Admin menu for an admin | Group name in `ADMIN_GROUP` must match exactly (case-sensitive); sign out and back in after changing groups. |
| Everyone sees only "everyone" links | `groups` claim missing → ensure the *profile* scope is selected on the provider (Part B4). |
| Android: "Mobile sign-in isn't enabled" | Set `MOBILE_OIDC_ISSUER` and `MOBILE_OIDC_CLIENT_ID` in Coolify and redeploy. |
| Android: returns to browser, not the app | Redirect URI must be exactly `gov.ministry.hub:/oauth2redirect` (lowercase) and match the app ID. |
| Android: signs in, then "couldn't verify your account" | Android provider has no **Signing Key**, or Issuer/Client ID in Coolify don't match the Android provider. |

---

## Part G — Protect every service (one login, per-app permissions)

**Goal:** whichever way a user arrives — through the hub or by typing an app's address — they must pass Authentik first. Not signed in → Authentik login. Signed in but not in an allowed group → "Access denied". Allowed → straight in, no second login.

### How it works

Each service is its **own Authentik Application** with its **own group bindings** (who may use it). Two layers per service:

| Layer | What it does | Configured in |
|---|---|---|
| **1. Gate — forward auth** (every service) | Nginx Proxy Manager asks Authentik before the request reaches the app. Blocks anyone not signed in or not allowed. | Authentik Proxy Provider + NPM *Advanced* tab |
| **2. In-app SSO — OIDC** (where the app supports it) | The app learns who the user is and signs them in silently (no local password). | Authentik OAuth2 provider + the app's admin settings |

Use **Forward auth (single application)** mode for each service — *domain-level* mode shares one Application across all hosts, which removes per-app permissions.

### G1 — Gate one service (repeat for each)

1. **Applications → Create with Provider**
   - Name/slug: e.g. `GLPI` / `glpi`
   - Provider type: **Proxy Provider** → mode **Forward auth (single application)**
   - External host: `https://glpi.example.gov`
   - Advanced → **Unauthenticated Paths**: the app's API/agent paths from the checklist below (one regex per line), if any
   - Bindings: the AD groups allowed to use this app
2. **Applications → Outposts** → edit **authentik Embedded Outpost** → add the application → Update.
3. **NPM** → that Proxy Host → **Advanced** tab → paste the *Nginx Proxy Manager* snippet from the provider's **Setup / Instructions** tab in Authentik (it adds `auth_request /outpost.goauthentik.io/auth/nginx`). Save.
4. Test in a private window: you must land on the Authentik login page.

### G2 — Add in-app SSO (apps that support OIDC)

Repeat **Part B** for the app (OAuth2/OpenID provider, **Confidential**, redirect URI from the app's docs, same group bindings), then enter the **Issuer, Client ID, Client Secret** in the app. Where possible, switch the app to **SSO-only / auto-redirect** so its local login form isn't used. Authentik's tested guides: `docs.goauthentik.io/integrations`.

### Per-service checklist

| Service | Gate (G1) | In-app SSO (G2) | Leave open (Unauthenticated Paths) — only if you use these clients |
|---|---|---|---|
| **RDLG Apps** | **No** — it enforces Authentik itself, and the Android app's API calls would be blocked by a gate | Built in (done) | — |
| **Authentik** | No — it *is* the login | — | — |
| **Nextcloud** | Yes | `user_oidc` app ("OpenID Connect user backend") | Desktop/phone sync & calendars: `^/remote\.php/.*`, `^/ocs/.*`, `^/status\.php$`, `^/\.well-known/(caldav|carddav)$`, `^/index\.php/login/v2/poll$` (these keep Nextcloud's own app-password login) |
| **Moodle** | Yes | Site admin → Server → OAuth 2 services + OAuth 2 auth plugin | Moodle mobile app: `^/webservice/.*`, `^/login/token\.php$` |
| **NetBox** | Yes | `configuration.py` → `REMOTE_AUTH_BACKEND = 'social_core.backends.open_id_connect.OpenIdConnectAuth'` + `SOCIAL_AUTH_OIDC_*` | Scripts using API tokens: `^/api/.*` |
| **MeshCentral** | Yes | `config.json` → domain → `authStrategies.oidc` | **Required** for device agents: `^/agent\.ashx.*`, `^/meshrelay\.ashx.*`, `^/meshagents.*` |
| **GLPI** | Yes | OAuth/SAML SSO plugin (check your GLPI version) | Inventory agents/API: `^/front/inventory\.php.*`, `^/marketplace/glpiinventory/.*`, `^/apirest\.php.*` |
| **Oracle APEX** | Yes | Authentication Schemes → *Social Sign-In* (OpenID Connect) | Published REST services: `^/ords/.*/(api|rest)/.*` (adjust to your ORDS paths) |
| **NPM admin UI** | Yes (and never expose port 81 publicly) | — | — |
| **Printer Logs, ICT Tracker, TriniHub, Xiao** | Yes | Not needed (or add OIDC later if they're in-house apps) | Only machine-to-machine endpoints, if any |

> Exact client/agent paths vary by version — after gating, test each app's desktop/mobile clients and agents, and add only the paths that break. Excluded paths are still protected by the app's own authentication.

If an app needs to know the user behind the gate, Authentik passes headers such as `X-authentik-username`, `X-authentik-email`, `X-authentik-groups`.

---

## Part H — Active Directory users & groups

Users already come from AD via Authentik's **LDAP Source** (**Directory → Federation & Social login**). Check:

1. **Sync users** and **Sync groups** are both enabled; group base DN / filter include the groups you'll use for permissions.
2. Users sign in with their **AD email + AD password**: Identification stage *User fields* include **Email**; Password stage backends include **LDAP**.
3. Use **AD group names exactly** (case-sensitive) for: each Application's bindings, the hub's `ADMIN_GROUP` (e.g. AD group `Hub-Admins`), and the hub's *Visible to groups* field on each link.
4. Group changes in AD flow to Authentik on the next sync and to the hub at the user's next sign-in.

Manage people and groups in AD as usual — Authentik, every app and the hub follow.

---

## Part I — Network: no way around Authentik

All public traffic already goes through Nginx Proxy Manager. Close the remaining bypasses:

1. **Firewall every backend** so its port accepts connections **only from the NPM host** — app VMs, the Coolify VM (hub port 3000) and Authentik:
   ```bash
   # example with ufw on each backend VM
   ufw allow from <NPM-IP> to any port <app-port> proto tcp
   ufw deny <app-port>/tcp
   ```
2. **Internal users through NPM too:** point internal DNS for `hub.`, `glpi.`, `cloud.` … at NPM (split DNS), so LAN/VPN users get the same Authentik check instead of reaching apps by IP.
3. **NPM admin (port 81):** internal/VPN only, and gated per G1.
4. **Test the bypass:** from a LAN machine, `curl http://<app-vm-ip>:<port>` must time out / be refused.

Result: the only way into any app is NPM → Authentik → app.

---

## Optional — brand the Authentik login page too

**System → Brands** → edit the default brand → set **Title** (Ministry name), **Logo** and **Favicon**. Staff then see the Ministry identity on both the hub and the Authentik sign-in screen.
