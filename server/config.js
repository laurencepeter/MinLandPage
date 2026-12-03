import path from "node:path";

const env = process.env;
const isProd = env.NODE_ENV === "production";

const allowInsecure = env.OIDC_ALLOW_INSECURE === "1";
if (allowInsecure && isProd) {
  throw new Error("OIDC_ALLOW_INSECURE=1 is for local testing only and is refused when NODE_ENV=production");
}

// Problems that disable sign-in but never stop the server, so the container stays healthy
// and the sign-in page can say exactly what's missing.
const setupIssues = [];

// PUBLIC_URL: explicit setting, else the https domain assigned to this app in Coolify (COOLIFY_URL/COOLIFY_FQDN).
function resolvePublicUrl() {
  const explicit = env.PUBLIC_URL?.trim();
  if (explicit) return { value: explicit, source: "PUBLIC_URL" };
  const fromCoolify = [env.COOLIFY_URL, env.COOLIFY_FQDN]
    .flatMap((v) => (v || "").split(","))
    .map((v) => v.trim())
    .filter(Boolean)
    .map((v) => (/^https?:\/\//.test(v) ? v : `https://${v}`))
    .find((v) => v.startsWith("https://") && !/\.sslip\.io(?::|\/|$)/.test(v)); // ignore Coolify's auto test domains
  if (fromCoolify) return { value: fromCoolify, source: "Coolify domain" };
  return { value: null, source: null };
}

const resolved = resolvePublicUrl();
let publicUrl;
try {
  publicUrl = resolved.value ? new URL(resolved.value) : null;
} catch {
  setupIssues.push("PUBLIC_URL is not a valid URL");
}
if (!publicUrl && isProd && !setupIssues.length) setupIssues.push("PUBLIC_URL is not set");
if (publicUrl && isProd && publicUrl.protocol !== "https:") {
  setupIssues.push("PUBLIC_URL must start with https://");
}
const setupMode = isProd && setupIssues.length > 0;
if (!publicUrl || setupMode) publicUrl = new URL(isProd ? "https://setup.invalid" : "http://localhost:3000");

// Web sign-in (Authentik). If any value is missing the hub still starts, so the deployment can be
// verified first; sign-in then shows "not configured" until the three values are set.
const oidcVars = ["OIDC_ISSUER", "OIDC_CLIENT_ID", "OIDC_CLIENT_SECRET"];
const oidcMissing = oidcVars.filter((n) => !env[n]?.trim());
if (oidcMissing.length) setupIssues.push(`${oidcMissing.join(", ")} not set`);

// Optional: Authentik on the internal network, relayed by RDLG Apps at /sso/ (see server/sso.js).
let sso = null;
const internalAuthentik = env.AUTHENTIK_INTERNAL_URL?.trim();
if (internalAuthentik && !setupMode) {
  try {
    const internal = new URL(internalAuthentik);
    if (!/^https?:$/.test(internal.protocol)) throw new Error("must be http:// or https://");
    let allowExtra = null;
    if (env.SSO_ALLOW_EXTRA?.trim()) allowExtra = new RegExp(env.SSO_ALLOW_EXTRA.trim());
    // Mode follows the issuer: ".../sso/application/o/..." → Authentik served under /sso/ (AUTHENTIK_WEB__PATH=/sso/);
    // otherwise Authentik stays at its normal paths and those are relayed at the root of PUBLIC_URL.
    const issuerPath = (() => { try { return new URL(env.OIDC_ISSUER?.trim() || "").pathname; } catch { return ""; } })();
    const prefix = issuerPath === "/sso" || issuerPath.startsWith("/sso/") ? "/sso/" : "/";
    sso = { internal, allowExtra, prefix };
  } catch (err) {
    setupIssues.push(`AUTHENTIK_INTERNAL_URL / SSO_ALLOW_EXTRA invalid (${err.message})`);
  }
}
if (sso && env.OIDC_ISSUER?.trim() && !env.OIDC_ISSUER.trim().startsWith(publicUrl.origin + "/")) {
  setupIssues.push(`OIDC_ISSUER should start with ${publicUrl.origin}/ when AUTHENTIK_INTERNAL_URL is set (e.g. ${publicUrl.origin}/application/o/rdlg-apps/)`);
}

export const config = {
  isProd,
  setupMode,
  setupIssues,
  publicUrlSource: setupMode ? null : resolved.source,
  port: Number(env.PORT) || 3000,
  publicUrl,
  origin: publicUrl.origin,
  secureCookies: publicUrl.protocol === "https:",
  dataDir: path.resolve(env.DATA_DIR || "./data"),
  sessionTtlMs: (Number(env.SESSION_TTL_HOURS) || 8) * 3600_000,
  adminGroup: env.ADMIN_GROUP?.trim() || "authentik Admins",
  webDir: path.resolve(env.WEB_DIR || "./app/build/web"),
  // Service status checks (0 disables). AUTHENTIK_URL defaults to the OIDC issuer's origin.
  statusIntervalMs: Math.max(0, Number(env.STATUS_INTERVAL_SECONDS ?? 60)) * 1000,
  authentikUrl: env.AUTHENTIK_URL?.trim() || null,
  oidcMissing,
  sso,
  oidc: oidcMissing.length || setupMode
    ? null
    : {
        issuer: new URL(env.OIDC_ISSUER.trim()),
        clientId: env.OIDC_CLIENT_ID.trim(),
        clientSecret: env.OIDC_CLIENT_SECRET.trim(),
        scope: env.OIDC_SCOPE?.trim() || "openid profile email",
        allowInsecure,
      },
  // Optional: native mobile app (Authentik public client). Both must be set to enable bearer tokens.
  mobile:
    !setupMode && env.MOBILE_OIDC_ISSUER?.trim() && env.MOBILE_OIDC_CLIENT_ID?.trim()
      ? { issuer: new URL(env.MOBILE_OIDC_ISSUER.trim()), clientId: env.MOBILE_OIDC_CLIENT_ID.trim(), allowInsecure }
      : null,
};
