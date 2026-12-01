# Request to the Authentik administrator — Round 1

**Goal:** staff sign in **once** with their AD email + password. After that, every service lets them straight in **if their AD group is allowed**, and blocks them if not. This applies whether they open a service from the hub or type its address directly.

**How:** in Authentik, **each service is its own Application ("project")** with its own provider and its own allowed AD groups. We'll connect services one at a time. **Round 1 = three services:** Systems Hub, Nextcloud, Printer Logs.

Placeholders — replace with our real values:
`auth.example.gov` (Authentik) · `hub.example.gov` · `cloud.example.gov` (Nextcloud) · `printerlogs.example.gov`

---

## 0. Before anything (one-time)

| # | Please check / do | Why |
|---|---|---|
| 0.1 | LDAP Source (AD): **Sync users** and **Sync groups** both ON | Permissions are based on AD groups |
| 0.2 | Users can sign in with **AD email + AD password** | One login for everything |
| 0.3 | A **signing certificate** exists (e.g. *authentik Self-signed Certificate*) | Every provider below needs it selected |
| 0.4 | Tell me the **exact AD group names** to use (case-sensitive) | Used in every service's permissions |

Groups I expect (rename to match AD):

| Purpose | AD group |
|---|---|
| Hub administrators | `Hub-Admins` |
| Can use Nextcloud | `Nextcloud-Users` (or "all staff") |
| Can use Printer Logs | `ICT-Staff` |

---

## 1. Systems Hub

**Create:** Applications → **Create with Provider**

| Setting | Value |
|---|---|
| Application name / slug | `Systems Hub` / `systems-hub` |
| Launch URL | `https://hub.example.gov` |
| Provider type | **OAuth2/OpenID Provider** |
| Authorization flow | `default-provider-authorization-implicit-consent` |
| Client type | **Confidential** |
| Redirect URI (Strict) | `https://hub.example.gov/auth/callback` |
| Signing key | the certificate from 0.3 |
| Scopes | `openid`, `email`, `profile` (profile must include **groups**) |
| Bindings (who may sign in) | all groups that should see the hub (e.g. all staff) |

**Do NOT** put a forward-auth gate in front of the hub — it enforces Authentik itself.

**Send me back:** ① Issuer URL ② Client ID ③ Client Secret 🔒 ④ the admin group name

---

## 2. Nextcloud — in-app sign-in with Authentik

Nextcloud supports Authentik natively ("Log in with Authentik").

**Create:** Applications → **Create with Provider**

| Setting | Value |
|---|---|
| Application name / slug | `Nextcloud` / `nextcloud` |
| Launch URL | `https://cloud.example.gov` |
| Provider type | **OAuth2/OpenID Provider** |
| Authorization flow | `default-provider-authorization-implicit-consent` |
| Client type | **Confidential** |
| Redirect URIs (Strict) | `https://cloud.example.gov/apps/user_oidc/code` **and** `https://cloud.example.gov/index.php/apps/user_oidc/code` |
| Signing key | the certificate from 0.3 |
| Scopes | `openid`, `email`, `profile` |
| Bindings | `Nextcloud-Users` (or whichever group should have Nextcloud) |

**Send me back:** ① Issuer URL ② Client ID ③ Client Secret 🔒

**Question for you:** how do Nextcloud users log in today — local Nextcloud accounts, or AD/LDAP? (So existing users keep their files instead of getting new empty accounts.)

*Later (Round 2): add a forward-auth gate in front of Nextcloud too — not now, so we don't break the desktop/phone sync apps while testing.*

---

## 3. Printer Logs — Authentik gate in front

Printer Logs currently has its own login (Supabase). Step 1 puts Authentik **in front** of it — no code change: nobody reaches Printer Logs without passing Authentik and being in the allowed group. (For now staff may still see Printer Logs' own login after Authentik; we'll remove that in a later step.)

**Create:** Applications → **Create with Provider**

| Setting | Value |
|---|---|
| Application name / slug | `Printer Logs` / `printer-logs` |
| Launch URL | `https://printerlogs.example.gov` |
| Provider type | **Proxy Provider** |
| Mode | **Forward auth (single application)** |
| External host | `https://printerlogs.example.gov` |
| Authorization flow | `default-provider-authorization-implicit-consent` |
| Unauthenticated Paths | leave empty for now (we'll add any printer/script upload endpoints if they break) |
| Bindings | `ICT-Staff` |

Then: **Applications → Outposts → authentik Embedded Outpost → add "Printer Logs" → Update.**

**Send me back:** the **Nginx Proxy Manager** snippet from the provider's **Setup / Instructions** tab (I'll paste it into NPM), and the internal address of the outpost/Authentik that NPM should use (e.g. `http://<authentik-ip>:9000`).

---

## Summary — what I need back

| Service | Values |
|---|---|
| All | Exact AD group names (admin + per service) |
| Systems Hub | Issuer · Client ID · Client Secret 🔒 |
| Nextcloud | Issuer · Client ID · Client Secret 🔒 · how users log in today |
| Printer Logs | NPM snippet · Authentik internal address for NPM |

🔒 Send secrets through our password manager only — not email or chat.

Coming later, one at a time: Systems Hub Android app, Moodle, NetBox, MeshCentral, GLPI, Oracle APEX, TriniHub, ICT Equipment Tracker, Xiao. Same pattern: one Application per service + AD group bindings.
