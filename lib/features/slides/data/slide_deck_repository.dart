import 'package:meta/meta.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/slides/data/generated_slide_deck_input.dart';
import 'package:nexus/features/slides/data/slide_deck_model.dart';

class SlideDeckRepository {
  const SlideDeckRepository();

  @visibleForTesting
  static Map<String, dynamic> buildSlideRow({
    required String deckId,
    required int position,
    required GeneratedSlideInput slide,
  }) {
    return {
      'deck_id': deckId,
      'position': position,
      'layout_type': slide.layoutType,
      'title': slide.title,
      'learning_goal': slide.learningGoal,
      'bullets': slide.bullets,
      'study_notes': slide.studyNotes,
      'memory_hook': slide.memoryHook,
      'self_check_questions': slide.selfCheckQuestions,
      'evidence_snippets': [
        for (final snippet in slide.evidenceSnippets)
          {'text': snippet.text, 'source': snippet.source},
      ],
      'canva_layout_hint': slide.canvaLayoutHint,
      'metadata': {'client_slide_id': slide.clientSlideId},
    };
  }

  Future<SlideDeckModel> createGeneratedSlideDeckFromNote({
    required String noteId,
    required GeneratedSlideDeckInput deck,
  }) async {
    final supersededDecks = await fetchDecksForNote(noteId);

    final createdDeck = await _persistGeneratedDeck(noteId: noteId, deck: deck);
    try {
      await _deleteDecks(
        supersededDecks.map((deck) => deck.id).toList(growable: false),
      );
      return createdDeck;
    } catch (_) {
      await _rollbackGeneratedDeck(createdDeck.id);
      rethrow;
    }
  }

  Future<SlideDeckModel> _persistGeneratedDeck({
    required String noteId,
    required GeneratedSlideDeckInput deck,
  }) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) {
      throw StateError('Not authenticated');
    }

    String? createdDeckId;
    try {
      final deckRow = await supabaseClient
          .from('slide_decks')
          .insert({
            'owner_id': user.id,
            'source_note_id': noteId,
            'title': deck.title,
            'style': deck.style,
            'source_mode': deck.sourceMode,
            'source_summary': deck.sourceSummary,
            'source_warning': deck.sourceWarning,
            'include_evidence': deck.includeEvidence,
            'canva_outline': deck.canvaOutline,
            ...deck.provenance.toDatabaseColumns(),
          })
          .select()
          .single();

      final createdDeck = SlideDeckModel.fromMap(deckRow);
      createdDeckId = createdDeck.id;

      if (deck.slides.isNotEmpty) {
        await supabaseClient.from('slide_deck_slides').insert([
          for (var i = 0; i < deck.slides.length; i++)
            buildSlideRow(
              deckId: createdDeck.id,
              position: i + 1,
              slide: deck.slides[i],
            ),
        ]);
      }

      return createdDeck;
    } catch (_) {
      if (createdDeckId != null) {
        await _rollbackGeneratedDeck(createdDeckId);
      }
      rethrow;
    }
  }

  Future<List<SlideDeckModel>> fetchDecksForNote(String noteId) async {
    final rows = await supabaseClient
        .from('slide_decks')
        .select()
        .eq('source_note_id', noteId)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(SlideDeckModel.fromMap)
        .toList();
  }

  Future<SlideDeckModel?> fetchLatestDeckForNote(String noteId) async {
    final decks = await fetchDecksForNote(noteId);
    return decks.isEmpty ? null : decks.first;
  }

  Future<List<SlideDeckSlideModel>> fetchSlides(
    String deckId, {
    bool includeDeleted = false,
  }) async {
    var query = supabaseClient
        .from('slide_deck_slides')
        .select()
        .eq('deck_id', deckId);
    if (!includeDeleted) {
      query = query.eq('is_deleted', false);
    }
    final rows = await query.order('position', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(SlideDeckSlideModel.fromMap)
        .toList();
  }

  Future<SlideDeckWithSlides?> fetchLatestDeckWithSlidesForNote(
    String noteId, {
    bool includeDeleted = true,
  }) async {
    final deck = await fetchLatestDeckForNote(noteId);
    if (deck == null) return null;
    final slides = await fetchSlides(deck.id, includeDeleted: includeDeleted);
    return SlideDeckWithSlides(deck: deck, slides: slides);
  }

  Future<void> softDeleteSlide(String slideId) async {
    await supabaseClient
        .from('slide_deck_slides')
        .update({
          'is_deleted': true,
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', slideId);
  }

  Future<void> restoreSlide(String slideId) async {
    await supabaseClient
        .from('slide_deck_slides')
        .update({'is_deleted': false, 'deleted_at': null})
        .eq('id', slideId);
  }

  Future<void> _deleteDecks(List<String> deckIds) async {
    for (final deckId in deckIds) {
      await _rollbackGeneratedDeck(deckId);
    }
  }

  Future<void> _rollbackGeneratedDeck(String deckId) async {
    try {
      await supabaseClient.from('slide_decks').delete().eq('id', deckId);
    } catch (_) {
      // Best-effort cleanup; preserve the original failure.
    }
  }
}
