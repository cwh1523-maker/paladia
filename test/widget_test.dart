import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/app/nexus_app.dart';

void main() {
  testWidgets('NexusApp renders supplied home', (WidgetTester tester) async {
    await tester.pumpWidget(
      const NexusApp(
        home: Scaffold(
          body: Text('Nexus test host'),
        ),
      ),
    );

    expect(find.text('Nexus test host'), findsOneWidget);
  });
}
