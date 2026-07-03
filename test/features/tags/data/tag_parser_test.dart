import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/tags/data/tag_parser.dart';

void main() {
  group('TagParser.parse', () {
    test('extracts bracketed tags from note content', () {
      final tags = TagParser.parse(
        'Link [[Database Design]] with [[Normalization]].',
      );

      expect(tags.map((tag) => tag.name), ['Database Design', 'Normalization']);
      expect(tags.map((tag) => tag.normalizedName), [
        'database design',
        'normalization',
      ]);
    });

    test('deduplicates tags by case-insensitive normalized identity', () {
      final tags = TagParser.parse(
        'Use [[ERD]], [[erd]], and [[ ERD ]] in one note.',
      );

      expect(tags, hasLength(1));
      expect(tags.single.name, 'ERD');
      expect(tags.single.normalizedName, 'erd');
    });

    test('ignores empty, path-like, multiline, and malformed tags', () {
      final tags = TagParser.parse(
        'Ignore [[]] [[  ]] [[FYP/Backend]] [[FYP\\Backend]] '
        '[[Line\nBreak]] [[Unclosed and [[nested [[Inner]] done.',
      );

      expect(tags, isEmpty);
    });

    test('keeps valid tags after malformed text', () {
      final tags = TagParser.parse(
        'Bad [[unclosed text before a later [[Valid Tag]] and [[Second]].',
      );

      expect(tags.map((tag) => tag.name), ['Second']);
    });
  });

  group('TagParser.normalize', () {
    test('trims display text and lowercases identity', () {
      expect(TagParser.normalize('  Data Model  '), 'data model');
    });

    test('rejects invalid identities', () {
      expect(TagParser.normalize(''), isNull);
      expect(TagParser.normalize('FYP/Backend'), isNull);
      expect(TagParser.normalize('FYP\\Backend'), isNull);
      expect(TagParser.normalize('Line\nBreak'), isNull);
      expect(TagParser.normalize('Bad]Tag'), isNull);
    });
  });
}
