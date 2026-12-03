# Setup checklist — every setting and where to get it

Tick each box as you go. Replace `hub.example.gov`, `auth.example.gov` and `gov.ministry.hub` with your real values.

**Order:** 1. Decide names → 2. Authentik → 3. NPM → 4. Coolify → 5. GitHub (Android) → 6. Verify.

---

## 1. Decide these first (you choose them)

| ☐ | Value | Example | Used in |
|---|---|---|---|
| ☐ | **Hub domain** | `https://hub.example.gov` | NPM, Authentik redirect URI, Coolify `PUBLIC_URL`, GitHub `HUB_URL` |
| ☐ | **Android app ID** (lowercase, reverse-domain) | `gov.ministry.hub` | Authentik Android redirect URI, GitHub `HUB_APP_ID` |
| ☐ | **Admin AD group** | `Hub-Admins` | Authentik bindings, Coolify `ADMIN_GROUP` |
| ☐ | **Audience AD groups** | `ICT-Staff`, `Finance`, `Teachers` | Authentik bindings, hub links' *Visible to groups* |

> The app ID can't be changed after you publish the app — pick it once.

---

## 2. Authentik (your Authentik developer) — see docs/AUTHENTIK.md

| ☐ | Create / check | Value to enter |
|---|---|---|
| ☐ | LDAP Source: **Sync users** + **Sync groups** on | — |
| ☐ | Web provider + application, slug `rdlg-apps` | Redirect URI: `https://hub.example.gov/auth/callback` · Confidential · signing key set · scopes `openid email profile` |
| ☐ | Android provider + application, slug `rdlg-apps-android` | Redirect URI: `gov.ministry.hub:/oauth2redirect` · Public · **same signing key** · scopes `openid email profile offline_access` |
| ☐ | Bind allowed AD groups to both applications | Admin + audience groups |

**Copy these out of Authentik** (Applications → Providers → click the provider):

| ☐ | Value | Where exactly | Goes to |
|---|---|---|---|
| ☐ | Web **Issuer** | *RDLG Apps* provider → **OpenID Configuration Issuer** | Coolify `OIDC_ISSUER` |
| ☐ | Web **Client ID** | *RDLG Apps* provider → **Client ID** | Coolify `OIDC_CLIENT_ID` |
| ☐ | Web **Client Secret** 🔒 | *RDLG Apps* provider → **Edit** → **Client Secret** | Coolify `OIDC_CLIENT_SECRET` |
| ☐ | Android **Issuer** | *RDLG Apps Android* provider → **OpenID Configuration Issuer** | Coolify `MOBILE_OIDC_ISSUER` |
| ☐ | Android **Client ID** | *RDLG Apps Android* provider → **Client ID** | Coolify `MOBILE_OIDC_CLIENT_ID` |

🔒 = secret. Share through a password manager only — never email or chat.

---

## 3. Nginx Proxy Manager

| ☐ | Setting | Value |
|---|---|---|
| ☐ | Proxy Host domain | `hub.example.gov` |
| ☐ | Forward to | `http://<coolify-vm-ip>:3000` |
| ☐ | SSL | Let's Encrypt · Force SSL · HTTP/2 · HSTS |
| ☐ | Forward-auth gate | **None** on the hub (it enforces Authentik itself) |
| ☐ | Firewall on Coolify VM | Port `3000` allowed **only from the NPM IP** |

---

## 4. Coolify

**Resource settings** (recommended: Docker Compose — every setting appears as a named field)

| ☐ | Setting | Value |
|---|---|---|
| ☐ | Source | This Git repository, branch `main` |
| ☐ | Build Pack | **Docker Compose** (file: `docker-compose.yml`) |
| ☐ | Ports | Already in the compose file: `3000:3000` → NPM forwards to `<vm-ip>:3000` |
| ☐ | Storage | Already in the compose file: volume `hub-data` → `/data` |
| ☐ | Don't add a `PORT` variable | The compose file fixes it at `3000` |

Alternative (Dockerfile build pack): Ports Exposes `3000`, Persistent Storage at `/data`, add variables manually. If you set `PORT`, Ports Exposes and NPM must use the same number.

**Environment Variables**

| ☐ | Variable | Required | Where to get it | Example |
|---|---|---|---|---|
| ☐ | `AUTHENTIK_INTERNAL_URL` | Yes (internal Authentik) | Authentik admin: internal address of the Authentik VM | `http://10.0.0.5:9000` |
| ☐ | `PUBLIC_URL` | Yes | Your hub domain (step 1) | `https://hub.example.gov` |
| ☐ | `OIDC_ISSUER` | Yes (for sign-in) | Authentik's issuer with the internal address swapped for `PUBLIC_URL`. Add `/sso/` only if Authentik uses `AUTHENTIK_WEB__PATH=/sso/` | `https://rdlgapps.gov.tt/application/o/rdlg-apps/` |
| ☐ | `OIDC_CLIENT_ID` | Yes (for sign-in) | Authentik → web provider → Client ID | `aB3x…` |
| ☐ | `OIDC_CLIENT_SECRET` 🔒 | Yes (for sign-in) | Authentik → web provider → Edit → Client Secret · tick **Is Secret** in Coolify | `…` |
| ☐ | `ADMIN_GROUP` | Yes | AD group name, exactly as in Authentik → Directory → Groups | `Hub-Admins` |
| ☐ | `MOBILE_OIDC_ISSUER` | For Android | Authentik → Android provider → Issuer | `https://auth.example.gov/application/o/rdlg-apps-android/` |
| ☐ | `MOBILE_OIDC_CLIENT_ID` | For Android | Authentik → Android provider → Client ID | `xY9k…` |
| ☐ | `SESSION_TTL_HOURS` | No (default 8) | Your policy | `8` |
| ☐ | `STATUS_INTERVAL_SECONDS` | No (default 60) | How often service status is checked; `0` turns checks off | `60` |
| ☐ | `AUTHENTIK_URL` | No | Only if Authentik's domain differs from the `OIDC_ISSUER` domain | `https://auth.example.gov` |

The container always starts (health check passes). Until `PUBLIC_URL` and the three `OIDC_*` values are set, the sign-in page shows **Setup needed** with the missing setting names and sign-in stays off. If you give the app its domain in Coolify (General → Domains, `https://…`), `PUBLIC_URL` is picked up from Coolify automatically.

With Docker Compose these all appear in Coolify's Environment Variables screen automatically — fill in the values. Already set inside the image — **don't add**: `NODE_ENV`, `DATA_DIR`, `WEB_DIR`. **Never set** `OIDC_ALLOW_INSECURE` (test-only; refused in production).

---

## 5. GitHub (Android app build)

Repository → **Settings → Secrets and variables → Actions**.

**Variables** tab

| ☐ | Name | Where to get it | Example |
|---|---|---|---|
| ☐ | `HUB_URL` | Same as `PUBLIC_URL` | `https://hub.example.gov` |
| ☐ | `HUB_APP_ID` | Android app ID (step 1) — must match the Authentik Android redirect URI | `gov.ministry.hub` |

**Secrets** tab — release signing (optional for testing, required to distribute)

| ☐ | Name | Where to get it |
|---|---|---|
| ☐ | `ANDROID_KEYSTORE_BASE64` 🔒 | Generate the keystore (below), then `base64 -w0 upload.jks` |
| ☐ | `ANDROID_KEY_ALIAS` | The `-alias` you used (e.g. `upload`) |
| ☐ | `ANDROID_KEY_PASSWORD` 🔒 | Key password you chose |
| ☐ | `ANDROID_STORE_PASSWORD` 🔒 | Keystore password you chose |

Generate the keystore once (needs a Java JDK):

```bash
keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
base64 -w0 upload.jks > upload.jks.b64     # paste contents into ANDROID_KEYSTORE_BASE64
```

> Back up `upload.jks` and its passwords in your password manager. If lost, installed apps can't be updated with the same identity. Never commit it.

Without signing secrets the APK is signed with debug keys — fine for testing on your own phones.

---

## 6. Values that must match exactly

| What | Must be identical in |
|---|---|
| Hub domain | NPM proxy host · Coolify `PUBLIC_URL` · Authentik web redirect URI (`…/auth/callback`) · GitHub `HUB_URL` |
| Android app ID | GitHub `HUB_APP_ID` · Authentik Android redirect URI (`<app-id>:/oauth2redirect`) |
| Web provider | Authentik web Issuer/Client ID/Secret · Coolify `OIDC_*` |
| Android provider | Authentik Android Issuer/Client ID · Coolify `MOBILE_OIDC_*` |
| Admin group | Authentik/AD group name · Coolify `ADMIN_GROUP` (case-sensitive) |
| Audience groups | Authentik/AD group names · hub Admin → link *Visible to groups* (case-sensitive) |

---

## 7. Verify

| ☐ | Check | Expected |
|---|---|---|
| ☐ | `https://hub.example.gov/healthz` | `ok` |
| ☐ | Open the hub in a private window | Sign-in screen → **Sign in with Authentik** |
| ☐ | Sign in as an admin-group member | Dashboard + **Admin** tab |
| ☐ | Admin → Branding | Ministry name, coat of arms, logo saved |
| ☐ | Admin → Links | Placeholder `*.example.lan` URLs replaced, groups set |
| ☐ | Sign in as a non-admin | Only their links, no Admin tab |
| ☐ | Android: install APK from Actions → sign in | Same links as the web |
| ☐ | From a LAN machine: `curl http://<coolify-vm-ip>:3000` | Refused / times out (firewall) |
| ☐ | Dashboard status | Live services show a green **Online** dot; gated ones also show the **Authentik** shield |
| ☐ | Admin → Links | Any **Not protected** warning = that service still opens without Authentik |
