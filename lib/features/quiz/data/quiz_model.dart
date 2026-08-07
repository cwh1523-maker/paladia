import 'package:nexus/features/generation/data/generation_provenance.dart';

class QuizModel {
  const QuizModel({
    required this.id,
    required this.ownerId,
    required this.sourceNoteId,
    required this.title,
    required this.sourceMode,
    required this.sourceSummary,
    required this.sourceWarning,
    required this.createdAt,
    required this.updatedAt,
    this.provenance = GenerationProvenance.unknown,
  });

  final String id;
  final String ownerId;
  final String? sourceNoteId;
  final String title;
  final String sourceMode;
  final String? sourceSummary;
  final String? sourceWarning;
  final DateTime createdAt;
  final DateTime updatedAt;
  final GenerationProvenance provenance;

  factory QuizModel.fromMap(Map<String, dynamic> map) {
    return QuizModel(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      sourceNoteId: map['source_note_id'] as String?,
      title: (map['title'] as String?) ?? '',
      sourceMode: (map['source_mode'] as String?) ?? 'note',
      sourceSummary: map['source_summary'] as String?,
      sourceWarning: map['source_warning'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      provenance: GenerationProvenance.fromDatabase(map),
    );
  }
}

class QuizQuestionModel {
  const QuizQuestionModel({
    required this.id,
    required this.quizId,
    required this.position,
    required this.questionType,
    required this.prompt,
    required this.difficulty,
    required this.correctOptionKey,
    required this.explanation,
    required this.sourceSnippet,
    required this.metadata,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String quizId;
  final int position;
  final String questionType;
  final String prompt;
  final String difficulty;
  final String correctOptionKey;
  final String explanation;
  final String? sourceSnippet;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory QuizQuestionModel.fromMap(Map<String, dynamic> map) {
    return QuizQuestionModel(
      id: map['id'] as String,
      quizId: map['quiz_id'] as String,
      position: (map['position'] as num?)?.toInt() ?? 0,
      questionType: (map['question_type'] as String?) ?? 'multiple_choice',
      prompt: (map['prompt'] as String?) ?? '',
      difficulty: (map['difficulty'] as String?) ?? 'university_revision',
      correctOptionKey: (map['correct_option_key'] as String?) ?? '',
      explanation: (map['explanation'] as String?) ?? '',
      sourceSnippet: map['source_snippet'] as String?,
      metadata: (map['metadata'] as Map<String, dynamic>?) ?? const {},
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}

class QuizOptionModel {
  const QuizOptionModel({
    required this.id,
    required this.questionId,
    required this.position,
    required this.optionKey,
    required this.text,
    required this.isCorrect,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String questionId;
  final int position;
  final String optionKey;
  final String text;
  final bool isCorrect;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory QuizOptionModel.fromMap(Map<String, dynamic> map) {
    return QuizOptionModel(
      id: map['id'] as String,
      questionId: map['question_id'] as String,
      position: (map['position'] as num?)?.toInt() ?? 0,
      optionKey: (map['option_key'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      isCorrect: (map['is_correct'] as bool?) ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}

class QuizQuestionWithOptions {
  const QuizQuestionWithOptions({
    required this.question,
    required this.options,
  });

  final QuizQuestionModel question;
  final List<QuizOptionModel> options;

  QuizOptionModel? get correctOption {
    for (final option in options) {
      if (option.isCorrect) {
        return option;
      }
    }
    return null;
  }

  bool isCorrectAnswer(String optionKey) {
    return optionKey == question.correctOptionKey ||
        options.any(
          (option) => option.optionKey == optionKey && option.isCorrect,
        );
  }
}
