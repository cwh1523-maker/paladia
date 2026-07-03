import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/notes/presentation/note_read_tag_segments.dart';

void main() {
  group('NoteReadTagSegments.parse', () {
    test('shows valid bracket tags as display names', () {
      final segments = NoteReadTagSegments.parse(
        'Study [[Database Design]] with [[Normalization]].',
      );

      expect(
        segments.map((segment) => segment.text).join(),
        ('Study Database Design with Normalization.'),
      );
      expect(segments.map((segment) => segment.isTag), [
        false,
        true,
        false,
        true,
        false,
      ]);
    });

    test(
      'keeps repeated and whitespace-padded tags styled by display name',
      () {
        final segments = NoteReadTagSegments.parse(
          'Use [[ERD]], [[erd]], and [[ ERD ]] together.',
        );

        expect(
          segments
              .where((segment) => segment.isTag)
              .map((segment) => segment.text),
          ['ERD', 'erd', 'ERD'],
        );
      },
    );

    test('leaves invalid and malformed tag text plain', () {
      final content =
          'Ignore [[]] [[FYP/Backend]] [[Line\nBreak]] [[outer [[inner]] '
          'and [[unclosed';
      final segments = NoteReadTagSegments.parse(content);

      expect(segments.map((segment) => segment.text).join(), content);
      expect(segments.any((segment) => segment.isTag), isFalse);
    });

    test('continues styling valid tags after malformed spans', () {
      final segments = NoteReadTagSegments.parse(
        'Bad [[outer [[inner]] then [[Valid]].',
      );

      expect(
        segments
            .where((segment) => segment.isTag)
            .map((segment) => segment.text),
        ['Valid'],
      );
    });
  });
}
