import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/notes/data/source_text_draft_merge.dart';

void main() {
  test('append adds source text below existing note content', () {
    final result = SourceTextDraftMerge.compose(
      currentContent: 'Existing notes',
      sourceText: 'Captured speech',
      replace: false,
    );

    expect(result, 'Existing notes\n\nCaptured speech');
  });

  test('append uses source text directly when the note is empty', () {
    final result = SourceTextDraftMerge.compose(
      currentContent: '   ',
      sourceText: 'Captured speech',
      replace: false,
    );

    expect(result, 'Captured speech');
  });

  test('replace discards current note content', () {
    final result = SourceTextDraftMerge.compose(
      currentContent: 'Existing notes',
      sourceText: 'Captured speech',
      replace: true,
    );

    expect(result, 'Captured speech');
  });

  test('empty source text leaves current note content unchanged', () {
    final result = SourceTextDraftMerge.compose(
      currentContent: 'Existing notes',
      sourceText: '   ',
      replace: false,
    );

    expect(result, 'Existing notes');
  });
}
