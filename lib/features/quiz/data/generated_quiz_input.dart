import 'package:nexus/features/generation/data/generation_provenance.dart';

class GeneratedQuizOptionInput {
  const GeneratedQuizOptionInput({
    required this.clientOptionId,
    required this.text,
    required this.isCorrect,
  });

  final String clientOptionId;
  final String text;
  final bool isCorrect;
}

class GeneratedQuizQuestionInput {
  const GeneratedQuizQuestionInput({
    required this.clientQuestionId,
    required this.questionType,
    required this.prompt,
    required this.difficulty,
    required this.correctOptionId,
    required this.explanation,
    required this.sourceSnippet,
    required this.options,
  });

  final String clientQuestionId;
  final String questionType;
  final String prompt;
  final String difficulty;
  final String correctOptionId;
  final String explanation;
  final String? sourceSnippet;
  final List<GeneratedQuizOptionInput> options;
}

class GeneratedQuizInput {
  const GeneratedQuizInput({
    required this.title,
    required this.sourceMode,
    required this.sourceSummary,
    required this.sourceWarning,
    required this.questions,
    this.provenance = GenerationProvenance.unknown,
  });

  final String title;
  final String sourceMode;
  final String? sourceSummary;
  final String? sourceWarning;
  final List<GeneratedQuizQuestionInput> questions;
  final GenerationProvenance provenance;
}
