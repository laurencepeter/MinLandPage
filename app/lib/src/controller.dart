import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'api.dart';
import 'auth/auth.dart';
import 'models.dart';
import 'prefs.dart';

enum Phase { loading, signedOut, signedIn }

/// App-wide state: session, branding and the user's links.
class HubController extends ChangeNotifier {
  HubController({required this.api, required this.prefs}) : auth = createAuthService(api) {
    api.authHeaders = auth.headers;
    api.onUnauthorized = _sessionEnded;
  }

  final HubApi api;
  final Prefs prefs;
  final AuthService auth;

  Phase phase = Phase.loading;
  Me? me;
  Branding branding = const Branding();
  LinksData? links;
  String? loginError;
  bool signingIn = false;
  /// Setting names the server reports as missing (empty when sign-in is configured).
  List<String> setupIssues = const [];

  Future<void> start() async {
    if (kIsWeb) {
      final err = Uri.base.queryParameters['error'];
      loginError = switch (err) {
        'denied' => 'Sign-in failed or was cancelled. Try again.',
        'expired' => 'Your sign-in took too long. Try again.',
        'unavailable' => 'Authentik can\'t be reached right now, so sign-in is unavailable. Try again in a few minutes.',
        'notconfigured' => 'Sign-in isn\'t set up yet. An administrator needs to add the Authentik settings (OIDC_ISSUER, OIDC_CLIENT_ID, OIDC_CLIENT_SECRET).',
        _ => null,
      };
    }
    await loadBranding();
    await _loadSetup();
    if (await auth.restore() && await _loadSession()) {
      phase = Phase.signedIn;
    } else {
      phase = Phase.signedOut;
    }
    notifyListeners();
  }

  Future<void> loadBranding() async {
    try {
      branding = Branding.fromJson((await api.get('/api/branding')) as Map<String, dynamic>);
    } catch (_) {/* keep defaults */}
    notifyListeners();
  }

  Future<void> _loadSetup() async {
    try {
      final res = await api.get('/api/config', quiet401: true);
      if (res is Map && res['signIn'] == false && kIsWeb) {
        setupIssues = (res['setupIssues'] as List? ?? const []).whereType<String>().toList();
        if (setupIssues.isNotEmpty) loginError = null; // the setup notice explains it
      }
    } catch (_) {/* offline: the sign-in attempt will report it */}
  }

  Future<bool> _loadSession() async {
    try {
      me = Me.fromJson((await api.get('/api/me', quiet401: true)) as Map<String, dynamic>);
      await refreshLinks();
      return true;
    } catch (_) {
      me = null;
      return false;
    }
  }

  Future<void> refreshLinks() async {
    links = LinksData.fromJson((await api.get('/api/links')) as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> signIn() async {
    loginError = null;
    signingIn = true;
    notifyListeners();
    try {
      await auth.signIn(); // web navigates away here
      if (!kIsWeb) {
        if (await _loadSession()) {
          phase = Phase.signedIn;
        } else {
          loginError = 'Signed in, but the hub couldn\'t verify your account. Contact an administrator.';
        }
      }
    } on ApiException catch (e) {
      loginError = e.message;
    } catch (_) {
      loginError = 'Sign-in failed. Please try again.';
    } finally {
      signingIn = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await auth.signOut();
    _sessionEnded();
  }

  void _sessionEnded() {
    if (phase == Phase.signedOut) return;
    me = null;
    links = null;
    phase = Phase.signedOut;
    notifyListeners();
  }
}

/// Makes the controller and prefs available to the widget tree.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.controller, required super.child});
  final HubController controller;

  static HubController of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.controller;

  @override
  bool updateShouldNotify(AppScope old) => old.controller != controller;
}
