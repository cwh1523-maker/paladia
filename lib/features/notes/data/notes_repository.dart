import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/notes/data/note_model.dart';

class NotesRepository {
  const NotesRepository();

  Future<List<NoteModel>> fetchNotes() async {
    final rows = await supabaseClient
        .from('notes')
        .select()
        .isFilter('archived_at', null)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(NoteModel.fromMap)
        .toList();
  }

  Future<NoteModel> createNote({
    required String title,
    required String content,
    String? category,
  }) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) {
      throw StateError('Not authenticated');
    }

    final row = await supabaseClient
        .from('notes')
        .insert({
          'owner_id': user.id,
          'title': title,
          'content': content,
          'category': category,
        })
        .select()
        .single();

    return NoteModel.fromMap(row);
  }

  Future<NoteModel> updateNote({
    required String id,
    required String title,
    required String content,
    String? category,
  }) async {
    final row = await supabaseClient
        .from('notes')
        .update({'title': title, 'content': content, 'category': category})
        .eq('id', id)
        .select()
        .single();

    return NoteModel.fromMap(row);
  }

  Future<void> deleteNote(String id) async {
    await supabaseClient
        .from('notes')
        .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id);
  }
}
