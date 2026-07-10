import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';

void main() {
  testWidgets('morph loader renders at the requested size', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: NexusMorphLoader(size: NexusLoaderSize.md),
          ),
        ),
      ),
    );

    expect(find.byType(NexusMorphLoader), findsOneWidget);
    expect(tester.getSize(find.byType(NexusMorphLoader)), const Size(36, 36));
  });

  testWidgets('box loader renders at the requested size', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: NexusBoxLoader(size: NexusLoaderSize.sm),
          ),
        ),
      ),
    );

    expect(find.byType(NexusBoxLoader), findsOneWidget);
    final size = tester.getSize(find.byType(NexusBoxLoader));
    expect(size.width, moreOrLessEquals(28.8));
    expect(size.height, moreOrLessEquals(28.8));
  });
}
