import 'package:flutter/material.dart';

import 'prefs.dart';

/// Design tokens (same palette as the original web design).
@immutable
class HubColors extends ThemeExtension<HubColors> {
  const HubColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.danger,
    required this.ok,
    required this.tile,
    required this.borderWidth,
  });

  final Color bg, surface, surface2, border, text, muted, accent, onAccent, danger, ok, tile;
  final double borderWidth;

  static const light = HubColors(
    bg: Color(0xFFF6F7F9), surface: Color(0xFFFFFFFF), surface2: Color(0xFFF1F3F6), border: Color(0xFFE3E6EB),
    text: Color(0xFF14171C), muted: Color(0xFF646B76), accent: Color(0xFF2563EB), onAccent: Color(0xFFFFFFFF),
    danger: Color(0xFFDC2626), ok: Color(0xFF16A34A), tile: Color(0xFFF1F3F6), borderWidth: 1,
  );
  static const dark = HubColors(
    bg: Color(0xFF0E1116), surface: Color(0xFF161A21), surface2: Color(0xFF1D222B), border: Color(0xFF262C36),
    text: Color(0xFFE7EAEE), muted: Color(0xFF8B939F), accent: Color(0xFF60A5FA), onAccent: Color(0xFF0B1220),
    danger: Color(0xFFF87171), ok: Color(0xFF4ADE80), tile: Color(0xFFF3F4F6), borderWidth: 1,
  );
  static const lightContrast = HubColors(
    bg: Color(0xFFFFFFFF), surface: Color(0xFFFFFFFF), surface2: Color(0xFFE5E7EB), border: Color(0xFF4B5563),
    text: Color(0xFF000000), muted: Color(0xFF1F2937), accent: Color(0xFF1D4ED8), onAccent: Color(0xFFFFFFFF),
    danger: Color(0xFFB91C1C), ok: Color(0xFF15803D), tile: Color(0xFFF1F3F6), borderWidth: 2,
  );
  static const darkContrast = HubColors(
    bg: Color(0xFF000000), surface: Color(0xFF0A0A0A), surface2: Color(0xFF1F2937), border: Color(0xFF9CA3AF),
    text: Color(0xFFFFFFFF), muted: Color(0xFFE5E7EB), accent: Color(0xFF93C5FD), onAccent: Color(0xFF0B1220),
    danger: Color(0xFFFCA5A5), ok: Color(0xFF86EFAC), tile: Color(0xFFF3F4F6), borderWidth: 2,
  );

  @override
  HubColors copyWith() => this;

  @override
  HubColors lerp(HubColors? other, double t) => t < .5 || other == null ? this : other;
}

extension HubTheme on BuildContext {
  HubColors get hub => Theme.of(this).extension<HubColors>()!;
}

TextTheme _spaced(TextTheme t) {
  TextStyle? s(TextStyle? x) => x?.copyWith(letterSpacing: .6, wordSpacing: 2, height: 1.6);
  return t.copyWith(
    displayLarge: s(t.displayLarge), displayMedium: s(t.displayMedium), displaySmall: s(t.displaySmall),
    headlineLarge: s(t.headlineLarge), headlineMedium: s(t.headlineMedium), headlineSmall: s(t.headlineSmall),
    titleLarge: s(t.titleLarge), titleMedium: s(t.titleMedium), titleSmall: s(t.titleSmall),
    bodyLarge: s(t.bodyLarge), bodyMedium: s(t.bodyMedium), bodySmall: s(t.bodySmall),
    labelLarge: s(t.labelLarge), labelMedium: s(t.labelMedium), labelSmall: s(t.labelSmall),
  );
}

ThemeData buildTheme(Brightness brightness, Prefs prefs) {
  final dark = brightness == Brightness.dark;
  final c = prefs.highContrast ? (dark ? HubColors.darkContrast : HubColors.lightContrast) : (dark ? HubColors.dark : HubColors.light);
  final radius = BorderRadius.circular(10);
  final focusWidth = prefs.largeFocus ? 4.0 : 2.0;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.danger,
    onError: Colors.white,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.muted,
    outline: c.border,
    outlineVariant: c.border,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface2,
    surfaceContainerHighest: c.surface2,
  );

  var theme = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Atkinson',
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    dividerColor: c.border,
    extensions: [c],
    splashFactory: prefs.reduceMotion ? NoSplash.splashFactory : InkSparkle.constantTurbulenceSeedSplashFactory,
    pageTransitionsTheme: prefs.reduceMotion
        ? const PageTransitionsTheme(builders: {
            TargetPlatform.android: _NoTransition(),
            TargetPlatform.iOS: _NoTransition(),
            TargetPlatform.linux: _NoTransition(),
            TargetPlatform.macOS: _NoTransition(),
            TargetPlatform.windows: _NoTransition(),
            TargetPlatform.fuchsia: _NoTransition(),
          })
        : null,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: TextStyle(color: c.muted),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.border, width: c.borderWidth)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.border, width: c.borderWidth)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.accent, width: focusWidth)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: 'Atkinson', fontWeight: FontWeight.w700, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: const Size(48, 44),
        side: BorderSide(color: c.border, width: c.borderWidth),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.text,
        minimumSize: const Size(44, 44),
        side: BorderSide(color: c.border, width: c.borderWidth),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.text,
      contentTextStyle: TextStyle(color: c.bg, fontFamily: 'Atkinson', fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: c.surface, indicatorColor: c.accent.withValues(alpha: .18)),
    tabBarTheme: TabBarThemeData(labelColor: c.text, unselectedLabelColor: c.muted, indicatorColor: c.accent, dividerColor: c.border),
    switchTheme: SwitchThemeData(
      // Off state must stay clearly visible (WCAG 1.4.11 non-text contrast).
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onAccent : c.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.surface2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.muted),
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface, showDragHandle: true),
    focusColor: c.accent.withValues(alpha: .18),
  );

  theme = theme.copyWith(textTheme: theme.textTheme.apply(bodyColor: c.text, displayColor: c.text));
  if (prefs.extraSpacing) theme = theme.copyWith(textTheme: _spaced(theme.textTheme));
  return theme;
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> b, Widget child) => child;
}
