import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import 'auth.dart';

AuthService create(HubApi api) => _WebAuth(api);

/// Backend-for-frontend: the hub server runs the OIDC flow and keeps tokens server-side.
class _WebAuth implements AuthService {
  _WebAuth(this.api);
  final HubApi api;

  @override
  Future<bool> restore() async => true; // cookie (if any) is checked via /api/me

  @override
  Future<void> signIn() async {
    await launchUrl(api.url('/auth/login'), webOnlyWindowName: '_self');
  }

  @override
  Future<void> signOut() async {
    String target = '/login';
    try {
      final res = await api.post('/auth/logout');
      if (res is Map && res['redirect'] is String) target = res['redirect'] as String;
    } catch (_) {}
    await launchUrl(api.base.resolve(target), webOnlyWindowName: '_self');
  }

  @override
  Future<Map<String, String>> headers() async => const {};
}
