import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/slides/data/generated_slide_deck_input.dart';
import 'package:nexus/features/slides/data/slide_deck_model.dart';
import 'package:nexus/features/slides/data/slide_deck_repository.dart';

void main() {
  group('SlideDeckRepository row builders', () {
    const slide = GeneratedSlideInput(
      clientSlideId: 'client-slide-1',
      layoutType: 'concept_cards',
      title: 'Core Definitions',
      learningGoal: 'Define entities and attributes.',
      bullets: [
        'Entities represent objects in the system.',
        'Attributes describe entity properties.',
      ],
      studyNotes: 'Use this slide to revise definitions.',
      memoryHook: 'Objects first, properties second.',
      selfCheckQuestions: ['Can you define an entity?'],
      evidenceSnippets: [
        GeneratedSlideEvidenceSnippetInput(
          text: 'ERDs model entities, attributes, and relationships.',
          source: 'PDF source',
        ),
      ],
      canvaLayoutHint: 'Use two clean concept cards.',
    );

    test('buildSlideRow preserves slide structure and evidence', () {
      final row = SlideDeckRepository.buildSlideRow(
        deckId: 'deck-1',
        position: 1,
        slide: slide,
      );

      expect(row['deck_id'], 'deck-1');
      expect(row['position'], 1);
      expect(row['layout_type'], 'concept_cards');
      expect(row['title'], slide.title);
      expect(row['learning_goal'], slide.learningGoal);
      expect(row['bullets'], slide.bullets);
      expect(row['self_check_questions'], slide.selfCheckQuestions);
      expect(row['metadata'], {'client_slide_id': 'client-slide-1'});

      final evidence = row['evidence_snippets'] as List<dynamic>;
      expect(evidence.single, {
        'text': 'ERDs model entities, attributes, and relationships.',
        'source': 'PDF source',
      });
    });
  });

  group('SlideDeckSlideModel', () {
    test('parses jsonb arrays and soft-delete state', () {
      final slide = SlideDeckSlideModel.fromMap({
        'id': 'slide-1',
        'deck_id': 'deck-1',
        'position': 2,
        'layout_type': 'revision_check',
        'title': 'Revision Check',
        'learning_goal': 'Check understanding.',
        'bullets': ['Explain the core definition.'],
        'study_notes': 'Use this for exam prep.',
        'memory_hook': '',
        'self_check_questions': [
          'Can you define the concept?',
          'What mistake is common?',
        ],
        'evidence_snippets': [
          {
            'text': 'Cardinality explains participation counts.',
            'source': 'PDF source',
          },
        ],
        'canva_layout_hint': 'Checklist layout.',
        'is_deleted': true,
        'deleted_at': '2026-06-29T12:00:00.000Z',
        'metadata': {'client_slide_id': 'slide_2'},
        'created_at': '2026-06-29T11:00:00.000Z',
        'updated_at': '2026-06-29T12:00:00.000Z',
      });

      expect(slide.position, 2);
      expect(slide.layoutType, 'revision_check');
      expect(slide.selfCheckQuestions, hasLength(2));
      expect(slide.evidenceSnippets.single.text, contains('Cardinality'));
      expect(slide.isDeleted, isTrue);
      expect(slide.deletedAt, isNotNull);
    });

    test('deck wrapper exposes active and deleted slide state', () {
      final active = _slide(id: 'slide-1', isDeleted: false);
      final deleted = _slide(id: 'slide-2', isDeleted: true);
      final deck = SlideDeckWithSlides(
        deck: SlideDeckModel(
          id: 'deck-1',
          ownerId: 'user-1',
          sourceNoteId: 'note-1',
          title: 'Deck',
          style: 'clean_light',
          sourceMode: 'note',
          sourceSummary: null,
          sourceWarning: null,
          includeEvidence: true,
          canvaOutline: null,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
        slides: [active, deleted],
      );

      expect(deck.activeSlides, [active]);
      expect(deck.hasDeletedSlides, isTrue);
    });
  });
}

SlideDeckSlideModel _slide({required String id, required bool isDeleted}) {
  return SlideDeckSlideModel(
    id: id,
    deckId: 'deck-1',
    position: 1,
    layoutType: 'concept_cards',
    title: 'Slide',
    learningGoal: 'Goal',
    bullets: const ['Bullet'],
    studyNotes: null,
    memoryHook: null,
    selfCheckQuestions: const [],
    evidenceSnippets: const [],
    canvaLayoutHint: null,
    isDeleted: isDeleted,
    deletedAt: null,
    metadata: const {},
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
}
