import 'package:meta/meta.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/features/tags/data/tag_parser.dart';

class TagsRepository {
  const TagsRepository();

  Future<List<TagModel>> fetchTags() async {
    final rows = await supabaseClient
        .from('tags')
        .select()
        .order('name', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(TagModel.fromMap)
        .toList();
  }

  Future<List<NoteTagLinkModel>> fetchNoteTagLinks() async {
    final rows = await supabaseClient.from('note_tags').select();

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(NoteTagLinkModel.fromMap)
        .toList();
  }

  Future<void> deleteLinksForNote(String noteId) async {
    await supabaseClient.from('note_tags').delete().eq('note_id', noteId);
  }

  Future<void> renameTag({
    required String tagId,
    required String newName,
  }) async {
    final normalizedName = TagParser.normalize(newName);
    if (normalizedName == null) {
      throw ArgumentError.value(newName, 'newName', 'Invalid tag name');
    }

    await supabaseClient.rpc<void>(
      'rename_note_tag',
      params: {'p_tag_id': tagId, 'p_new_name': newName.trim()},
    );
  }

  Future<void> deleteTag({
    required String tagId,
    required String confirmationName,
  }) async {
    await supabaseClient.rpc<void>(
      'delete_note_tag',
      params: {
        'p_tag_id': tagId,
        'p_confirmation_name': confirmationName,
      },
    );
  }

  Future<void> updateTagColor({
    required String tagId,
    required String? colorKey,
  }) async {
    await supabaseClient
        .from('tags')
        .update({'color_key': colorKey})
        .eq('id', tagId);
  }

  Future<List<TagModel>> fetchTagsForNote(String noteId) async {
    final linkRows = await supabaseClient
        .from('note_tags')
        .select('tag_id')
        .eq('note_id', noteId);
    final tagIds = (linkRows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map((row) => row['tag_id'] as String?)
        .whereType<String>()
        .toList(growable: false);

    if (tagIds.isEmpty) {
      return const <TagModel>[];
    }

    final rows = await supabaseClient
        .from('tags')
        .select()
        .inFilter('id', tagIds)
        .order('name', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(TagModel.fromMap)
        .toList();
  }

  Future<void> syncTagsForNote(NoteModel note) async {
    final parsedTags = TagParser.parse(note.content);
    if (parsedTags.isEmpty) {
      await deleteLinksForNote(note.id);
      return;
    }

    await _insertMissingTags(ownerId: note.ownerId, parsedTags: parsedTags);
    final tags = await _fetchTagsByNormalizedName(
      ownerId: note.ownerId,
      normalizedNames: parsedTags
          .map((tag) => tag.normalizedName)
          .toList(growable: false),
    );
    final tagIds = tags.map((tag) => tag.id).toSet();
    final existingLinks = await _fetchNoteTagLinksForNote(note.id);
    final syncPlan = buildNoteTagSyncPlan(
      noteId: note.id,
      desiredTagIds: tagIds,
      existingTagIds: existingLinks.map((link) => link.tagId).toSet(),
    );

    for (final staleTagId in syncPlan.tagIdsToDelete) {
      await supabaseClient
          .from('note_tags')
          .delete()
          .eq('note_id', note.id)
          .eq('tag_id', staleTagId);
    }

    if (syncPlan.rowsToInsert.isNotEmpty) {
      await supabaseClient.from('note_tags').insert(syncPlan.rowsToInsert);
    }
  }

  Future<void> _insertMissingTags({
    required String ownerId,
    required List<ParsedTag> parsedTags,
  }) async {
    final existingTags = await _fetchTagsByNormalizedName(
      ownerId: ownerId,
      normalizedNames: parsedTags
          .map((tag) => tag.normalizedName)
          .toList(growable: false),
    );
    final existingNormalizedNames = existingTags
        .map((tag) => tag.normalizedName)
        .toSet();
    final rowsToInsert = parsedTags
        .where((tag) => !existingNormalizedNames.contains(tag.normalizedName))
        .map(
          (tag) => {
            'owner_id': ownerId,
            'name': tag.name,
            'normalized_name': tag.normalizedName,
          },
        )
        .toList(growable: false);

    if (rowsToInsert.isEmpty) return;
    await supabaseClient.from('tags').insert(rowsToInsert);
  }

  Future<List<TagModel>> _fetchTagsByNormalizedName({
    required String ownerId,
    required List<String> normalizedNames,
  }) async {
    final uniqueNames = normalizedNames.toSet().toList(growable: false);
    if (uniqueNames.isEmpty) {
      return const <TagModel>[];
    }

    final rows = await supabaseClient
        .from('tags')
        .select()
        .eq('owner_id', ownerId)
        .inFilter('normalized_name', uniqueNames);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(TagModel.fromMap)
        .toList();
  }

  Future<List<NoteTagLinkModel>> _fetchNoteTagLinksForNote(
    String noteId,
  ) async {
    final rows = await supabaseClient
        .from('note_tags')
        .select()
        .eq('note_id', noteId);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(NoteTagLinkModel.fromMap)
        .toList();
  }

  @visibleForTesting
  static NoteTagSyncPlan buildNoteTagSyncPlan({
    required String noteId,
    required Set<String> desiredTagIds,
    required Set<String> existingTagIds,
  }) {
    final tagIdsToInsert = desiredTagIds.difference(existingTagIds).toList()
      ..sort();
    final tagIdsToDelete = existingTagIds.difference(desiredTagIds).toList()
      ..sort();

    return NoteTagSyncPlan(
      rowsToInsert: tagIdsToInsert
          .map((tagId) => {'note_id': noteId, 'tag_id': tagId})
          .toList(growable: false),
      tagIdsToDelete: tagIdsToDelete,
    );
  }
}

class NoteTagSyncPlan {
  const NoteTagSyncPlan({
    required this.rowsToInsert,
    required this.tagIdsToDelete,
  });

  final List<Map<String, dynamic>> rowsToInsert;
  final List<String> tagIdsToDelete;
}
