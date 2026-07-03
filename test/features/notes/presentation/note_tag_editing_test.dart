import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/notes/presentation/note_tag_editing.dart';

void main() {
  group('NoteTagEditing.expandOpeningBrackets', () {
    test('expands a typed opening tag and keeps cursor between brackets', () {
      const previous = TextEditingValue(
        text: 'Study [',
        selection: TextSelection.collapsed(offset: 7),
      );
      const current = TextEditingValue(
        text: 'Study [[',
        selection: TextSelection.collapsed(offset: 8),
      );

      final expanded = NoteTagEditing.expandOpeningBrackets(
        previous: previous,
        current: current,
      );

      expect(expanded?.text, 'Study [[]]');
      expect(expanded?.selection.extentOffset, 8);
    });

    test('does not expand when closing brackets already follow the cursor', () {
      const previous = TextEditingValue(
        text: '[[]]',
        selection: TextSelection.collapsed(offset: 2),
      );
      const current = TextEditingValue(
        text: '[[]]',
        selection: TextSelection.collapsed(offset: 2),
      );

      expect(
        NoteTagEditing.expandOpeningBrackets(
          previous: previous,
          current: current,
        ),
        isNull,
      );
    });
  });

  group('NoteTagEditing.findActiveTagQuery', () {
    test('finds an empty tag query inside expanded brackets', () {
      const value = TextEditingValue(
        text: 'Study [[]]',
        selection: TextSelection.collapsed(offset: 8),
      );

      final query = NoteTagEditing.findActiveTagQuery(value);

      expect(query?.partial, '');
      expect(query?.contentStart, 8);
      expect(query?.closingOffset, 8);
    });

    test('finds partial text before closing brackets', () {
      const value = TextEditingValue(
        text: 'Study [[Dat]] now',
        selection: TextSelection.collapsed(offset: 11),
      );

      final query = NoteTagEditing.findActiveTagQuery(value);

      expect(query?.partial, 'Dat');
      expect(query?.closingOffset, 11);
    });

    test('ignores cursor positions outside tag brackets', () {
      const value = TextEditingValue(
        text: 'Study [[Data]] now',
        selection: TextSelection.collapsed(offset: 14),
      );

      expect(NoteTagEditing.findActiveTagQuery(value), isNull);
    });

    test('ignores invalid path-like tag drafts', () {
      const value = TextEditingValue(
        text: 'Study [[FYP/Backend]]',
        selection: TextSelection.collapsed(offset: 19),
      );

      expect(NoteTagEditing.findActiveTagQuery(value), isNull);
    });
  });

  group('NoteTagEditing.replaceActiveTagQuery', () {
    test('replaces partial tag text with the selected display name', () {
      const value = TextEditingValue(
        text: 'Study [[Dat]] now',
        selection: TextSelection.collapsed(offset: 11),
      );
      final query = NoteTagEditing.findActiveTagQuery(value)!;

      final replaced = NoteTagEditing.replaceActiveTagQuery(
        value: value,
        query: query,
        tagName: 'Database Design',
      );

      expect(replaced.text, 'Study [[Database Design]] now');
      expect(replaced.selection.extentOffset, 25);
    });

    test('replaces empty expanded brackets with the selected display name', () {
      const value = TextEditingValue(
        text: 'Study [[]] now',
        selection: TextSelection.collapsed(offset: 8),
      );
      final query = NoteTagEditing.findActiveTagQuery(value)!;

      final replaced = NoteTagEditing.replaceActiveTagQuery(
        value: value,
        query: query,
        tagName: 'Tag',
      );

      expect(replaced.text, 'Study [[Tag]] now');
      expect(replaced.selection.extentOffset, 13);
    });

    test('adds closing brackets when replacing an unclosed tag query', () {
      const value = TextEditingValue(
        text: 'Study [[Dat',
        selection: TextSelection.collapsed(offset: 11),
      );
      final query = NoteTagEditing.findActiveTagQuery(value)!;

      final replaced = NoteTagEditing.replaceActiveTagQuery(
        value: value,
        query: query,
        tagName: 'Database Design',
      );

      expect(replaced.text, 'Study [[Database Design]]');
      expect(replaced.selection.extentOffset, 25);
    });
  });

  group('NoteTagEditing.filterTagNames', () {
    test(
      'filters tag names by partial text without duplicating identities',
      () {
        final names = NoteTagEditing.filterTagNames(
          tagNames: [
            'Database Design',
            'Normalization',
            'data model',
            'Database Design',
          ],
          partial: 'dat',
        );

        expect(names, ['data model', 'Database Design']);
      },
    );

    test('limits empty-query suggestions', () {
      final names = NoteTagEditing.filterTagNames(
        tagNames: ['C', 'A', 'B'],
        partial: '',
        limit: 2,
      );

      expect(names, ['A', 'B']);
    });

    test('returns an empty list when no existing tag matches', () {
      final names = NoteTagEditing.filterTagNames(
        tagNames: ['Database Design', 'Normalization'],
        partial: 'testrun',
      );

      expect(names, isEmpty);
    });
  });
}
