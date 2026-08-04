import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/tags/data/tag_model.dart';

void main() {
  test('TagModel.fromMap parses persisted tag row', () {
    final tag = TagModel.fromMap({
      'id': 'tag-1',
      'owner_id': 'owner-1',
      'name': 'Database Design',
      'normalized_name': 'database design',
      'color_key': 'sage',
      'created_at': '2026-07-03T00:00:00.000Z',
      'updated_at': '2026-07-03T00:00:00.000Z',
    });

    expect(tag.id, 'tag-1');
    expect(tag.ownerId, 'owner-1');
    expect(tag.name, 'Database Design');
    expect(tag.normalizedName, 'database design');
    expect(tag.colorKey, 'sage');
    expect(tag.createdAt, DateTime.parse('2026-07-03T00:00:00.000Z'));
    expect(tag.updatedAt, DateTime.parse('2026-07-03T00:00:00.000Z'));
  });

  test('NoteTagLinkModel.fromMap parses join row', () {
    final link = NoteTagLinkModel.fromMap({
      'note_id': 'note-1',
      'tag_id': 'tag-1',
    });

    expect(link.noteId, 'note-1');
    expect(link.tagId, 'tag-1');
  });
}
