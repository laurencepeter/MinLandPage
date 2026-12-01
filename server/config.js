import path from "node:path";

const env = process.env;
const isProd = env.NODE_ENV === "production";

function required(name) {
  const v = env[name]?.trim();
  if (!v) throw new Error(`Missing required environment variable ${name}`);
  return v;
}

const publicUrl = new URL(env.PUBLIC_URL?.trim() || (isProd ? required("PUBLIC_URL") : "http://localhost:3000"));
const allowInsecure = env.OIDC_ALLOW_INSECURE === "1";

if (allowInsecure && isProd) {
  throw new Error("OIDC_ALLOW_INSECURE=1 is for local testing only and is refused when NODE_ENV=production");
}
if (isProd && publicUrl.protocol !== "https:") {
  throw new Error("PUBLIC_URL must be https:// in production");
}

// Web sign-in (Authentik). If any value is missing the hub still starts, so the deployment can be
// verified first; sign-in then shows "not configured" until the three values are set.
const oidcVars = ["OIDC_ISSUER", "OIDC_CLIENT_ID", "OIDC_CLIENT_SECRET"];
const oidcMissing = oidcVars.filter((n) => !env[n]?.trim());

export const config = {
  isProd,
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
  oidc: oidcMissing.length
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
    env.MOBILE_OIDC_ISSUER?.trim() && env.MOBILE_OIDC_CLIENT_ID?.trim()
      ? { issuer: new URL(env.MOBILE_OIDC_ISSUER.trim()), clientId: env.MOBILE_OIDC_CLIENT_ID.trim(), allowInsecure }
      : null,
};
