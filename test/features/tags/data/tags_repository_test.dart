import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/tags/data/tags_repository.dart';

void main() {
  group('TagsRepository.buildNoteTagSyncPlan', () {
    test('builds insert and delete plan from desired tag ids', () {
      final plan = TagsRepository.buildNoteTagSyncPlan(
        noteId: 'note-1',
        desiredTagIds: {'tag-b', 'tag-c'},
        existingTagIds: {'tag-a', 'tag-b'},
      );

      expect(plan.rowsToInsert, [
        {'note_id': 'note-1', 'tag_id': 'tag-c'},
      ]);
      expect(plan.tagIdsToDelete, ['tag-a']);
    });

    test('leaves plan empty when existing links already match', () {
      final plan = TagsRepository.buildNoteTagSyncPlan(
        noteId: 'note-1',
        desiredTagIds: {'tag-a', 'tag-b'},
        existingTagIds: {'tag-a', 'tag-b'},
      );

      expect(plan.rowsToInsert, isEmpty);
      expect(plan.tagIdsToDelete, isEmpty);
    });
  });
}
