import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/app/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('loads the saved display preference', () async {
    SharedPreferences.setMockInitialValues({
      'paladia.theme_preference': AppThemePreference.light.storageValue,
    });

    final controller = await ThemeController.load();

    expect(controller.preference, AppThemePreference.light);
    expect(controller.themeMode, ThemeMode.light);
  });

  test('stores a changed display preference', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = await ThemeController.load();

    await controller.select(AppThemePreference.system);

    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getString('paladia.theme_preference'),
      AppThemePreference.system.storageValue,
    );
  });
}
