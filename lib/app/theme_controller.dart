import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemePreference {
  system,
  light,
  dark;

  String get storageValue => name;

  ThemeMode get themeMode => switch (this) {
    AppThemePreference.system => ThemeMode.system,
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
  };

  String get label => switch (this) {
    AppThemePreference.system => 'System default',
    AppThemePreference.light => 'Light',
    AppThemePreference.dark => 'Dark',
  };
}

class ThemeController extends ChangeNotifier {
  ThemeController._(this._preferences, this._preference);

  static const _storageKey = 'paladia.theme_preference';

  final SharedPreferences? _preferences;
  AppThemePreference _preference;

  AppThemePreference get preference => _preference;
  ThemeMode get themeMode => _preference.themeMode;

  static Future<ThemeController> load() async {
    final preferences = await SharedPreferences.getInstance();
    final storedValue = preferences.getString(_storageKey);
    final preference = AppThemePreference.values.firstWhere(
      (value) => value.storageValue == storedValue,
      orElse: () => AppThemePreference.dark,
    );
    return ThemeController._(preferences, preference);
  }

  /// Used for widget previews and tests that do not initialise local storage.
  factory ThemeController.preview({
    AppThemePreference preference = AppThemePreference.dark,
  }) {
    return ThemeController._(null, preference);
  }

  Future<void> select(AppThemePreference preference) async {
    if (_preference == preference) return;

    _preference = preference;
    notifyListeners();
    await _preferences?.setString(_storageKey, preference.storageValue);
  }
}

class ThemeControllerScope extends InheritedNotifier<ThemeController> {
  const ThemeControllerScope({
    required ThemeController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  static ThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ThemeControllerScope>();
    assert(scope != null, 'ThemeControllerScope is missing above this widget.');
    return scope!.notifier!;
  }
}
