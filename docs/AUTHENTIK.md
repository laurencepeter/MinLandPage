# Authentik setup — step by step

This guide connects **Systems Hub** (Flutter app for Android + web, Node API) to Authentik so staff sign in once (SSO) and see only the services their groups allow.

You create **two** providers:

| Provider | Used by | Client type | When |
|---|---|---|---|
| **Systems Hub** (`systems-hub`) | Website (browser) | Confidential | Now (Part B) |
| **Systems Hub Android** (`systems-hub-android`) | Android app | Public + PKCE | When testing the app (Part B2) |

> Menu names below match Authentik 2024.x / 2025.x. Older versions may label things slightly differently (e.g. *Create with Wizard* instead of *Create with Provider*).

Replace these placeholders throughout:

| Placeholder | Example |
|---|---|
| `auth.example.gov` | your Authentik domain |
| `hub.example.gov` | the domain Systems Hub will run on |

---

## Part A — Groups (who sees what)

Systems Hub uses **Authentik group names** for permissions.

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
   - **Name:** `Systems Hub`
   - **Slug:** `systems-hub` ← remember this, it's part of the Issuer URL
   - **Launch URL** (under UI settings): `https://hub.example.gov`
   - Optional: upload an icon (use `public/assets/logo.svg` from this repo) so it looks right in the Authentik user library.
   - **Next**.
3. **Choose a Provider type:** **OAuth2/OpenID Provider** → **Next**.
4. **Configure Provider:**
   - **Name:** `Systems Hub (OIDC)`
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
2. **Application:** Name `Systems Hub Android`, Slug **`systems-hub-android`**. (Launch URL can be left empty.)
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
6. **Submit**, then from **Applications → Providers → Systems Hub Android** copy the **Issuer** and **Client ID**.

The hub accepts only tokens whose issuer is this provider and whose audience is this Client ID — tokens issued to any other Authentik application are rejected.

---

## Part C — Collect the values for Systems Hub

1. **Applications → Providers** → click **Systems Hub (OIDC)**.
2. On the overview page copy:
   - **OpenID Configuration Issuer** → e.g. `https://auth.example.gov/application/o/systems-hub/` (keep the trailing slash)
   - **Client ID** (and the **Client Secret** via **Edit** if you didn't copy it)
3. Optional check: if the provider has a **Preview** tab, pick a user and confirm the result contains a `groups` list.

---

## Part D — Configure Systems Hub (Coolify)

In the Coolify app → **Environment Variables**:

| Variable | Value |
|---|---|
| `PUBLIC_URL` | `https://hub.example.gov` |
| `OIDC_ISSUER` | the Issuer from Part C |
| `OIDC_CLIENT_ID` | Client ID |
| `OIDC_CLIENT_SECRET` | Client Secret — tick **Is secret / Lock** |
| `ADMIN_GROUP` | `authentik Admins` or `hub-admins` |
| `MOBILE_OIDC_ISSUER` | Android provider Issuer (Part B2), e.g. `https://auth.example.gov/application/o/systems-hub-android/` |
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

## Part G — Real SSO for every service (recommended)

The hub hides links, but **each service must enforce access itself**. Because every app uses the same Authentik session, users still sign in only once.

### Apps with native OIDC/OAuth2
Repeat **Part B** for each (new provider + application, own slug, own redirect URI from that app's docs), then **bind the allowed groups** to that application:

| App | Where to configure SSO in the app |
|---|---|
| Nextcloud | *OpenID Connect user backend* (`user_oidc`) app |
| Moodle | Site admin → Server → OAuth 2 services (+ enable OAuth 2 auth plugin) |
| NetBox | `REMOTE_AUTH_BACKEND = 'social_core.backends.open_id_connect.OpenIdConnectAuth'` in config |
| MeshCentral | `config.json` → domain → `authStrategies.oidc` |
| GLPI | OAuth/SSO plugin, or SAML via Authentik SAML provider |
| Oracle APEX | Shared Components → Authentication Schemes → *Social Sign-In* (OpenID Connect) |

Authentik's integration docs (`docs.goauthentik.io/integrations`) have tested guides for many of these.

### Apps without SSO (Printer Logs, ICT Tracker, TriniHub, Xiao…)
Put them behind Authentik **forward auth** in NPM:

1. **Applications → Create with Provider** → type **Proxy Provider** → mode **Forward auth (single application)** → External host `https://printerlogs.example.gov`.
2. Bind the allowed groups to the application.
3. **Applications → Outposts** → edit the **authentik Embedded Outpost** → add the new application.
4. In NPM, edit that proxy host → **Advanced** tab → paste the **Nginx Proxy Manager** snippet shown on the provider's **Setup / Instructions** page in Authentik (it points `auth_request` at `/outpost.goauthentik.io/auth/nginx`).
5. Visit the app → you're bounced to Authentik (or straight in if already signed in).

---

## Optional — brand the Authentik login page too

**System → Brands** → edit the default brand → set **Title** (Ministry name), **Logo** and **Favicon**. Staff then see the Ministry identity on both the hub and the Authentik sign-in screen.
