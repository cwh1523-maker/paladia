import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/features/generation/data/generation_provenance.dart';
import 'package:nexus/features/generation/presentation/generation_provenance_sheet.dart';

void main() {
  testWidgets(
    'shows provider provenance without exposing credentials',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showGenerationProvenanceSheet(
                  context: context,
                  provenance: const GenerationProvenance(
                    mode: GenerationMode.provider,
                    model: 'gemini-3.5-flash-lite',
                  ),
                  outputLabel: 'map',
                  createdAt: DateTime.utc(2026, 8, 7, 8, 30),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Generation details'), findsOneWidget);
      expect(find.text('AI provider used'), findsOneWidget);
      expect(find.text('gemini-3.5-flash-lite'), findsOneWidget);
      expect(
        find.textContaining('credentials are not included'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Generation details for map'),
        findsOneWidget,
      );
    },
  );

  testWidgets('shows fallback provenance without claiming a provider model', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showGenerationProvenanceSheet(
                context: context,
                provenance: const GenerationProvenance(
                  mode: GenerationMode.deterministicFallback,
                  fallbackReason: 'provider_sparse_map',
                ),
                outputLabel: 'map',
                createdAt: DateTime.utc(2026, 8, 7, 8, 30),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Built-in fallback used'), findsOneWidget);
    expect(find.text('Paladia built-in generator'), findsOneWidget);
    expect(find.textContaining('quality checks'), findsOneWidget);
    expect(find.textContaining('gemini'), findsNothing);
  });
}
