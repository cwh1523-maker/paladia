import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/notes/data/note_directory_data.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/note_pdf_storage_service.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/features/tags/data/tags_repository.dart';

class NotesRepository {
  const NotesRepository();

  static const _mapsRepository = MapsRepository();
  static const _pdfStorageService = NotePdfStorageService();
  static const _tagsRepository = TagsRepository();

  String _requireUserId() {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Not authenticated');
    }
    return userId;
  }

  Future<List<NoteModel>> fetchNotes() async {
    final userId = _requireUserId();
    final rows = await supabaseClient
        .from('notes')
        .select()
        .eq('owner_id', userId)
        .isFilter('archived_at', null)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(NoteModel.fromMap)
        .toList();
  }

  Future<List<NoteModel>> fetchArchivedNotes() async {
    final userId = _requireUserId();
    final rows = await supabaseClient
        .from('notes')
        .select()
        .eq('owner_id', userId)
        .not('archived_at', 'is', null)
        .order('archived_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(NoteModel.fromMap)
        .toList();
  }

  /// Loads the notes directory's tags and links alongside notes, rather than
  /// fetching them once per list row.
  Future<NoteDirectoryData> fetchDirectoryData() async {
    final results = await Future.wait([
      fetchNotes(),
      _tagsRepository.fetchTags(),
      _tagsRepository.fetchNoteTagLinks(),
    ]);

    return NoteDirectoryData(
      notes: results[0] as List<NoteModel>,
      tags: results[1] as List<TagModel>,
      tagLinks: results[2] as List<NoteTagLinkModel>,
    );
  }

  Future<NoteModel> createNote({
    required String title,
    required String content,
    String? category,
    NotePdfSourceRef? pdfSource,
  }) async {
    final userId = _requireUserId();

    final row = await supabaseClient
        .from('notes')
        .insert({
          'owner_id': userId,
          'title': title,
          'content': content,
          'category': category,
          'pdf_source_bucket': pdfSource?.bucket,
          'pdf_source_path': pdfSource?.path,
          'pdf_source_file_name': pdfSource?.fileName,
          'pdf_source_page_count': pdfSource?.pageCount,
        })
        .select()
        .single();

    final note = NoteModel.fromMap(row);
    await _tagsRepository.syncTagsForNote(note);
    return note;
  }

  Future<NoteModel> updateNote({
    required String id,
    required String title,
    required String content,
    String? category,
    NotePdfSourceRef? pdfSource,
  }) async {
    final userId = _requireUserId();
    final row = await supabaseClient
        .from('notes')
        .update({
          'title': title,
          'content': content,
          'category': category,
          'pdf_source_bucket': pdfSource?.bucket,
          'pdf_source_path': pdfSource?.path,
          'pdf_source_file_name': pdfSource?.fileName,
          'pdf_source_page_count': pdfSource?.pageCount,
        })
        .eq('id', id)
        .eq('owner_id', userId)
        .select()
        .single();

    final note = NoteModel.fromMap(row);
    await _tagsRepository.syncTagsForNote(note);
    return note;
  }

  Future<void> setPinned({
    required String noteId,
    required bool isPinned,
  }) async {
    final userId = _requireUserId();
    await supabaseClient
        .from('notes')
        .update({'is_pinned': isPinned})
        .eq('id', noteId)
        .eq('owner_id', userId);
  }

  Future<void> archiveNote(String noteId) async {
    await supabaseClient.rpc(
      'archive_note_with_outputs',
      params: {'target_note_id': noteId},
    );
  }

  Future<void> restoreNote(String noteId) async {
    await supabaseClient.rpc(
      'restore_note_with_outputs',
      params: {'target_note_id': noteId},
    );
  }

  Future<void> deleteNote(String id) async {
    final userId = _requireUserId();
    final sourceRow = await supabaseClient
        .from('notes')
        .select('pdf_source_bucket,pdf_source_path')
        .eq('id', id)
        .eq('owner_id', userId)
        .maybeSingle();

    final pdfSourceBucket = (sourceRow?['pdf_source_bucket'] as String?)
        ?.trim();
    final pdfSourcePath = (sourceRow?['pdf_source_path'] as String?)?.trim();
    if (pdfSourceBucket != null &&
        pdfSourceBucket.isNotEmpty &&
        pdfSourcePath != null &&
        pdfSourcePath.isNotEmpty) {
      await _pdfStorageService.deleteStoredSource(
        bucket: pdfSourceBucket,
        path: pdfSourcePath,
      );
    }

    await _mapsRepository.deleteMapsForNote(id);
    final deletedNote = await supabaseClient
        .from('notes')
        .delete()
        .eq('id', id)
        .eq('owner_id', userId)
        .select('id')
        .maybeSingle();
    if (deletedNote == null) {
      throw StateError('The note could not be permanently deleted.');
    }
  }
}
