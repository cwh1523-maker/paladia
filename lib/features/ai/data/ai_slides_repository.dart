import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';
import 'package:nexus/core/config/ai_config.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/generation/data/generation_provenance.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/slides/data/generated_slide_deck_input.dart';

class AiSlidesRepository {
  const AiSlidesRepository();

  @visibleForTesting
  static String buildSlidesGenerationFailureMessage({
    required int statusCode,
    required String rawBody,
  }) {
    final isHtmlResponse = _looksLikeHtml(rawBody.trim());
    final backendError = isHtmlResponse ? null : _extractBackendError(rawBody);
    final backendSuffix = backendError == null ? '' : ' Backend: $backendError';

    if (statusCode == 401) {
      return 'Your session could not be verified. Sign in again, then retry slide generation.$backendSuffix';
    }
    if (statusCode == 403) {
      return 'This note could not be verified for slide generation. Reopen the note, save it, then retry.$backendSuffix';
    }
    if (statusCode == 404) {
      if (isHtmlResponse || backendError == null) {
        return 'Slide generation is not available on the deployed AI backend yet. Deploy the backend slides endpoint, then retry.';
      }
      return 'This note could not be verified for slide generation. Reopen the note, save it, then retry.$backendSuffix';
    }
    if (statusCode == 422) {
      return 'Add more PDF source text or note content before generating slides.$backendSuffix';
    }
    if (statusCode == 500) {
      return 'The AI backend is not ready to generate slides. Check the backend environment or wait a moment, then retry.$backendSuffix';
    }
    if (statusCode == 502 || statusCode == 503 || statusCode == 504) {
      return 'The hosted AI backend may be waking up or temporarily unavailable. Warm the /health check, then retry.$backendSuffix';
    }

    return 'AI slide generation failed ($statusCode). Check the backend status, then retry.$backendSuffix';
  }

  @visibleForTesting
  static GeneratedSlideDeckInput parseGeneratedSlideDeck(
    Map<String, dynamic> json,
  ) {
    final rawSlides = json['slides'];
    if (rawSlides is! List) {
      throw const AppException('AI backend returned an invalid slide deck.');
    }

    final slides = <GeneratedSlideInput>[];
    for (var i = 0; i < rawSlides.length; i++) {
      final rawSlide = rawSlides[i];
      if (rawSlide is! Map<String, dynamic>) continue;

      final title = (rawSlide['title'] as String?)?.trim();
      final learningGoal = (rawSlide['learning_goal'] as String?)?.trim();
      final layoutType = (rawSlide['layout_type'] as String?)?.trim();
      final rawBullets = rawSlide['bullets'];
      if (title == null ||
          title.isEmpty ||
          learningGoal == null ||
          learningGoal.isEmpty ||
          rawBullets is! List) {
        continue;
      }

      final bullets = _stringList(rawBullets);
      if (bullets.isEmpty || bullets.length > 4) continue;

      slides.add(
        GeneratedSlideInput(
          clientSlideId:
              ((rawSlide['id'] as String?)?.trim().isNotEmpty ?? false)
              ? (rawSlide['id'] as String).trim()
              : 'slide_${i + 1}',
          layoutType: _normalizeLayoutType(layoutType),
          title: title,
          learningGoal: learningGoal,
          bullets: bullets,
          studyNotes: (rawSlide['study_notes'] as String?)?.trim(),
          memoryHook: (rawSlide['memory_hook'] as String?)?.trim(),
          selfCheckQuestions: _stringList(rawSlide['self_check_questions']),
          evidenceSnippets: _parseEvidenceSnippets(
            rawSlide['evidence_snippets'],
          ),
          canvaLayoutHint: (rawSlide['canva_layout_hint'] as String?)?.trim(),
        ),
      );
    }

    if (slides.length < 4) {
      throw const AppException('AI backend returned too few usable slides.');
    }

    return GeneratedSlideDeckInput(
      title: ((json['deck_title'] as String?)?.trim().isNotEmpty ?? false)
          ? (json['deck_title'] as String).trim()
          : 'Generated Revision Deck',
      style: _normalizeStyle(json['style'] as String?),
      includeEvidence: (json['include_evidence'] as bool?) ?? true,
      sourceMode: ((json['source_mode'] as String?)?.trim().isNotEmpty ?? false)
          ? (json['source_mode'] as String).trim()
          : 'note',
      sourceSummary: (json['source_summary'] as String?)?.trim(),
      sourceWarning: (json['source_warning'] as String?)?.trim(),
      canvaOutline: (json['canva_outline'] as String?)?.trim(),
      slides: slides,
      provenance: GenerationProvenance.fromResponse(json['generation']),
    );
  }

  Future<GeneratedSlideDeckInput> generateSlidesFromNote({
    required NoteModel note,
    required String? pdfSourceText,
    String style = 'clean_light',
    bool includeEvidence = true,
    String? mapContext,
  }) async {
    if (!AiConfig.isConfigured) {
      throw const AppException(
        'AI backend is not configured. Provide AI_BACKEND_BASE_URL via --dart-define.',
      );
    }

    final accessToken = supabaseClient.auth.currentSession?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw const AppException('You must be signed in to generate AI slides.');
    }

    final noteContent = note.content.trim();
    final pdfText = pdfSourceText?.trim() ?? '';
    final mapText = mapContext?.trim() ?? '';
    if (noteContent.isEmpty && pdfText.isEmpty) {
      throw const AppException(
        'Add a PDF source or write note content before generating slides.',
      );
    }

    final client = HttpClient();
    try {
      final request = await client.postUrl(
        Uri.parse('${AiConfig.baseUrl}/generate-slides-from-note'),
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
            'style': _normalizeStyle(style),
            'include_evidence': includeEvidence,
            if (pdfText.isNotEmpty) 'pdf_source_text': pdfText,
            if (mapText.isNotEmpty) 'map_context': mapText,
          }),
        ),
      );

      final response = await request.close();
      final rawBody = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppException(
          buildSlidesGenerationFailureMessage(
            statusCode: response.statusCode,
            rawBody: rawBody,
          ),
        );
      }

      final json = jsonDecode(rawBody);
      if (json is! Map<String, dynamic>) {
        throw const AppException('AI backend returned an invalid response.');
      }
      return parseGeneratedSlideDeck(json);
    } on SocketException {
      throw const AppException(
        'Cannot reach the AI backend. Check your connection and AI_BACKEND_BASE_URL, warm /health if hosted, then retry.',
      );
    } on HttpException {
      throw const AppException(
        'The AI backend connection closed unexpectedly. Check backend status, then retry slide generation.',
      );
    } on FormatException {
      throw const AppException(
        'AI backend returned an unreadable response. Check backend logs, then retry slide generation.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }

  static List<GeneratedSlideEvidenceSnippetInput> _parseEvidenceSnippets(
    Object? value,
  ) {
    if (value is! List) return const [];
    final snippets = <GeneratedSlideEvidenceSnippetInput>[];
    for (final item in value) {
      if (item is String && item.trim().isNotEmpty) {
        snippets.add(
          GeneratedSlideEvidenceSnippetInput(
            text: item.trim(),
            source: 'Source material',
          ),
        );
      } else if (item is Map<String, dynamic>) {
        final text = (item['text'] as String?)?.trim();
        if (text == null || text.isEmpty) continue;
        snippets.add(
          GeneratedSlideEvidenceSnippetInput(
            text: text,
            source: ((item['source'] as String?)?.trim().isNotEmpty ?? false)
                ? (item['source'] as String).trim()
                : 'Source material',
          ),
        );
      }
    }
    return snippets;
  }

  static String _normalizeStyle(String? value) {
    final style = value?.trim();
    if (style == 'clean_light' ||
        style == 'dark_minimalist' ||
        style == 'neutral_simple') {
      return style!;
    }
    return 'clean_light';
  }

  static String _normalizeLayoutType(String? value) {
    final layoutType = value?.trim();
    const allowed = {
      'title_focus',
      'concept_cards',
      'relationship_flow',
      'process_steps',
      'comparison_table',
      'example_application',
      'revision_check',
      'summary',
    };
    if (layoutType != null && allowed.contains(layoutType)) {
      return layoutType;
    }
    return 'concept_cards';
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
