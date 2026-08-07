import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/features/ai/data/ai_quiz_repository.dart';

void main() {
  group('AiQuizRepository.parseGeneratedQuiz', () {
    test('parses mixed MCQ and true/false quiz output', () {
      final quiz = AiQuizRepository.parseGeneratedQuiz({
        'quiz_title': 'ERD Quiz',
        'source_mode': 'pdf_note',
        'source_summary': 'Generated from source material.',
        'source_warning': null,
        'generation': {
          'mode': 'provider',
          'model': 'gemini-test-model',
          'fallback_reason': null,
        },
        'questions': [
          {
            'id': 'q1',
            'question_type': 'multiple_choice',
            'prompt': 'Which statement best explains cardinality?',
            'difficulty': 'university_revision',
            'correct_option_id': 'a',
            'explanation': 'Cardinality describes participation counts.',
            'source_snippet':
                'Cardinality explains how many instances participate.',
            'options': [
              {
                'id': 'a',
                'text': 'It describes how many instances participate.',
                'is_correct': true,
              },
              {'id': 'b', 'text': 'It stores passwords.'},
              {'id': 'c', 'text': 'It replaces primary keys.'},
              {'id': 'd', 'text': 'It deletes relationships.'},
            ],
          },
          {
            'id': 'q2',
            'question_type': 'true_false',
            'prompt': 'True or false: Primary keys uniquely identify records.',
            'difficulty': 'university_revision',
            'correct_option_id': 'a',
            'explanation':
                'The source states that primary keys identify records.',
            'source_snippet': 'Primary keys uniquely identify records.',
            'options': [
              {'id': 'a', 'text': 'True', 'is_correct': true},
              {'id': 'b', 'text': 'False', 'is_correct': false},
            ],
          },
        ],
      });

      expect(quiz.title, 'ERD Quiz');
      expect(quiz.sourceMode, 'pdf_note');
      expect(quiz.questions, hasLength(2));
      expect(quiz.questions.first.options, hasLength(4));
      expect(quiz.questions.last.questionType, 'true_false');
      expect(quiz.provenance.model, 'gemini-test-model');
    });

    test('rejects quiz output without usable questions', () {
      expect(
        () => AiQuizRepository.parseGeneratedQuiz({
          'quiz_title': 'Broken Quiz',
          'questions': [
            {
              'question_type': 'essay',
              'prompt': 'Explain everything.',
              'options': [],
            },
          ],
        }),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('AiQuizRepository.buildQuizGenerationFailureMessage', () {
    test('explains deployed backend missing the quiz endpoint for HTML 404', () {
      final message = AiQuizRepository.buildQuizGenerationFailureMessage(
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
        'Quiz generation is not available on the deployed AI backend yet. Deploy the backend quiz endpoint, then retry.',
      );
      expect(message, isNot(contains('<html')));
    });

    test('keeps note verification guidance for JSON 404 responses', () {
      final message = AiQuizRepository.buildQuizGenerationFailureMessage(
        statusCode: 404,
        rawBody: '{"error":"note not found"}',
      );

      expect(
        message,
        contains('This note could not be verified for quiz generation.'),
      );
      expect(message, contains('Backend: note not found'));
    });
  });
}
