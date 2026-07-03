import 'package:nexus/features/tags/data/tag_parser.dart';

class NoteReadTagSegment {
  const NoteReadTagSegment({required this.text, required this.isTag});

  final String text;
  final bool isTag;
}

class NoteReadTagSegments {
  const NoteReadTagSegments._();

  static List<NoteReadTagSegment> parse(String content) {
    if (content.isEmpty) return const [];

    final segments = <NoteReadTagSegment>[];
    var searchStart = 0;

    while (searchStart < content.length) {
      final open = content.indexOf('[[', searchStart);
      if (open < 0) {
        _appendText(segments, content.substring(searchStart), isTag: false);
        break;
      }

      if (open > searchStart) {
        _appendText(
          segments,
          content.substring(searchStart, open),
          isTag: false,
        );
      }

      final close = content.indexOf(']]', open + 2);
      if (close < 0) {
        _appendText(segments, content.substring(open), isTag: false);
        break;
      }

      final nestedOpen = content.indexOf('[[', open + 2);
      final rawToken = content.substring(open, close + 2);
      final candidate = content.substring(open + 2, close).trim();
      final isValidTag =
          (nestedOpen < 0 || nestedOpen >= close) &&
          TagParser.normalize(candidate) != null;

      _appendText(
        segments,
        isValidTag ? candidate : rawToken,
        isTag: isValidTag,
      );
      searchStart = close + 2;
    }

    return segments;
  }

  static void _appendText(
    List<NoteReadTagSegment> segments,
    String text, {
    required bool isTag,
  }) {
    if (text.isEmpty) return;

    if (segments.isNotEmpty && segments.last.isTag == isTag) {
      final previous = segments.removeLast();
      segments.add(
        NoteReadTagSegment(text: previous.text + text, isTag: isTag),
      );
      return;
    }

    segments.add(NoteReadTagSegment(text: text, isTag: isTag));
  }
}
