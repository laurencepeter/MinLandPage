import * as oidc from "openid-client";
import { createInternalFetch } from "./sso.js";

const LOGIN_TTL_MS = 10 * 60_000;

// Only same-site relative paths are allowed as post-login redirects (no open redirect).
const safeReturnTo = (v) =>
  typeof v === "string" && /^\/(?![/\\])[^\s]*$/.test(v) && v.length < 512 ? v : "/";

export function createAuth({ config, sessions }) {
  const redirectUri = new URL("/auth/callback", config.publicUrl).href;
  let discovered = null;
  const internalFetch = createInternalFetch(config);

  function getClient() {
    if (!config.oidc) return Promise.reject(new Error("OIDC not configured"));
    discovered ??= oidc
      .discovery(
        config.oidc.issuer,
        config.oidc.clientId,
        config.oidc.clientSecret,
        undefined,
        {
          ...(config.oidc.allowInsecure ? { execute: [oidc.allowInsecureRequests] } : {}),
          ...(internalFetch ? { [oidc.customFetch]: internalFetch } : {}),
        }
      )
      .catch((err) => {
        discovered = null; // retry on next request instead of caching the failure
        throw err;
      });
    return discovered;
  }

  // If Authentik is down, the hub stays up and tells the user instead of erroring.
  async function clientOrRedirect(res) {
    try {
      return await getClient();
    } catch (err) {
      console.warn("Authentik unreachable:", err.code || err.name, err.message);
      res.redirect(303, "/login?error=unavailable");
      return null;
    }
  }

  async function login(req, res) {
    if (!config.oidc) return res.redirect(303, "/login?error=notconfigured");
    const client = await clientOrRedirect(res);
    if (!client) return;
    const pkceVerifier = oidc.randomPKCECodeVerifier();
    const state = oidc.randomState();
    const nonce = oidc.randomNonce();

    sessions.start(req, res, { pending: { pkceVerifier, state, nonce, returnTo: safeReturnTo(req.query.returnTo) } }, LOGIN_TTL_MS);

    const url = oidc.buildAuthorizationUrl(client, {
      redirect_uri: redirectUri,
      scope: config.oidc.scope,
      code_challenge: await oidc.calculatePKCECodeChallenge(pkceVerifier),
      code_challenge_method: "S256",
      state,
      nonce,
    });
    res.redirect(303, url.href);
  }

  async function callback(req, res) {
    if (!config.oidc) return res.redirect(303, "/login?error=notconfigured");
    const pending = sessions.get(req)?.pending;
    if (!pending) return res.redirect(303, "/login?error=expired");

    const client = await clientOrRedirect(res);
    if (!client) return;
    let tokens;
    try {
      tokens = await oidc.authorizationCodeGrant(client, new URL(req.originalUrl, config.publicUrl), {
        pkceCodeVerifier: pending.pkceVerifier,
        expectedState: pending.state,
        expectedNonce: pending.nonce,
        idTokenExpected: true,
      });
    } catch (err) {
      console.warn("OIDC callback failed:", err.code || err.name, err.message);
      sessions.destroy(req, res);
      return res.redirect(303, "/login?error=denied");
    }

    const claims = tokens.claims();
    let info = {};
    try {
      info = await oidc.fetchUserInfo(client, tokens.access_token, claims.sub);
    } catch {
      /* fall back to ID token claims */
    }
    const groups = [info.groups, claims.groups].find(Array.isArray) ?? [];

    const user = {
      sub: claims.sub,
      name: info.name || claims.name || info.preferred_username || claims.preferred_username || "User",
      email: info.email || claims.email || "",
      groups: groups.filter((g) => typeof g === "string").slice(0, 200),
    };
    user.isAdmin = user.groups.includes(config.adminGroup);

    sessions.start(req, res, { user, idToken: tokens.id_token });
    res.redirect(303, pending.returnTo);
  }

  async function logout(req, res) {
    const s = sessions.get(req);
    sessions.destroy(req, res);
    let redirect = "/login";
    try {
      const client = await getClient();
      if (s?.idToken && client.serverMetadata().end_session_endpoint) {
        redirect = oidc.buildEndSessionUrl(client, {
          id_token_hint: s.idToken,
          post_logout_redirect_uri: new URL("/login", config.publicUrl).href,
        }).href;
      }
    } catch {
      /* IdP unreachable: local logout still happened */
    }
    res.json({ redirect });
  }

  return { login, callback, logout };
}
