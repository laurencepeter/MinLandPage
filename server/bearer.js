import crypto from "node:crypto";
import * as oidc from "openid-client";
import { createRemoteJWKSet, jwtVerify, customFetch as joseCustomFetch } from "jose";
import { createInternalFetch } from "./sso.js";

// Bearer-token auth for the native mobile app (Authentik public client + PKCE).
// Tokens are verified locally against the provider's JWKS with issuer AND audience checks,
// so a token minted for another Authentik application can't be replayed against the hub.
export function createBearerAuth(config) {
  const m = config.mobile;
  if (!m) return null;

  let ctx = null;
  const internalFetch = createInternalFetch(config);
  function getCtx() {
    ctx ??= oidc
      .discovery(m.issuer, m.clientId, undefined, oidc.None(), {
        ...(m.allowInsecure ? { execute: [oidc.allowInsecureRequests] } : {}),
        ...(internalFetch ? { [oidc.customFetch]: internalFetch } : {}),
      })
      .then((cfg) => {
        const meta = cfg.serverMetadata();
        const jwks = createRemoteJWKSet(new URL(meta.jwks_uri), internalFetch ? { [joseCustomFetch]: internalFetch } : undefined);
        return { cfg, meta, jwks };
      })
      .catch((err) => {
        ctx = null;
        throw err;
      });
    return ctx;
  }

  const cache = new Map(); // sha256(token) -> { user, exp }
  const hash = (t) => crypto.createHash("sha256").update(t).digest("hex");

  async function verify(token) {
    if (!token || token.length > 8192) return null;
    const key = hash(token);
    const hit = cache.get(key);
    if (hit && hit.exp > Date.now()) return hit.user;

    const { cfg, meta, jwks } = await getCtx();
    let payload;
    try {
      ({ payload } = await jwtVerify(token, jwks, {
        issuer: meta.issuer,
        audience: m.clientId,
        algorithms: ["RS256", "RS384", "RS512", "ES256", "ES384", "ES512", "PS256"],
        clockTolerance: 30,
      }));
    } catch {
      return null;
    }

    let groups = Array.isArray(payload.groups) ? payload.groups : null;
    let info = {};
    if (!groups || !payload.name) {
      try {
        info = await oidc.fetchUserInfo(cfg, token, payload.sub);
      } catch {
        /* use token claims only */
      }
      groups ??= Array.isArray(info.groups) ? info.groups : [];
    }

    const user = {
      sub: payload.sub,
      name: payload.name || info.name || payload.preferred_username || info.preferred_username || "User",
      email: payload.email || info.email || "",
      groups: groups.filter((g) => typeof g === "string").slice(0, 200),
    };
    user.isAdmin = user.groups.includes(config.adminGroup);

    if (cache.size > 2000) cache.clear();
    cache.set(key, { user, exp: Math.min(Date.now() + 60_000, (payload.exp ?? 0) * 1000) });
    return user;
  }

  return {
    verify,
    publicConfig: { issuer: m.issuer.href, clientId: m.clientId, scope: "openid profile email offline_access" },
  };
}
