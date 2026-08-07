import 'package:nexus/features/generation/data/generation_provenance.dart';

class GeneratedSlideEvidenceSnippetInput {
  const GeneratedSlideEvidenceSnippetInput({
    required this.text,
    required this.source,
  });

  final String text;
  final String source;
}

class GeneratedSlideInput {
  const GeneratedSlideInput({
    required this.clientSlideId,
    required this.layoutType,
    required this.title,
    required this.learningGoal,
    required this.bullets,
    required this.studyNotes,
    required this.memoryHook,
    required this.selfCheckQuestions,
    required this.evidenceSnippets,
    required this.canvaLayoutHint,
  });

  final String clientSlideId;
  final String layoutType;
  final String title;
  final String learningGoal;
  final List<String> bullets;
  final String? studyNotes;
  final String? memoryHook;
  final List<String> selfCheckQuestions;
  final List<GeneratedSlideEvidenceSnippetInput> evidenceSnippets;
  final String? canvaLayoutHint;
}

class GeneratedSlideDeckInput {
  const GeneratedSlideDeckInput({
    required this.title,
    required this.style,
    required this.includeEvidence,
    required this.sourceMode,
    required this.sourceSummary,
    required this.sourceWarning,
    required this.canvaOutline,
    required this.slides,
    this.provenance = GenerationProvenance.unknown,
  });

  final String title;
  final String style;
  final bool includeEvidence;
  final String sourceMode;
  final String? sourceSummary;
  final String? sourceWarning;
  final String? canvaOutline;
  final List<GeneratedSlideInput> slides;
  final GenerationProvenance provenance;
}
