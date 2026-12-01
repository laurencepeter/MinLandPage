# Connecting services to Authentik — our side

One service at a time. Each section lists: what we receive from the Authentik admin (see `AUTHENTIK-REQUEST.md`), then what **we** set in Coolify / NPM / the app, then how to test.

Status: **Round 1** — Systems Hub · Nextcloud · Printer Logs.

---

## Systems Hub

**Coolify → Systems Hub resource → Environment Variables** (then Redeploy):

```env
PUBLIC_URL=https://hub.example.gov
ADMIN_GROUP=Hub-Admins
OIDC_ISSUER=https://auth.example.gov/application/o/systems-hub/
OIDC_CLIENT_ID=<from Authentik>
OIDC_CLIENT_SECRET=<from Authentik — mark as secret>
```

- `PUBLIC_URL` (and `ADMIN_GROUP`) can be set **now** — the hub starts and shows "Sign-in isn't set up yet" until the three `OIDC_*` values arrive.
- Persistent Storage: volume at `/data`. Ports Exposes: `3000`.

**Test:** `https://hub.example.gov/healthz` → `ok`; private window → Sign in with Authentik → dashboard; admin group sees **Admin**.

---

## Nextcloud (in-app sign-in)

**1. Coolify → Nextcloud resource → Environment Variables** (official `nextcloud` image; needed so Nextcloud builds correct `https://` redirect URLs behind NPM):

```env
OVERWRITEPROTOCOL=https
OVERWRITEHOST=cloud.example.gov
OVERWRITECLIURL=https://cloud.example.gov
TRUSTED_PROXIES=<NPM host IP>
```

Redeploy. If your Nextcloud uses another image (e.g. linuxserver), set the same values in `config/config.php` instead (`overwriteprotocol`, `overwritehost`, `overwrite.cli.url`, `trusted_proxies`). Trusted domains for an existing install: `occ config:system:set trusted_domains 1 --value=cloud.example.gov`.

**2. Nextcloud → Apps** → install **OpenID Connect user backend** (`user_oidc`).

**3. Nextcloud → Administration settings → OpenID Connect → Register a new provider:**

| Field | Value |
|---|---|
| Identifier (button text) | `Authentik` |
| Client ID / Client secret | from Authentik |
| Discovery endpoint | `https://auth.example.gov/application/o/nextcloud/.well-known/openid-configuration` |
| Scope | `openid email profile` |
| User ID mapping | `preferred_username` (matches AD usernames — confirm with how users log in today) |
| Display name / Email mapping | `name` / `email` |
| Groups mapping (optional) | `groups` — enable group provisioning only if you want AD groups as Nextcloud groups |

**4. In the hub:** Admin → Links → edit Nextcloud → set the real URL and turn on **"Signs in with Authentik inside the app"** (Nextcloud uses its own Authentik button, so the hub can't detect it automatically).

**5. Test** in a private window: Nextcloud login page → **Log in with Authentik** → (already signed in to Authentik? straight in). Check the user lands in their **existing** account with their files.

**6. Optional, after it works — Authentik only:** `occ config:app:set --value=0 user_oidc allow_multiple_user_backends` sends users straight to Authentik. Keep an admin escape hatch: `https://cloud.example.gov/login?direct=1` still shows the local login.

**Round 2 (later):** forward-auth gate in front of Nextcloud, leaving sync paths open (`/remote.php`, `/ocs/`, `/status.php`, `/.well-known/caldav|carddav`, `/index.php/login/v2/poll`) — test desktop and phone clients after.

---

## Printer Logs (Authentik gate; app uses Supabase login)

**Step 1 — gate (no code change)**

1. **NPM → Proxy Hosts → printerlogs.example.gov → Advanced** → paste the snippet from Authentik (provider → *Setup / Instructions* → Nginx Proxy Manager). Replace the outpost address placeholder with the Authentik internal address the admin gave you. Save.
2. **Firewall:** Printer Logs' port accepts connections only from the NPM host.
3. **Coolify:** no environment changes for step 1.

**Test:**
- Hub → Admin → Links → Printer Logs → set the real URL → **Check now**: it should show **Online** + **Authentik** shield (detected automatically). **Not protected** means the gate isn't active yet.
- Private window → `https://printerlogs.example.gov` → **Authentik login** appears.
- Signed in, in `ICT-Staff` → Printer Logs loads (its own Supabase login may still appear — expected for now).
- Signed in, **not** in `ICT-Staff` → Authentik "Access denied".
- If printers/scripts **send** data to Printer Logs over HTTP, check they still work. If not, ask the Authentik admin to add those URL paths to **Unauthenticated Paths** (the app's own API key still protects them).

**Step 2 — remove the second (Supabase) login.** Options, to decide once we've looked at the code:

| Option | Effort | Result |
|---|---|---|
| A. Trust the Authentik gate: app reads `X-authentik-email` / `X-authentik-groups` headers instead of Supabase login | Small code change | One login; Supabase still used as the database |
| B. Supabase Auth → SAML SSO with Authentik as the identity provider (self-hosted Supabase: `GOTRUE_SAML_ENABLED`) | Coolify env vars + small code change (`signInWithSSO`) | One login; keeps Supabase user IDs / row-level security |
| C. Replace Supabase Auth with Authentik OIDC directly | Larger change | One login; row-level security policies need rework |

Needed to choose: the Printer Logs repository, and whether Supabase is **self-hosted on Coolify** or **supabase.com**.
