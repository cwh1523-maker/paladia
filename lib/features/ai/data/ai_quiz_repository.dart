import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';
import 'package:nexus/core/config/ai_config.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/generation/data/generation_provenance.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/quiz/data/generated_quiz_input.dart';

class AiQuizRepository {
  const AiQuizRepository();

  @visibleForTesting
  static String buildQuizGenerationFailureMessage({
    required int statusCode,
    required String rawBody,
  }) {
    final isHtmlResponse = _looksLikeHtml(rawBody.trim());
    final backendError = isHtmlResponse ? null : _extractBackendError(rawBody);
    final backendSuffix = backendError == null ? '' : ' Backend: $backendError';

    if (statusCode == 401) {
      return 'Your session could not be verified. Sign in again, then retry quiz generation.$backendSuffix';
    }
    if (statusCode == 403) {
      return 'This note could not be verified for quiz generation. Reopen the note, save it, then retry.$backendSuffix';
    }
    if (statusCode == 404) {
      if (isHtmlResponse || backendError == null) {
        return 'Quiz generation is not available on the deployed AI backend yet. Deploy the backend quiz endpoint, then retry.';
      }
      return 'This note could not be verified for quiz generation. Reopen the note, save it, then retry.$backendSuffix';
    }
    if (statusCode == 422) {
      return 'Add more PDF source text or note content before generating a quiz.$backendSuffix';
    }
    if (statusCode == 500) {
      return 'The AI backend is not ready to generate quizzes. Check the backend environment or wait a moment, then retry.$backendSuffix';
    }
    if (statusCode == 502 || statusCode == 503 || statusCode == 504) {
      return 'The hosted AI backend may be waking up or temporarily unavailable. Warm the /health check, then retry.$backendSuffix';
    }

    return 'AI quiz generation failed ($statusCode). Check the backend status, then retry.$backendSuffix';
  }

  @visibleForTesting
  static GeneratedQuizInput parseGeneratedQuiz(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    if (rawQuestions is! List) {
      throw const AppException('AI backend returned an invalid quiz.');
    }

    final questions = <GeneratedQuizQuestionInput>[];
    for (var i = 0; i < rawQuestions.length; i++) {
      final rawQuestion = rawQuestions[i];
      if (rawQuestion is! Map<String, dynamic>) continue;

      final questionType = (rawQuestion['question_type'] as String?)?.trim();
      if (questionType != 'multiple_choice' && questionType != 'true_false') {
        continue;
      }
      final prompt = (rawQuestion['prompt'] as String?)?.trim();
      final explanation = (rawQuestion['explanation'] as String?)?.trim();
      final correctOptionId = (rawQuestion['correct_option_id'] as String?)
          ?.trim()
          .toLowerCase();
      final rawOptions = rawQuestion['options'];
      if (prompt == null ||
          prompt.isEmpty ||
          explanation == null ||
          explanation.isEmpty ||
          correctOptionId == null ||
          correctOptionId.isEmpty ||
          rawOptions is! List) {
        continue;
      }

      final options = <GeneratedQuizOptionInput>[];
      for (
        var optionIndex = 0;
        optionIndex < rawOptions.length;
        optionIndex++
      ) {
        final rawOption = rawOptions[optionIndex];
        if (rawOption is! Map<String, dynamic>) continue;
        final optionId =
            ((rawOption['id'] as String?)?.trim().isNotEmpty ?? false)
            ? (rawOption['id'] as String).trim().toLowerCase()
            : String.fromCharCode('a'.codeUnitAt(0) + optionIndex);
        final text = (rawOption['text'] as String?)?.trim();
        if (text == null || text.isEmpty) continue;
        options.add(
          GeneratedQuizOptionInput(
            clientOptionId: optionId,
            text: text,
            isCorrect:
                (rawOption['is_correct'] as bool?) ??
                optionId == correctOptionId,
          ),
        );
      }

      final expectedOptionCount = questionType == 'true_false' ? 2 : 4;
      if (options.length != expectedOptionCount) continue;
      if (options.where((option) => option.isCorrect).length != 1) continue;
      final resolvedQuestionType = questionType;
      if (resolvedQuestionType == null) continue;

      questions.add(
        GeneratedQuizQuestionInput(
          clientQuestionId:
              ((rawQuestion['id'] as String?)?.trim().isNotEmpty ?? false)
              ? (rawQuestion['id'] as String).trim()
              : 'q$i',
          questionType: resolvedQuestionType,
          prompt: prompt,
          difficulty:
              (rawQuestion['difficulty'] as String?)?.trim().isNotEmpty == true
              ? (rawQuestion['difficulty'] as String).trim()
              : 'university_revision',
          correctOptionId: correctOptionId,
          explanation: explanation,
          sourceSnippet: (rawQuestion['source_snippet'] as String?)?.trim(),
          options: options,
        ),
      );
    }

    if (questions.isEmpty) {
      throw const AppException('AI backend returned no usable quiz questions.');
    }

    return GeneratedQuizInput(
      title: ((json['quiz_title'] as String?)?.trim().isNotEmpty ?? false)
          ? (json['quiz_title'] as String).trim()
          : 'Generated Quiz',
      sourceMode: ((json['source_mode'] as String?)?.trim().isNotEmpty ?? false)
          ? (json['source_mode'] as String).trim()
          : 'note',
      sourceSummary: (json['source_summary'] as String?)?.trim(),
      sourceWarning: (json['source_warning'] as String?)?.trim(),
      questions: questions,
      provenance: GenerationProvenance.fromResponse(json['generation']),
    );
  }

  Future<GeneratedQuizInput> generateQuizFromNote({
    required NoteModel note,
    required String? pdfSourceText,
  }) async {
    if (!AiConfig.isConfigured) {
      throw const AppException(
        'AI backend is not configured. Provide AI_BACKEND_BASE_URL via --dart-define.',
      );
    }

    final accessToken = supabaseClient.auth.currentSession?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw const AppException('You must be signed in to generate AI quizzes.');
    }

    final noteContent = note.content.trim();
    final pdfText = pdfSourceText?.trim() ?? '';
    if (noteContent.isEmpty && pdfText.isEmpty) {
      throw const AppException(
        'Add a PDF source or write note content before generating a quiz.',
      );
    }

    final client = HttpClient();
    try {
      final request = await client.postUrl(
        Uri.parse('${AiConfig.baseUrl}/generate-quiz-from-note'),
      );
      request.headers.contentType = ContentType.json;
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $accessToken',
      );
      request.add(
        utf8.encode(
          jsonEncode({
            'note_id': note.id,
            'title': note.title,
            'content': noteContent,
            if (pdfText.isNotEmpty) 'pdf_source_text': pdfText,
          }),
        ),
      );

      final response = await request.close();
      final rawBody = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppException(
          buildQuizGenerationFailureMessage(
            statusCode: response.statusCode,
            rawBody: rawBody,
          ),
        );
      }

      final json = jsonDecode(rawBody);
      if (json is! Map<String, dynamic>) {
        throw const AppException('AI backend returned an invalid response.');
      }
      return parseGeneratedQuiz(json);
    } on SocketException {
      throw const AppException(
        'Cannot reach the AI backend. Check your connection and AI_BACKEND_BASE_URL, warm /health if hosted, then retry.',
      );
    } on HttpException {
      throw const AppException(
        'The AI backend connection closed unexpectedly. Check backend status, then retry quiz generation.',
      );
    } on FormatException {
      throw const AppException(
        'AI backend returned an unreadable response. Check backend logs, then retry quiz generation.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static String? _extractBackendError(String rawBody) {
    if (rawBody.trim().isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is String && error.trim().isNotEmpty) {
          return error.trim();
        }
      }
    } on FormatException {
      final trimmed = rawBody.trim();
      if (_looksLikeHtml(trimmed)) {
        return null;
      }
      return trimmed.length > 160 ? '${trimmed.substring(0, 160)}...' : trimmed;
    }

    return null;
  }

  static bool _looksLikeHtml(String value) {
    final normalized = value.toLowerCase();
    return normalized.startsWith('<!doctype html') ||
        normalized.startsWith('<html') ||
        normalized.contains('<title>') ||
        normalized.contains('<body');
  }
}
