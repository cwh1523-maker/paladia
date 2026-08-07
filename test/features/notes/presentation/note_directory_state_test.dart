import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/notes/data/note_directory_data.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/presentation/note_directory_state.dart';
import 'package:nexus/features/tags/data/tag_model.dart';

void main() {
  final historyTag = _tag(id: 'tag-history', name: 'History');
  final studyTag = _tag(id: 'tag-study', name: 'Study');
  final notes = <NoteModel>[
    _note(
      id: 'note-pinned',
      title: 'Pinned lecture',
      category: 'Lectures',
      isPinned: true,
      createdAt: DateTime.utc(2026, 8, 1),
      updatedAt: DateTime.utc(2026, 8, 3),
    ),
    _note(
      id: 'note-pdf',
      title: 'Source note',
      category: 'PDF: legacy-source.pdf',
      createdAt: DateTime.utc(2026, 8, 2),
      updatedAt: DateTime.utc(2026, 8, 4),
    ),
    _note(
      id: 'note-plain',
      title: 'Alphabetical note',
      category: 'Tutorials',
      createdAt: DateTime.utc(2026, 8, 3),
      updatedAt: DateTime.utc(2026, 8, 2),
    ),
  ];

  NoteDirectorySnapshot buildSnapshot() {
    return NoteDirectorySnapshot.fromRecords(
      notes: notes,
      tags: [studyTag, historyTag],
      tagLinks: const [
        NoteTagLinkModel(noteId: 'note-pinned', tagId: 'tag-study'),
        NoteTagLinkModel(noteId: 'note-pinned', tagId: 'tag-history'),
        NoteTagLinkModel(noteId: 'note-pdf', tagId: 'tag-history'),
        NoteTagLinkModel(noteId: 'missing-note', tagId: 'tag-study'),
        NoteTagLinkModel(noteId: 'note-plain', tagId: 'missing-tag'),
      ],
    );
  }

  test('projects all loaded tag data onto notes without per-note loading', () {
    final snapshot = NoteDirectorySnapshot.fromDirectoryData(
      NoteDirectoryData(
        notes: notes,
        tags: [studyTag, historyTag],
        tagLinks: const [
          NoteTagLinkModel(noteId: 'note-pinned', tagId: 'tag-study'),
          NoteTagLinkModel(noteId: 'note-pinned', tagId: 'tag-history'),
          NoteTagLinkModel(noteId: 'note-pdf', tagId: 'tag-history'),
          NoteTagLinkModel(noteId: 'missing-note', tagId: 'tag-study'),
          NoteTagLinkModel(noteId: 'note-plain', tagId: 'missing-tag'),
        ],
      ),
    );
    final pinnedEntry = snapshot.entries.firstWhere(
      (entry) => entry.note.id == 'note-pinned',
    );
    final legacyPdfEntry = snapshot.entries.firstWhere(
      (entry) => entry.note.id == 'note-pdf',
    );

    expect(
      pinnedEntry.tags.map((tag) => tag.name),
      ['History', 'Study'],
    );
    expect(legacyPdfEntry.pdfFileName, 'legacy-source.pdf');
    expect(legacyPdfEntry.category, isNull);
    expect(snapshot.availableCategories, ['Lectures', 'Tutorials']);
  });

  test('reselecting a sort field reverses its direction', () {
    final initialState = NoteDirectoryState(snapshot: buildSnapshot());
    final reversedState = initialState.selectSortField(
      NoteDirectorySortField.lastEdited,
    );
    final titleState = reversedState.selectSortField(NoteDirectorySortField.title);

    expect(reversedState.sortDirection, NoteDirectorySortDirection.ascending);
    expect(titleState.sortDirection, NoteDirectorySortDirection.ascending);
    expect(
      titleState.filteredEntries.map((entry) => entry.note.id),
      ['note-plain', 'note-pinned', 'note-pdf'],
    );
  });

  test('filters entries before splitting pinned and tag-aware groups', () {
    final state = NoteDirectoryState(
      snapshot: buildSnapshot(),
      filters: const NoteDirectoryFilters(
        tagId: 'tag-history',
        source: NoteDirectorySourceFilter.all,
      ),
    );

    expect(state.filteredEntries.map((entry) => entry.note.id), [
      'note-pdf',
      'note-pinned',
    ]);
    expect(state.sections.map((section) => section.label), ['Pinned', 'History']);
    expect(state.sections.first.entries.single.note.id, 'note-pinned');
    expect(state.sections.last.entries.single.note.id, 'note-pdf');
  });

  test('source and pin filters expose their active state', () {
    final filters = const NoteDirectoryFilters(
      source: NoteDirectorySourceFilter.pdf,
      pinned: NoteDirectoryPinnedFilter.unpinned,
    );
    final state = NoteDirectoryState(
      snapshot: buildSnapshot(),
      filters: filters,
    );

    expect(filters.hasActiveFilters, isTrue);
    expect(state.filteredEntries.single.note.id, 'note-pdf');
    expect(state.sections.single.label, 'History');
  });
}

NoteModel _note({
  required String id,
  required String title,
  required String? category,
  required DateTime createdAt,
  required DateTime updatedAt,
  bool isPinned = false,
}) {
  return NoteModel(
    id: id,
    ownerId: 'owner-1',
    title: title,
    content: '',
    category: category,
    pdfSource: null,
    isPinned: isPinned,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}

TagModel _tag({required String id, required String name}) {
  return TagModel(
    id: id,
    ownerId: 'owner-1',
    name: name,
    normalizedName: name.toLowerCase(),
    createdAt: DateTime.utc(2026, 8, 1),
    updatedAt: DateTime.utc(2026, 8, 1),
  );
}
