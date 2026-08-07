import 'package:nexus/features/generation/data/generation_provenance.dart';

class SlideDeckModel {
  const SlideDeckModel({
    required this.id,
    required this.ownerId,
    required this.sourceNoteId,
    required this.title,
    required this.style,
    required this.sourceMode,
    required this.sourceSummary,
    required this.sourceWarning,
    required this.includeEvidence,
    required this.canvaOutline,
    required this.createdAt,
    required this.updatedAt,
    this.provenance = GenerationProvenance.unknown,
  });

  final String id;
  final String ownerId;
  final String? sourceNoteId;
  final String title;
  final String style;
  final String sourceMode;
  final String? sourceSummary;
  final String? sourceWarning;
  final bool includeEvidence;
  final String? canvaOutline;
  final DateTime createdAt;
  final DateTime updatedAt;
  final GenerationProvenance provenance;

  factory SlideDeckModel.fromMap(Map<String, dynamic> map) {
    return SlideDeckModel(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      sourceNoteId: map['source_note_id'] as String?,
      title: (map['title'] as String?) ?? '',
      style: (map['style'] as String?) ?? 'clean_light',
      sourceMode: (map['source_mode'] as String?) ?? 'note',
      sourceSummary: map['source_summary'] as String?,
      sourceWarning: map['source_warning'] as String?,
      includeEvidence: (map['include_evidence'] as bool?) ?? true,
      canvaOutline: map['canva_outline'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      provenance: GenerationProvenance.fromDatabase(map),
    );
  }
}

class SlideEvidenceSnippetModel {
  const SlideEvidenceSnippetModel({required this.text, required this.source});

  final String text;
  final String source;

  factory SlideEvidenceSnippetModel.fromMap(Map<String, dynamic> map) {
    return SlideEvidenceSnippetModel(
      text: (map['text'] as String?) ?? '',
      source: (map['source'] as String?) ?? 'Source material',
    );
  }

  Map<String, dynamic> toMap() {
    return {'text': text, 'source': source};
  }
}

class SlideDeckSlideModel {
  const SlideDeckSlideModel({
    required this.id,
    required this.deckId,
    required this.position,
    required this.layoutType,
    required this.title,
    required this.learningGoal,
    required this.bullets,
    required this.studyNotes,
    required this.memoryHook,
    required this.selfCheckQuestions,
    required this.evidenceSnippets,
    required this.canvaLayoutHint,
    required this.isDeleted,
    required this.deletedAt,
    required this.metadata,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String deckId;
  final int position;
  final String layoutType;
  final String title;
  final String learningGoal;
  final List<String> bullets;
  final String? studyNotes;
  final String? memoryHook;
  final List<String> selfCheckQuestions;
  final List<SlideEvidenceSnippetModel> evidenceSnippets;
  final String? canvaLayoutHint;
  final bool isDeleted;
  final DateTime? deletedAt;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory SlideDeckSlideModel.fromMap(Map<String, dynamic> map) {
    return SlideDeckSlideModel(
      id: map['id'] as String,
      deckId: map['deck_id'] as String,
      position: (map['position'] as num?)?.toInt() ?? 0,
      layoutType: (map['layout_type'] as String?) ?? 'concept_cards',
      title: (map['title'] as String?) ?? '',
      learningGoal: (map['learning_goal'] as String?) ?? '',
      bullets: _stringList(map['bullets']),
      studyNotes: map['study_notes'] as String?,
      memoryHook: map['memory_hook'] as String?,
      selfCheckQuestions: _stringList(map['self_check_questions']),
      evidenceSnippets: _evidenceSnippets(map['evidence_snippets']),
      canvaLayoutHint: map['canva_layout_hint'] as String?,
      isDeleted: (map['is_deleted'] as bool?) ?? false,
      deletedAt: map['deleted_at'] == null
          ? null
          : DateTime.parse(map['deleted_at'] as String),
      metadata: (map['metadata'] as Map<String, dynamic>?) ?? const {},
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }

  static List<SlideEvidenceSnippetModel> _evidenceSnippets(Object? value) {
    if (value is! List) return const [];
    final snippets = <SlideEvidenceSnippetModel>[];
    for (final item in value) {
      if (item is Map<String, dynamic>) {
        snippets.add(SlideEvidenceSnippetModel.fromMap(item));
      }
    }
    return snippets;
  }
}

class SlideDeckWithSlides {
  const SlideDeckWithSlides({required this.deck, required this.slides});

  final SlideDeckModel deck;
  final List<SlideDeckSlideModel> slides;

  List<SlideDeckSlideModel> get activeSlides {
    return slides.where((slide) => !slide.isDeleted).toList(growable: false);
  }

  bool get hasDeletedSlides => slides.any((slide) => slide.isDeleted);
}
