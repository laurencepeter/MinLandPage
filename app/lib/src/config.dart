import 'package:flutter/foundation.dart';

/// Where the hub API lives.
/// - Web: the same origin that served the app (cookie session, no CORS).
/// - Mobile: set at build time: `--dart-define=HUB_URL=https://hub.example.gov`.
class AppConfig {
  static const String _hubUrl = String.fromEnvironment('HUB_URL', defaultValue: 'https://hub.example.gov');

  /// Android applicationId; also the OAuth redirect scheme (must be lowercase).
  static const String appId = String.fromEnvironment('APP_ID', defaultValue: 'gov.ministry.hub');

  static Uri get hubBase => kIsWeb ? Uri.base.replace(path: '/', query: null, fragment: null) : Uri.parse(_hubUrl);

  static String get redirectUrl => '$appId:/oauth2redirect';
}
