# Request to the Authentik administrator

**Design:** Authentik stays **internal-only**. No DNS record and no reverse-proxy entry for Authentik. Staff only ever see **https://rdlgapps.gov.tt**; RDLG Apps relays the sign-in screens to Authentik on the internal network and blocks the admin console. Taking RDLG Apps down closes every public way in.

```
Browser ──HTTPS──► NPM (DMZ) ──► RDLG Apps VM :3000 ──(internal)──► Authentik VM :9000
                                   /sso/... = login, logout, MFA only (admin console blocked)
```

---

## 1. Authentik server settings (one-time)

**No change is required** — RDLG Apps relays Authentik's normal paths (`/if/flow/`, `/application/o/`, `/static/`, …) and blocks the admin console.

*Optional:* to keep Authentik's paths separate under `/sso/`, set `AUTHENTIK_WEB__PATH=/sso/` (server and worker) and restart; RDLG Apps then uses `…/sso/application/o/rdlg-apps/` as the issuer. Any other app already using Authentik would need `/sso/` added to its Authentik addresses.

- Authentik must trust the RDLG Apps VM's forwarded headers. The default trusted ranges cover private networks (10.x, 172.16–31.x, 192.168.x). If the RDLG Apps VM is outside those, add it: `AUTHENTIK_LISTEN__TRUSTED_PROXY_CIDRS=<rdlg-apps-vm-ip>/32` (plus the defaults you still need).

**Firewall:** Authentik's port **9000** accepts connections **only from the RDLG Apps VM** (and admins on the internal network). Authentik needs outbound access to the AD domain controllers (LDAPS 636).

**Branding (optional, recommended):** System → **Brands** → Create: Domain `rdlgapps.gov.tt`, Title `RDLG Apps`, our logo/favicon. Users then see an "RDLG Apps" sign-in page.

---

## 2. Application for RDLG Apps

Applications → **Create with Provider** → OAuth2/OpenID Provider:

| Setting | Value |
|---|---|
| Name / slug | `RDLG Apps` / `rdlg-apps` |
| Launch URL | `https://rdlgapps.gov.tt` |
| Authorization flow | `default-provider-authorization-implicit-consent` |
| Client type | **Confidential** |
| Redirect URI (Strict) | `https://rdlgapps.gov.tt/auth/callback` |
| Signing key | authentik Self-signed Certificate (or ours) — must be set |
| Scopes | `openid`, `email`, `profile` (profile must include **groups**) |
| Bindings | AD group(s) allowed to sign in (e.g. all staff) |

Seen through RDLG Apps, the provider's **Issuer** is `https://rdlgapps.gov.tt/application/o/rdlg-apps/`
(`…/sso/application/o/rdlg-apps/` if the optional `/sso/` setting is used).

---

## 3. Groups

| Purpose | AD group (send exact names) |
|---|---|
| RDLG Apps administrators | e.g. `Hub-Admins` |
| Per-app access | e.g. `ICT-Staff`, `Nextcloud-Users` |

LDAP source: **Sync users** and **Sync groups** both on.

---

## 4. Please send back

| Item | Example |
|---|---|
| Authentik **version** | `2025.x` |
| Authentik **internal address** | `http://10.0.0.5:9000` |
| **Client ID** | from the RDLG Apps provider |
| **Client Secret** 🔒 | via password manager only |
| **Admin group** name | `Hub-Admins` |

---

## Later: other services

- **Nextcloud** (own DNS name): its "Log in with Authentik" uses
  `https://rdlgapps.gov.tt/application/o/nextcloud/.well-known/openid-configuration` — Authentik still stays internal. Provider + redirect URIs as in `docs/SERVICES.md`.
- **Printer Logs, TriniHub, ICT Tracker:** will be reached **through** RDLG Apps (`rdlgapps.gov.tt/apps/...`) — no DNS, no Authentik proxy provider needed. Access per AD group is set in RDLG Apps.
