import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Display & accessibility preferences, stored per device.
class Prefs extends ChangeNotifier {
  Prefs._(this._sp);
  static Future<Prefs> load() async => Prefs._(await SharedPreferences.getInstance());

  final SharedPreferences _sp;

  static final textScales = <double, String>{1.0: 'Default', 1.15: 'Large', 1.3: 'Larger', 1.5: 'Largest'};

  ThemeMode get themeMode => ThemeMode.values.firstWhere((m) => m.name == _sp.getString('theme'), orElse: () => ThemeMode.system);
  double get textScale => _sp.getDouble('textScale') ?? 1.0;
  bool get highContrast => _sp.getBool('contrast') ?? false;
  bool get extraSpacing => _sp.getBool('spacing') ?? false;
  bool get underlineLinks => _sp.getBool('underline') ?? false;
  bool get largeFocus => _sp.getBool('focus') ?? false;
  bool get reduceMotion => _sp.getBool('motion') ?? false;

  Future<void> setThemeMode(ThemeMode m) => _set(() => _sp.setString('theme', m.name));
  Future<void> setTextScale(double v) => _set(() => _sp.setDouble('textScale', v));
  Future<void> setHighContrast(bool v) => _set(() => _sp.setBool('contrast', v));
  Future<void> setExtraSpacing(bool v) => _set(() => _sp.setBool('spacing', v));
  Future<void> setUnderlineLinks(bool v) => _set(() => _sp.setBool('underline', v));
  Future<void> setLargeFocus(bool v) => _set(() => _sp.setBool('focus', v));
  Future<void> setReduceMotion(bool v) => _set(() => _sp.setBool('motion', v));

  ThemeMode get nextThemeMode => switch (themeMode) {
        ThemeMode.system => ThemeMode.light,
        ThemeMode.light => ThemeMode.dark,
        ThemeMode.dark => ThemeMode.system,
      };

  Future<void> reset() async {
    for (final k in ['textScale', 'contrast', 'spacing', 'underline', 'focus', 'motion']) {
      await _sp.remove(k);
    }
    notifyListeners();
  }

  Future<void> _set(Future<bool> Function() write) async {
    await write();
    notifyListeners();
  }
}
