import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/app/nexus_app.dart';
import 'package:nexus/app/theme_controller.dart';

void main() {
  testWidgets('NexusApp renders supplied home', (WidgetTester tester) async {
    final themeController = ThemeController.preview();
    await tester.pumpWidget(
      NexusApp(
        themeController: themeController,
        home: Scaffold(
          body: Text('Nexus test host'),
        ),
      ),
    );

    expect(find.text('Nexus test host'), findsOneWidget);

    await themeController.select(AppThemePreference.light);
    await tester.pump();

    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.light);
  });
}
