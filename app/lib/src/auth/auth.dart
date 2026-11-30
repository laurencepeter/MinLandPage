import '../api.dart';
import 'auth_mobile.dart' if (dart.library.js_interop) 'auth_web.dart' as impl;

/// Sign-in strategy. Web uses the hub's server-side session (cookie, tokens never reach the browser);
/// Android uses AppAuth (authorization code + PKCE) against Authentik and sends bearer tokens.
abstract class AuthService {
  /// True if there may be a session to resume (the caller confirms with /api/me).
  Future<bool> restore();

  /// Starts sign-in. On web this navigates away to Authentik.
  Future<void> signIn();

  /// Ends the hub session and the Authentik session where possible.
  Future<void> signOut();

  /// Headers to attach to API calls.
  Future<Map<String, String>> headers();
}

AuthService createAuthService(HubApi api) => impl.create(api);
