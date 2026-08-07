import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/features/ai/data/ai_slides_repository.dart';

void main() {
  group('AiSlidesRepository.parseGeneratedSlideDeck', () {
    test('parses revision deck output with evidence and Canva outline', () {
      final deck = AiSlidesRepository.parseGeneratedSlideDeck({
        'deck_title': 'ERD Revision Deck',
        'style': 'neutral_simple',
        'include_evidence': true,
        'source_mode': 'pdf_note',
        'source_summary': 'Generated from ERD source material.',
        'source_warning': null,
        'canva_outline': 'Slide 1: ERD Study Focus',
        'generation': {
          'mode': 'deterministic_fallback',
          'model': null,
          'fallback_reason': 'provider_timeout',
        },
        'slides': [
          {
            'id': 'slide_1',
            'layout_type': 'title_focus',
            'title': 'ERD Study Focus',
            'learning_goal': 'Frame the main revision focus.',
            'bullets': [
              'Entity relationship diagrams model entities.',
              'Attributes describe entity properties.',
            ],
            'study_notes': 'Use this slide to frame the topic.',
            'memory_hook': 'Entities first, relationships second.',
            'self_check_questions': [],
            'evidence_snippets': [
              {
                'text': 'ERDs model entities, attributes, and relationships.',
                'source': 'PDF source',
              },
            ],
            'canva_layout_hint': 'Large title with compact concept block.',
          },
          for (var i = 2; i <= 4; i++)
            {
              'id': 'slide_$i',
              'layout_type': 'concept_cards',
              'title': 'Concept $i',
              'learning_goal': 'Understand a core concept.',
              'bullets': ['A concise explanatory bullet.'],
              'study_notes': 'Review the source-backed point.',
              'memory_hook': '',
              'self_check_questions': i == 4
                  ? ['Can you explain the concept?', 'What mistake is common?']
                  : [],
              'evidence_snippets': [],
              'canva_layout_hint': 'Use clean concept cards.',
            },
        ],
      });

      expect(deck.title, 'ERD Revision Deck');
      expect(deck.style, 'neutral_simple');
      expect(deck.includeEvidence, isTrue);
      expect(deck.sourceMode, 'pdf_note');
      expect(deck.canvaOutline, contains('Slide 1'));
      expect(deck.slides, hasLength(4));
      expect(deck.slides.first.layoutType, 'title_focus');
      expect(deck.slides.first.evidenceSnippets.single.source, 'PDF source');
      expect(deck.slides.last.selfCheckQuestions, hasLength(2));
      expect(deck.provenance.model, isNull);
      expect(deck.provenance.fallbackReason, 'provider_timeout');
    });

    test('rejects output with fewer than four usable slides', () {
      expect(
        () => AiSlidesRepository.parseGeneratedSlideDeck({
          'deck_title': 'Broken Deck',
          'slides': [
            {
              'title': 'Only Slide',
              'learning_goal': 'Too short.',
              'bullets': ['One usable slide is not enough.'],
            },
          ],
        }),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('AiSlidesRepository.buildSlidesGenerationFailureMessage', () {
    test(
      'explains deployed backend missing the slides endpoint for HTML 404',
      () {
        final message = AiSlidesRepository.buildSlidesGenerationFailureMessage(
          statusCode: 404,
          rawBody: '''
<!doctype html>
<html lang=en>
<title>404 Not Found</title>
<h1>Not Found</h1>
''',
        );

        expect(
          message,
          'Slide generation is not available on the deployed AI backend yet. Deploy the backend slides endpoint, then retry.',
        );
        expect(message, isNot(contains('<html')));
      },
    );

    test('keeps note verification guidance for JSON 404 responses', () {
      final message = AiSlidesRepository.buildSlidesGenerationFailureMessage(
        statusCode: 404,
        rawBody: '{"error":"note not found"}',
      );

      expect(
        message,
        contains('This note could not be verified for slide generation.'),
      );
      expect(message, contains('Backend: note not found'));
    });
  });
}
