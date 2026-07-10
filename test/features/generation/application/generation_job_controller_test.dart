import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/generation/application/generation_job_controller.dart';

void main() {
  test('controller tracks one visible generation job through completion', () {
    final controller = GenerationJobController();
    final startedAt = DateTime(2026, 7, 8, 10);

    final job = controller.startJob(
      type: GenerationJobType.quiz,
      title: 'Saving note',
      message: 'Preparing the note before quiz generation.',
      now: startedAt,
    );

    expect(job.type, GenerationJobType.quiz);
    expect(job.stage, GenerationJobStage.savingNote);
    expect(controller.hasVisibleJob, isTrue);
    expect(controller.hasActiveJob, isTrue);
    expect(controller.canStartJob, isFalse);

    controller.updateStage(
      stage: GenerationJobStage.generating,
      title: 'Generating practice quiz',
      message: 'Nexus is creating source-backed revision questions.',
      now: startedAt.add(const Duration(seconds: 1)),
    );

    expect(controller.current?.stage, GenerationJobStage.generating);
    expect(controller.current?.title, 'Generating practice quiz');

    controller.complete(
      title: 'Quiz ready',
      message: 'Return to Studio to review the generated quiz.',
      now: startedAt.add(const Duration(seconds: 2)),
    );

    expect(controller.hasVisibleJob, isTrue);
    expect(controller.hasActiveJob, isFalse);
    expect(controller.current?.isComplete, isTrue);

    controller.dismiss();

    expect(controller.current, isNull);
    expect(controller.hasVisibleJob, isFalse);
    expect(controller.canStartJob, isTrue);
  });

  test('controller blocks starting a second active job', () {
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.map,
        title: 'Saving note',
        message: 'Preparing the note before map generation.',
      );

    expect(
      () => controller.startJob(
        type: GenerationJobType.slides,
        title: 'Saving note',
        message: 'Preparing the note before slide generation.',
      ),
      throwsStateError,
    );
  });

  test('controller exposes retry callback for failed jobs', () {
    var retryCount = 0;
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.slides,
        title: 'Saving note',
        message: 'Preparing the note before slide generation.',
      );

    controller.fail(
      title: 'Slide generation paused',
      message: 'The backend connection closed unexpectedly.',
      onRetry: () => retryCount++,
    );

    expect(controller.current?.isFailed, isTrue);
    expect(controller.current?.canRetry, isTrue);

    controller.retry();

    expect(retryCount, 1);
  });

  test('controller exposes open origin callback for completed jobs', () {
    var openCount = 0;
    final controller = GenerationJobController()
      ..startJob(
        type: GenerationJobType.map,
        title: 'Generating evidence map',
        message: 'Finding source-backed relationships.',
      );

    controller.complete(
      title: 'Evidence map ready',
      message: 'Return to Studio to review the generated map.',
      onOpenOrigin: () => openCount++,
    );

    expect(controller.current?.isComplete, isTrue);

    controller.openOrigin();

    expect(openCount, 1);
  });
}
