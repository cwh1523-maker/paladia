import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/tags/data/tag_color.dart';

void main() {
  group('TagColors', () {
    test('automatic colour is stable for the same tag identity', () {
      final first = TagColors.automaticForTagId('tag-1');
      final second = TagColors.automaticForTagId('tag-1');

      expect(first.key, second.key);
    });

    test('uses a saved allowed colour over the automatic assignment', () {
      final option = TagColors.resolve(tagId: 'tag-1', colorKey: 'clay');

      expect(option.key, 'clay');
    });

    test('falls back to automatic for an unknown saved colour', () {
      final option = TagColors.resolve(tagId: 'tag-1', colorKey: 'unknown');

      expect(option.key, TagColors.automaticForTagId('tag-1').key);
    });
  });
}
