import 'package:flutter/foundation.dart';

enum GenerationJobType { map, quiz, slides }

enum GenerationJobStage {
  idle,
  savingNote,
  preparingSource,
  generating,
  savingOutput,
  ready,
  failed,
}

extension GenerationJobTypeLabel on GenerationJobType {
  String get label {
    return switch (this) {
      GenerationJobType.map => 'Evidence map',
      GenerationJobType.quiz => 'Practice quiz',
      GenerationJobType.slides => 'Revision slides',
    };
  }
}

extension GenerationJobStageLabel on GenerationJobStage {
  String get label {
    return switch (this) {
      GenerationJobStage.idle => 'No generation running',
      GenerationJobStage.savingNote => 'Saving note',
      GenerationJobStage.preparingSource => 'Preparing source',
      GenerationJobStage.generating => 'Generating with AI',
      GenerationJobStage.savingOutput => 'Saving output',
      GenerationJobStage.ready => 'Ready to review',
      GenerationJobStage.failed => 'Generation paused',
    };
  }
}

@immutable
class GenerationJobSnapshot {
  const GenerationJobSnapshot({
    required this.id,
    required this.type,
    required this.stage,
    required this.title,
    required this.message,
    required this.startedAt,
    required this.updatedAt,
    this.originNoteId,
    this.canRetry = false,
    this.onRetry,
    this.onOpenOrigin,
  });

  final String id;
  final GenerationJobType type;
  final GenerationJobStage stage;
  final String title;
  final String message;
  final DateTime startedAt;
  final DateTime updatedAt;
  final String? originNoteId;
  final bool canRetry;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenOrigin;

  bool get isActive {
    return switch (stage) {
      GenerationJobStage.savingNote ||
      GenerationJobStage.preparingSource ||
      GenerationJobStage.generating ||
      GenerationJobStage.savingOutput => true,
      GenerationJobStage.idle ||
      GenerationJobStage.ready ||
      GenerationJobStage.failed => false,
    };
  }

  bool get isComplete => stage == GenerationJobStage.ready;

  bool get isFailed => stage == GenerationJobStage.failed;

  GenerationJobSnapshot copyWith({
    GenerationJobStage? stage,
    String? title,
    String? message,
    DateTime? updatedAt,
    String? originNoteId,
    bool? canRetry,
    VoidCallback? onRetry,
    VoidCallback? onOpenOrigin,
  }) {
    return GenerationJobSnapshot(
      id: id,
      type: type,
      stage: stage ?? this.stage,
      title: title ?? this.title,
      message: message ?? this.message,
      startedAt: startedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      originNoteId: originNoteId ?? this.originNoteId,
      canRetry: canRetry ?? this.canRetry,
      onRetry: onRetry ?? this.onRetry,
      onOpenOrigin: onOpenOrigin ?? this.onOpenOrigin,
    );
  }
}

class GenerationJobController extends ChangeNotifier {
  GenerationJobController();

  static final GenerationJobController instance = GenerationJobController();

  GenerationJobSnapshot? _current;

  GenerationJobSnapshot? get current => _current;

  bool get hasVisibleJob => _current != null;

  bool get hasActiveJob => _current?.isActive ?? false;

  bool get canStartJob => !hasActiveJob;

  GenerationJobSnapshot startJob({
    required GenerationJobType type,
    required String title,
    required String message,
    GenerationJobStage stage = GenerationJobStage.savingNote,
    VoidCallback? onRetry,
    VoidCallback? onOpenOrigin,
    String? originNoteId,
    DateTime? now,
  }) {
    if (hasActiveJob) {
      throw StateError('A generation job is already running.');
    }

    final timestamp = now ?? DateTime.now();
    final snapshot = GenerationJobSnapshot(
      id: timestamp.microsecondsSinceEpoch.toString(),
      type: type,
      stage: stage,
      title: title,
      message: message,
      startedAt: timestamp,
      updatedAt: timestamp,
      originNoteId: originNoteId,
      onRetry: onRetry,
      onOpenOrigin: onOpenOrigin,
    );
    _current = snapshot;
    notifyListeners();
    return snapshot;
  }

  void updateStage({
    required GenerationJobStage stage,
    required String title,
    required String message,
    DateTime? now,
  }) {
    final snapshot = _current;
    if (snapshot == null) {
      return;
    }

    _current = snapshot.copyWith(
      stage: stage,
      title: title,
      message: message,
      updatedAt: now ?? DateTime.now(),
      canRetry: false,
    );
    notifyListeners();
  }

  void complete({
    required String title,
    required String message,
    VoidCallback? onOpenOrigin,
    DateTime? now,
  }) {
    final snapshot = _current;
    if (snapshot == null) {
      return;
    }

    _current = snapshot.copyWith(
      stage: GenerationJobStage.ready,
      title: title,
      message: message,
      updatedAt: now ?? DateTime.now(),
      canRetry: false,
      onOpenOrigin: onOpenOrigin,
    );
    notifyListeners();
  }

  void fail({
    required String title,
    required String message,
    bool canRetry = true,
    VoidCallback? onRetry,
    DateTime? now,
  }) {
    final snapshot = _current;
    if (snapshot == null) {
      return;
    }

    _current = snapshot.copyWith(
      stage: GenerationJobStage.failed,
      title: title,
      message: message,
      updatedAt: now ?? DateTime.now(),
      canRetry: canRetry,
      onRetry: onRetry,
    );
    notifyListeners();
  }

  void retry() {
    _current?.onRetry?.call();
  }

  void openOrigin() {
    _current?.onOpenOrigin?.call();
  }

  void dismiss() {
    if (_current == null) {
      return;
    }
    _current = null;
    notifyListeners();
  }
}
