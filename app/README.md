# Systems Hub — Flutter app

Android + web client for Systems Hub. See the repository README for setup.

```bash
flutter pub get
flutter analyze && flutter test
flutter build web --release --csp --no-web-resources-cdn      # served by ../server
flutter build apk --release --dart-define=HUB_URL=https://hub.example.gov --dart-define=APP_ID=gov.ministry.hub
```

- `lib/src/auth/` — web (server session) vs Android (AppAuth + PKCE) sign-in
- `lib/src/screens/` — login, dashboard, admin
- `lib/src/theme.dart` — design tokens, high-contrast palettes
