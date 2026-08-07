import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/app/nexus_navigation.dart';
import 'package:nexus/features/generation/application/generation_job_controller.dart';
import 'package:nexus/features/generation/presentation/generation_status_overlay.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';

void main() {
  testWidgets('overlay stays hidden when there is no generation job', (
    tester,
  ) async {
    final controller = GenerationJobController();

    await tester.pumpWidget(_TestApp(controller: controller));

    expect(find.bySemanticsLabel('Generation running'), findsNothing);
    expect(find.byType(NexusBoxLoader), findsNothing);
  });

  testWidgets('overlay shows active job status and opens status sheet', (
    tester,
  ) async {
    _useTallViewport(tester);
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.map,
        title: 'Generating evidence map',
        message: 'Nexus is finding relationships in this note.',
      );

    await tester.pumpWidget(_TestApp(controller: controller));

    expect(find.bySemanticsLabel('Generation running'), findsOneWidget);
    expect(find.byType(NexusBoxLoader), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Generation running'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Generating evidence map'), findsOneWidget);
    expect(find.text('Generating with AI'), findsNothing);
    expect(find.text('Saving note'), findsOneWidget);
    expect(
      find.text('Generation continues only while Paladia stays open.'),
      findsOneWidget,
    );
    expect(find.text('Hide status'), findsOneWidget);
  });

  testWidgets('active loader uses the brand accent in light mode', (
    tester,
  ) async {
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.quiz,
        title: 'Generating practice quiz',
        message: 'Nexus is creating source-backed revision questions.',
      );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(useMaterial3: true),
        home: GenerationStatusOverlay(
          controller: controller,
          child: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );

    final loader = tester.widget<NexusBoxLoader>(
      find.byType(NexusBoxLoader),
    );
    expect(loader.color, AppThemeTokens.light.brandAccent);
  });

  testWidgets('completed job remains visible until dismissed', (tester) async {
    _useTallViewport(tester);
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.quiz,
        title: 'Generating practice quiz',
        message: 'Nexus is creating source-backed revision questions.',
      )
      ..complete(
        title: 'Quiz ready',
        message: 'Return to Studio to review the generated quiz.',
      );

    await tester.pumpWidget(_TestApp(controller: controller));

    expect(find.bySemanticsLabel('Generation ready'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Generation ready'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();

    expect(controller.current, isNull);
    expect(find.bySemanticsLabel('Generation ready'), findsNothing);
  });

  testWidgets('overlay opens status sheet when mounted above app navigator', (
    tester,
  ) async {
    _useTallViewport(tester);
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.slides,
        title: 'Generating revision slides',
        message: 'Nexus is creating a study deck from the selected source.',
      );

    await tester.pumpWidget(_BuilderOverlayTestApp(controller: controller));

    expect(find.bySemanticsLabel('Generation running'), findsOneWidget);
    expect(nexusNavigatorKey.currentState, isNotNull);

    await tester.tap(find.byKey(const ValueKey('generation-status-button')));
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);

    expect(find.text('Generating revision slides'), findsOneWidget);
    expect(find.text('Hide status'), findsOneWidget);
  });

  testWidgets('floating status can be dragged and still opens status sheet', (
    tester,
  ) async {
    _useTallViewport(tester);
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.quiz,
        title: 'Generating practice quiz',
        message: 'Nexus is creating source-backed revision questions.',
      );
    final button = find.byKey(const ValueKey('generation-status-button'));

    await tester.pumpWidget(_BuilderOverlayTestApp(controller: controller));

    final initialTopLeft = tester.getTopLeft(button);

    await tester.drag(button, const Offset(-220, -260));
    await tester.pump();

    final draggedTopLeft = tester.getTopLeft(button);
    expect(draggedTopLeft.dx, lessThan(initialTopLeft.dx));
    expect(draggedTopLeft.dy, lessThan(initialTopLeft.dy));

    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Generating practice quiz'), findsOneWidget);
    expect(find.text('Hide status'), findsOneWidget);
  });

  testWidgets('floating status does not stack multiple status sheets', (
    tester,
  ) async {
    _useTallViewport(tester);
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.map,
        title: 'Generating evidence map',
        message: 'Nexus is finding relationships in this note.',
      );
    final button = find.byKey(const ValueKey('generation-status-button'));

    await tester.pumpWidget(_BuilderOverlayTestApp(controller: controller));

    await tester.tap(button);
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 300));

    expect(button, findsNothing);
    expect(find.text('Generating evidence map'), findsOneWidget);
    expect(find.text('Hide status'), findsOneWidget);

    nexusNavigatorKey.currentState?.pop();
    await tester.pump(const Duration(milliseconds: 300));

    expect(button, findsOneWidget);
  });

  testWidgets('open studio consumes completed status after callback', (
    tester,
  ) async {
    _useTallViewport(tester);
    var openCount = 0;
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.slides,
        title: 'Generating revision slides',
        message: 'Nexus is creating a study deck from the selected source.',
      )
      ..complete(
        title: 'Revision slides ready',
        message: 'Return to Studio to review the generated deck.',
        onOpenOrigin: () => openCount++,
      );
    final button = find.byKey(const ValueKey('generation-status-button'));

    await tester.pumpWidget(_BuilderOverlayTestApp(controller: controller));

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Studio'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(openCount, 1);
    expect(controller.current, isNull);
    expect(button, findsNothing);
  });

  testWidgets('failed job shows retry action once', (tester) async {
    _useTallViewport(tester);
    var retryCount = 0;
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.map,
        title: 'Generating evidence map',
        message: 'Nexus is finding relationships in this note.',
      )
      ..fail(
        title: 'Generation paused',
        message: 'The map could not be generated. Try again when ready.',
        onRetry: () => retryCount++,
      );
    final button = find.byKey(const ValueKey('generation-status-button'));

    await tester.pumpWidget(_BuilderOverlayTestApp(controller: controller));

    expect(find.bySemanticsLabel('Generation needs attention'), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Generation paused'), findsWidgets);
    expect(find.text('Retry'), findsOneWidget);
    expect(
      find.text('Retry keeps this note and its source selection in place.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(retryCount, 1);
  });

  testWidgets('status sheet handles long copy without layout exceptions', (
    tester,
  ) async {
    _useTallViewport(tester);
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.slides,
        title:
            'Generating a detailed revision deck for Entity Relationship Modeling fundamentals',
        message:
            'Nexus is preparing the selected PDF source, extracting reliable study points, and saving the generated revision output back to this note.',
      )
      ..complete(
        title:
            'Detailed Entity Relationship Modeling revision slides are ready',
        message:
            'The generated deck has been saved to this note so it can be reviewed from the Studio tab when you are ready.',
        onOpenOrigin: () {},
      );
    final button = find.byKey(const ValueKey('generation-status-button'));

    await tester.pumpWidget(_BuilderOverlayTestApp(controller: controller));
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Open Studio'), findsOneWidget);
    expect(find.text('Review it now or dismiss this status.'), findsOneWidget);
  });
}

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.controller});

  final GenerationJobController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      home: GenerationStatusOverlay(
        controller: controller,
        child: const Scaffold(body: SizedBox.expand()),
      ),
    );
  }
}

class _BuilderOverlayTestApp extends StatelessWidget {
  const _BuilderOverlayTestApp({required this.controller});

  final GenerationJobController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: nexusNavigatorKey,
      theme: ThemeData.dark(useMaterial3: true),
      builder: (context, child) {
        return GenerationStatusOverlay(
          controller: controller,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const Scaffold(body: SizedBox.expand()),
    );
  }
}
