import 'package:meta/meta.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/quiz/data/generated_quiz_input.dart';
import 'package:nexus/features/quiz/data/quiz_model.dart';

class QuizRepository {
  const QuizRepository();

  @visibleForTesting
  static Map<String, dynamic> buildQuestionRow({
    required String quizId,
    required int position,
    required GeneratedQuizQuestionInput question,
  }) {
    return {
      'quiz_id': quizId,
      'position': position,
      'question_type': question.questionType,
      'prompt': question.prompt,
      'difficulty': question.difficulty,
      'correct_option_key': question.correctOptionId,
      'explanation': question.explanation,
      'source_snippet': question.sourceSnippet,
      'metadata': {'client_question_id': question.clientQuestionId},
    };
  }

  @visibleForTesting
  static Map<String, dynamic> buildOptionRow({
    required String questionId,
    required int position,
    required GeneratedQuizOptionInput option,
  }) {
    return {
      'question_id': questionId,
      'position': position,
      'option_key': option.clientOptionId,
      'text': option.text,
      'is_correct': option.isCorrect,
    };
  }

  @visibleForTesting
  static Map<String, List<QuizOptionModel>> groupOptionsByQuestionId(
    Iterable<QuizOptionModel> options,
  ) {
    final grouped = <String, List<QuizOptionModel>>{};
    for (final option in options) {
      grouped.putIfAbsent(option.questionId, () => []).add(option);
    }
    return grouped;
  }

  Future<QuizModel> createGeneratedQuizFromNote({
    required String noteId,
    required GeneratedQuizInput quiz,
  }) async {
    final supersededQuizzes = await fetchQuizzesForNote(noteId);

    final createdQuiz = await _persistGeneratedQuiz(noteId: noteId, quiz: quiz);
    try {
      await _deleteQuizzes(
        supersededQuizzes.map((quiz) => quiz.id).toList(growable: false),
      );
      return createdQuiz;
    } catch (_) {
      await _rollbackGeneratedQuiz(createdQuiz.id);
      rethrow;
    }
  }

  Future<QuizModel> _persistGeneratedQuiz({
    required String noteId,
    required GeneratedQuizInput quiz,
  }) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) {
      throw StateError('Not authenticated');
    }

    String? createdQuizId;
    try {
      final quizRow = await supabaseClient
          .from('quizzes')
          .insert({
            'owner_id': user.id,
            'source_note_id': noteId,
            'title': quiz.title,
            'source_mode': quiz.sourceMode,
            'source_summary': quiz.sourceSummary,
            'source_warning': quiz.sourceWarning,
            ...quiz.provenance.toDatabaseColumns(),
          })
          .select()
          .single();

      final createdQuiz = QuizModel.fromMap(quizRow);
      createdQuizId = createdQuiz.id;

      if (quiz.questions.isEmpty) {
        return createdQuiz;
      }

      final questionRows = await supabaseClient
          .from('quiz_questions')
          .insert([
            for (var i = 0; i < quiz.questions.length; i++)
              buildQuestionRow(
                quizId: createdQuiz.id,
                position: i + 1,
                question: quiz.questions[i],
              ),
          ])
          .select('id,metadata');

      final questionIdMap = <String, String>{};
      for (final dynamic raw in (questionRows as List<dynamic>)) {
        final row = raw as Map<String, dynamic>;
        final metadata = (row['metadata'] as Map<String, dynamic>?) ?? const {};
        final clientQuestionId = metadata['client_question_id'] as String?;
        final dbQuestionId = row['id'] as String?;
        if (clientQuestionId != null && dbQuestionId != null) {
          questionIdMap[clientQuestionId] = dbQuestionId;
        }
      }

      final optionRows = <Map<String, dynamic>>[];
      for (final question in quiz.questions) {
        final questionId = questionIdMap[question.clientQuestionId];
        if (questionId == null) {
          continue;
        }
        for (var i = 0; i < question.options.length; i++) {
          optionRows.add(
            buildOptionRow(
              questionId: questionId,
              position: i + 1,
              option: question.options[i],
            ),
          );
        }
      }

      if (optionRows.isNotEmpty) {
        await supabaseClient.from('quiz_question_options').insert(optionRows);
      }

      return createdQuiz;
    } catch (_) {
      if (createdQuizId != null) {
        await _rollbackGeneratedQuiz(createdQuizId);
      }
      rethrow;
    }
  }

  Future<List<QuizModel>> fetchQuizzesForNote(String noteId) async {
    final rows = await supabaseClient
        .from('quizzes')
        .select()
        .eq('source_note_id', noteId)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(QuizModel.fromMap)
        .toList();
  }

  Future<List<QuizQuestionModel>> fetchQuestions(String quizId) async {
    final rows = await supabaseClient
        .from('quiz_questions')
        .select()
        .eq('quiz_id', quizId)
        .order('position', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(QuizQuestionModel.fromMap)
        .toList();
  }

  Future<List<QuizOptionModel>> fetchOptionsForQuestion(
    String questionId,
  ) async {
    final rows = await supabaseClient
        .from('quiz_question_options')
        .select()
        .eq('question_id', questionId)
        .order('position', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(QuizOptionModel.fromMap)
        .toList();
  }

  Future<List<QuizOptionModel>> fetchOptionsForQuestions(
    List<String> questionIds,
  ) async {
    if (questionIds.isEmpty) {
      return const [];
    }

    final rows = await supabaseClient
        .from('quiz_question_options')
        .select()
        .inFilter('question_id', questionIds)
        .order('question_id', ascending: true)
        .order('position', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(QuizOptionModel.fromMap)
        .toList();
  }

  Future<List<QuizQuestionWithOptions>> fetchQuizQuestionsWithOptions(
    String quizId,
  ) async {
    final questions = await fetchQuestions(quizId);
    final options = await fetchOptionsForQuestions(
      questions.map((question) => question.id).toList(growable: false),
    );
    final optionsByQuestionId = groupOptionsByQuestionId(options);
    return [
      for (final question in questions)
        QuizQuestionWithOptions(
          question: question,
          options: optionsByQuestionId[question.id] ?? const [],
        ),
    ];
  }

  Future<void> _deleteQuizzes(List<String> quizIds) async {
    for (final quizId in quizIds) {
      await _rollbackGeneratedQuiz(quizId);
    }
  }

  Future<void> _rollbackGeneratedQuiz(String quizId) async {
    try {
      await supabaseClient.from('quizzes').delete().eq('id', quizId);
    } catch (_) {
      // Best-effort cleanup; preserve the original failure.
    }
  }
}
