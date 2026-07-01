import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/quiz/data/generated_quiz_input.dart';
import 'package:nexus/features/quiz/data/quiz_model.dart';
import 'package:nexus/features/quiz/data/quiz_repository.dart';

void main() {
  group('QuizRepository row builders', () {
    const question = GeneratedQuizQuestionInput(
      clientQuestionId: 'client-q1',
      questionType: 'multiple_choice',
      prompt: 'Which concept explains relationship participation?',
      difficulty: 'university_revision',
      correctOptionId: 'a',
      explanation: 'Cardinality describes relationship participation counts.',
      sourceSnippet: 'Cardinality explains how many instances may participate.',
      options: [
        GeneratedQuizOptionInput(
          clientOptionId: 'a',
          text: 'Cardinality',
          isCorrect: true,
        ),
      ],
    );

    test('buildQuestionRow preserves explanation and source snippet', () {
      final row = QuizRepository.buildQuestionRow(
        quizId: 'quiz-1',
        position: 1,
        question: question,
      );

      expect(row['quiz_id'], 'quiz-1');
      expect(row['position'], 1);
      expect(row['question_type'], 'multiple_choice');
      expect(row['correct_option_key'], 'a');
      expect(row['explanation'], question.explanation);
      expect(row['source_snippet'], question.sourceSnippet);
      expect(row['metadata'], {'client_question_id': 'client-q1'});
    });

    test('buildOptionRow preserves option correctness', () {
      final row = QuizRepository.buildOptionRow(
        questionId: 'question-1',
        position: 1,
        option: question.options.first,
      );

      expect(row['question_id'], 'question-1');
      expect(row['position'], 1);
      expect(row['option_key'], 'a');
      expect(row['text'], 'Cardinality');
      expect(row['is_correct'], isTrue);
    });

    test('groupOptionsByQuestionId batches options without losing order', () {
      final firstOption = QuizOptionModel(
        id: 'option-1',
        questionId: 'question-1',
        position: 1,
        optionKey: 'a',
        text: 'Entities represent classes of objects.',
        isCorrect: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final secondOption = QuizOptionModel(
        id: 'option-2',
        questionId: 'question-1',
        position: 2,
        optionKey: 'b',
        text: 'Entities are only table names.',
        isCorrect: false,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final thirdOption = QuizOptionModel(
        id: 'option-3',
        questionId: 'question-2',
        position: 1,
        optionKey: 'a',
        text: 'Relationships link entities.',
        isCorrect: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );

      final grouped = QuizRepository.groupOptionsByQuestionId([
        firstOption,
        secondOption,
        thirdOption,
      ]);

      expect(grouped.keys, containsAll(['question-1', 'question-2']));
      expect(grouped['question-1'], [firstOption, secondOption]);
      expect(grouped['question-2'], [thirdOption]);
    });
  });

  group('QuizQuestionWithOptions', () {
    final question = QuizQuestionModel(
      id: 'question-1',
      quizId: 'quiz-1',
      position: 1,
      questionType: 'true_false',
      prompt: 'Weak entities depend on owner entities.',
      difficulty: 'university_revision',
      correctOptionKey: 'true',
      explanation: 'A weak entity cannot be uniquely identified alone.',
      sourceSnippet: 'Weak entities rely on an owner entity.',
      metadata: const {},
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final options = [
      QuizOptionModel(
        id: 'option-1',
        questionId: 'question-1',
        position: 1,
        optionKey: 'true',
        text: 'True',
        isCorrect: true,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
      QuizOptionModel(
        id: 'option-2',
        questionId: 'question-1',
        position: 2,
        optionKey: 'false',
        text: 'False',
        isCorrect: false,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    ];

    test('identifies the correct option for scoring and reveal states', () {
      final item = QuizQuestionWithOptions(
        question: question,
        options: options,
      );

      expect(item.correctOption?.optionKey, 'true');
      expect(item.isCorrectAnswer('true'), isTrue);
      expect(item.isCorrectAnswer('false'), isFalse);
    });
  });
}
