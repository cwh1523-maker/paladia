import 'package:flutter/services.dart';
import 'package:nexus/features/tags/data/tag_parser.dart';

class ActiveTagQuery {
  const ActiveTagQuery({
    required this.openingOffset,
    required this.contentStart,
    required this.cursorOffset,
    required this.partial,
    required this.closingOffset,
  });

  final int openingOffset;
  final int contentStart;
  final int cursorOffset;
  final String partial;
  final int? closingOffset;
}

class NoteTagEditing {
  const NoteTagEditing._();

  static TextEditingValue? expandOpeningBrackets({
    required TextEditingValue previous,
    required TextEditingValue current,
  }) {
    final selection = current.selection;
    if (!selection.isValid || !selection.isCollapsed) return null;
    if (current.text.length != previous.text.length + 1) return null;

    final cursor = selection.extentOffset;
    if (cursor < 2 || cursor > current.text.length) return null;
    if (current.text.substring(cursor - 2, cursor) != '[[') return null;

    final withoutInsertedBracket = current.text.replaceRange(
      cursor - 1,
      cursor,
      '',
    );
    if (withoutInsertedBracket != previous.text) return null;
    if (current.text.substring(cursor).startsWith(']]')) return null;

    return current.copyWith(
      text: current.text.replaceRange(cursor, cursor, ']]'),
      selection: TextSelection.collapsed(offset: cursor),
      composing: TextRange.empty,
    );
  }

  static ActiveTagQuery? findActiveTagQuery(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) return null;

    final text = value.text;
    final cursor = selection.extentOffset;
    if (cursor < 0 || cursor > text.length) return null;

    final openingOffset = text.lastIndexOf('[[', cursor);
    if (openingOffset < 0) return null;

    final contentStart = openingOffset + 2;
    final closingBeforeCursor = text.indexOf(']]', contentStart);
    if (closingBeforeCursor >= 0 && closingBeforeCursor < cursor) {
      return null;
    }

    final rawClosingOffset = text.indexOf(']]', cursor);
    final int? closingOffset = rawClosingOffset < 0 ? null : rawClosingOffset;
    final tokenEnd = closingOffset ?? cursor;
    if (tokenEnd < contentStart) return null;

    final nestedOpening = text.indexOf('[[', contentStart);
    if (nestedOpening >= 0 && nestedOpening < tokenEnd) return null;

    final partial = text.substring(contentStart, cursor);
    final draft = text.substring(contentStart, tokenEnd);
    if (!_isAllowedTagDraft(partial) || !_isAllowedTagDraft(draft)) {
      return null;
    }

    return ActiveTagQuery(
      openingOffset: openingOffset,
      contentStart: contentStart,
      cursorOffset: cursor,
      partial: partial,
      closingOffset: closingOffset,
    );
  }

  static TextEditingValue replaceActiveTagQuery({
    required TextEditingValue value,
    required ActiveTagQuery query,
    required String tagName,
  }) {
    final displayName = tagName.trim();
    if (displayName.isEmpty) return value;

    final closingOffset = query.closingOffset;
    if (closingOffset == null) {
      final nextText = value.text.replaceRange(
        query.contentStart,
        query.cursorOffset,
        '$displayName]]',
      );
      return value.copyWith(
        text: nextText,
        selection: TextSelection.collapsed(
          offset: query.contentStart + displayName.length + 2,
        ),
        composing: TextRange.empty,
      );
    }

    final nextText = value.text.replaceRange(
      query.contentStart,
      closingOffset,
      displayName,
    );
    return value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(
        offset: query.contentStart + displayName.length + 2,
      ),
      composing: TextRange.empty,
    );
  }

  static List<String> filterTagNames({
    required Iterable<String> tagNames,
    required String partial,
    int limit = 8,
  }) {
    final normalizedPartial = partial.trim().toLowerCase();
    final seen = <String>{};
    final matches = <String>[];

    for (final rawName in tagNames) {
      final name = rawName.trim();
      if (name.isEmpty) continue;

      final normalizedName = name.toLowerCase();
      if (!seen.add(normalizedName)) continue;
      if (normalizedPartial.isNotEmpty &&
          !normalizedName.contains(normalizedPartial)) {
        continue;
      }

      matches.add(name);
    }

    matches.sort((a, b) {
      final lowerA = a.toLowerCase();
      final lowerB = b.toLowerCase();
      final aStarts =
          normalizedPartial.isNotEmpty && lowerA.startsWith(normalizedPartial);
      final bStarts =
          normalizedPartial.isNotEmpty && lowerB.startsWith(normalizedPartial);
      if (aStarts != bStarts) return aStarts ? -1 : 1;
      return lowerA.compareTo(lowerB);
    });

    return matches.take(limit).toList(growable: false);
  }

  static bool _isAllowedTagDraft(String value) {
    if (value.isEmpty) return true;
    return TagParser.normalize(value) != null;
  }
}
