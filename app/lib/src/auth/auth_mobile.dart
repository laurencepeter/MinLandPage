import 'dart:async';

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api.dart';
import '../config.dart';
import 'auth.dart';

AuthService create(HubApi api) => _MobileAuth(api);

/// Native sign-in with Authentik via AppAuth (system browser / Custom Tab, PKCE).
/// Tokens live only in the Android Keystore-backed secure storage.
class _MobileAuth implements AuthService {
  _MobileAuth(this.api);

  final HubApi api;
  final FlutterAppAuth _appAuth = const FlutterAppAuth();
  final FlutterSecureStorage _store = const FlutterSecureStorage();

  String? _access;
  String? _refresh;
  String? _idToken;
  DateTime? _expiry;
  Map<String, dynamic>? _cfg;
  Future<void>? _refreshing;

  static const _kAccess = 'hub.access', _kRefresh = 'hub.refresh', _kId = 'hub.id', _kExp = 'hub.exp';

  Future<Map<String, dynamic>> _config() async {
    if (_cfg != null) return _cfg!;
    final res = await api.get('/api/config');
    final mobile = res is Map ? res['mobile'] : null;
    if (mobile is! Map) {
      throw ApiException(503, 'Mobile sign-in isn\'t enabled on the hub yet (MOBILE_OIDC_* settings).');
    }
    return _cfg = mobile.cast<String, dynamic>();
  }

  String _discovery(Map<String, dynamic> c) {
    final issuer = c['issuer'] as String;
    return '${issuer.endsWith('/') ? issuer : '$issuer/'}.well-known/openid-configuration';
  }

  List<String> _scopes(Map<String, dynamic> c) => ((c['scope'] as String?) ?? 'openid profile email offline_access').split(' ');

  Future<void> _save(TokenResponse r) async {
    _access = r.accessToken;
    _refresh = r.refreshToken ?? _refresh;
    _idToken = r.idToken ?? _idToken;
    _expiry = r.accessTokenExpirationDateTime;
    await _store.write(key: _kAccess, value: _access);
    await _store.write(key: _kRefresh, value: _refresh);
    await _store.write(key: _kId, value: _idToken);
    await _store.write(key: _kExp, value: _expiry?.toIso8601String());
  }

  Future<void> _clear() async {
    _access = _refresh = _idToken = null;
    _expiry = null;
    await _store.deleteAll();
  }

  @override
  Future<bool> restore() async {
    _access = await _store.read(key: _kAccess);
    _refresh = await _store.read(key: _kRefresh);
    _idToken = await _store.read(key: _kId);
    _expiry = DateTime.tryParse(await _store.read(key: _kExp) ?? '');
    return _access != null || _refresh != null;
  }

  Future<void> _refreshTokens() {
    return _refreshing ??= () async {
      try {
        final c = await _config();
        final r = await _appAuth.token(TokenRequest(
          c['clientId'] as String,
          AppConfig.redirectUrl,
          discoveryUrl: _discovery(c),
          refreshToken: _refresh,
          scopes: _scopes(c),
        ));
        await _save(r);
      } catch (_) {
        await _clear();
      } finally {
        _refreshing = null;
      }
    }();
  }

  @override
  Future<Map<String, String>> headers() async {
    final soon = DateTime.now().add(const Duration(seconds: 60));
    if (_refresh != null && (_access == null || (_expiry != null && _expiry!.isBefore(soon)))) {
      await _refreshTokens();
    }
    return _access == null ? const {} : {'Authorization': 'Bearer $_access'};
  }

  @override
  Future<void> signIn() async {
    final c = await _config();
    try {
      final r = await _appAuth.authorizeAndExchangeCode(AuthorizationTokenRequest(
        c['clientId'] as String,
        AppConfig.redirectUrl,
        discoveryUrl: _discovery(c),
        scopes: _scopes(c),
      ));
      await _save(r);
    } on FlutterAppAuthUserCancelledException {
      throw ApiException(0, 'Sign-in was cancelled.');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(0, 'Sign-in failed. Please try again.');
    }
  }

  @override
  Future<void> signOut() async {
    final idToken = _idToken;
    await _clear();
    try {
      final c = await _config();
      await _appAuth.endSession(EndSessionRequest(
        idTokenHint: idToken,
        postLogoutRedirectUrl: AppConfig.redirectUrl,
        discoveryUrl: _discovery(c),
      ));
    } catch (_) {
      // Local sign-out already done; Authentik session may persist until it expires.
    }
  }
}
