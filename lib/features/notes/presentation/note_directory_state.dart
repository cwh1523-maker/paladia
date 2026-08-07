import 'package:meta/meta.dart';
import 'package:nexus/features/notes/data/note_directory_data.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/tags/data/tag_model.dart';

enum NoteDirectorySortField { lastEdited, dateCreated, title }

enum NoteDirectorySortDirection { ascending, descending }

extension NoteDirectorySortDirectionX on NoteDirectorySortDirection {
  NoteDirectorySortDirection get reversed {
    return switch (this) {
      NoteDirectorySortDirection.ascending =>
        NoteDirectorySortDirection.descending,
      NoteDirectorySortDirection.descending =>
        NoteDirectorySortDirection.ascending,
    };
  }
}

enum NoteDirectorySourceFilter { all, pdf, note }

enum NoteDirectoryPinnedFilter { all, pinned, unpinned }

@immutable
class NoteDirectoryFilters {
  const NoteDirectoryFilters({
    this.category,
    this.tagId,
    this.source = NoteDirectorySourceFilter.all,
    this.pinned = NoteDirectoryPinnedFilter.all,
  });

  final String? category;
  final String? tagId;
  final NoteDirectorySourceFilter source;
  final NoteDirectoryPinnedFilter pinned;

  bool get hasActiveFilters {
    return category != null ||
        tagId != null ||
        source != NoteDirectorySourceFilter.all ||
        pinned != NoteDirectoryPinnedFilter.all;
  }

  NoteDirectoryFilters copyWith({
    String? category,
    bool clearCategory = false,
    String? tagId,
    bool clearTagId = false,
    NoteDirectorySourceFilter? source,
    NoteDirectoryPinnedFilter? pinned,
  }) {
    return NoteDirectoryFilters(
      category: clearCategory ? null : category ?? this.category,
      tagId: clearTagId ? null : tagId ?? this.tagId,
      source: source ?? this.source,
      pinned: pinned ?? this.pinned,
    );
  }

  bool includes(NoteDirectoryEntry entry) {
    final selectedCategory = category;
    if (selectedCategory != null && entry.category != selectedCategory) {
      return false;
    }

    final selectedTagId = tagId;
    if (selectedTagId != null &&
        !entry.tags.any((tag) => tag.id == selectedTagId)) {
      return false;
    }

    if (source == NoteDirectorySourceFilter.pdf && !entry.hasPdfSource) {
      return false;
    }
    if (source == NoteDirectorySourceFilter.note && entry.hasPdfSource) {
      return false;
    }

    return switch (pinned) {
      NoteDirectoryPinnedFilter.all => true,
      NoteDirectoryPinnedFilter.pinned => entry.note.isPinned,
      NoteDirectoryPinnedFilter.unpinned => !entry.note.isPinned,
    };
  }
}

@immutable
class NoteDirectoryEntry {
  const NoteDirectoryEntry({required this.note, required this.tags});

  static const _legacyPdfCategoryPrefix = 'PDF: ';

  final NoteModel note;
  final List<TagModel> tags;

  TagModel? get primaryTag => tags.isEmpty ? null : tags.first;

  /// The editable category, excluding the legacy PDF filename convention.
  String? get category {
    final value = note.category?.trim();
    if (value == null ||
        value.isEmpty ||
        value.startsWith(_legacyPdfCategoryPrefix)) {
      return null;
    }
    return value;
  }

  /// Uses persisted source metadata first, while keeping old PDF notes visible.
  String? get pdfFileName {
    final persistedName = note.pdfSource?.fileName.trim();
    if (persistedName != null && persistedName.isNotEmpty) {
      return persistedName;
    }

    final value = note.category?.trim();
    if (value == null || !value.startsWith(_legacyPdfCategoryPrefix)) {
      return null;
    }
    final legacyName = value.substring(_legacyPdfCategoryPrefix.length).trim();
    return legacyName.isEmpty ? null : legacyName;
  }

  bool get hasPdfSource => pdfFileName != null;
}

@immutable
class NoteDirectorySnapshot {
  const NoteDirectorySnapshot({
    required this.entries,
    required this.availableTags,
  });

  final List<NoteDirectoryEntry> entries;
  final List<TagModel> availableTags;

  factory NoteDirectorySnapshot.fromRecords({
    required List<NoteModel> notes,
    required List<TagModel> tags,
    required List<NoteTagLinkModel> tagLinks,
  }) {
    final tagsById = {for (final tag in tags) tag.id: tag};
    final tagIdsByNoteId = <String, List<String>>{};
    for (final link in tagLinks) {
      if (!tagsById.containsKey(link.tagId)) continue;
      tagIdsByNoteId.putIfAbsent(link.noteId, () => <String>[]).add(link.tagId);
    }

    final entries = notes.map((note) {
      final noteTags = (tagIdsByNoteId[note.id] ?? const <String>[])
          .map((tagId) => tagsById[tagId])
          .whereType<TagModel>()
          .toList()
        ..sort(_compareTags);
      return NoteDirectoryEntry(note: note, tags: List.unmodifiable(noteTags));
    }).toList(growable: false);

    final sortedTags = List<TagModel>.of(tags)..sort(_compareTags);
    return NoteDirectorySnapshot(
      entries: List.unmodifiable(entries),
      availableTags: List.unmodifiable(sortedTags),
    );
  }

  factory NoteDirectorySnapshot.fromDirectoryData(NoteDirectoryData data) {
    return NoteDirectorySnapshot.fromRecords(
      notes: data.notes,
      tags: data.tags,
      tagLinks: data.tagLinks,
    );
  }

  List<String> get availableCategories {
    final categories = entries
        .map((entry) => entry.category)
        .whereType<String>()
        .toSet()
        .toList()
      ..sort();
    return List.unmodifiable(categories);
  }

  static int _compareTags(TagModel left, TagModel right) {
    final nameComparison = left.name.toLowerCase().compareTo(
      right.name.toLowerCase(),
    );
    return nameComparison != 0 ? nameComparison : left.id.compareTo(right.id);
  }
}

@immutable
class NoteDirectorySection {
  const NoteDirectorySection({
    required this.label,
    required this.entries,
    this.tag,
    this.isPinned = false,
  });

  final String label;
  final List<NoteDirectoryEntry> entries;
  final TagModel? tag;
  final bool isPinned;
}

@immutable
class NoteDirectoryState {
  const NoteDirectoryState({
    required this.snapshot,
    this.sortField = NoteDirectorySortField.lastEdited,
    this.sortDirection = NoteDirectorySortDirection.descending,
    this.filters = const NoteDirectoryFilters(),
  });

  final NoteDirectorySnapshot snapshot;
  final NoteDirectorySortField sortField;
  final NoteDirectorySortDirection sortDirection;
  final NoteDirectoryFilters filters;

  NoteDirectoryState selectSortField(NoteDirectorySortField nextField) {
    if (nextField == sortField) {
      return copyWith(sortDirection: sortDirection.reversed);
    }
    return copyWith(
      sortField: nextField,
      sortDirection: _defaultDirectionFor(nextField),
    );
  }

  NoteDirectoryState copyWith({
    NoteDirectorySnapshot? snapshot,
    NoteDirectorySortField? sortField,
    NoteDirectorySortDirection? sortDirection,
    NoteDirectoryFilters? filters,
  }) {
    return NoteDirectoryState(
      snapshot: snapshot ?? this.snapshot,
      sortField: sortField ?? this.sortField,
      sortDirection: sortDirection ?? this.sortDirection,
      filters: filters ?? this.filters,
    );
  }

  List<NoteDirectoryEntry> get filteredEntries {
    final entries = snapshot.entries.where(filters.includes).toList()
      ..sort(_compareEntries);
    return List.unmodifiable(entries);
  }

  List<NoteDirectorySection> get sections {
    final entries = filteredEntries;
    final pinnedEntries = entries
        .where((entry) => entry.note.isPinned)
        .toList(growable: false);
    final noteEntries = entries
        .where((entry) => !entry.note.isPinned)
        .toList(growable: false);

    final sections = <NoteDirectorySection>[
      if (pinnedEntries.isNotEmpty)
        NoteDirectorySection(
          label: 'Pinned',
          entries: pinnedEntries,
          isPinned: true,
        ),
    ];
    if (noteEntries.isEmpty) return List.unmodifiable(sections);

    final entriesByTagId = <String?, List<NoteDirectoryEntry>>{};
    final tagsById = <String, TagModel>{};
    for (final entry in noteEntries) {
      final tag = entry.primaryTag;
      entriesByTagId.putIfAbsent(tag?.id, () => <NoteDirectoryEntry>[]).add(entry);
      if (tag != null) {
        tagsById[tag.id] = tag;
      }
    }

    final tagIds = entriesByTagId.keys.toList()
      ..sort((left, right) {
        if (left == null) return 1;
        if (right == null) return -1;
        return tagsById[left]!.name.toLowerCase().compareTo(
              tagsById[right]!.name.toLowerCase(),
            );
      });
    for (final tagId in tagIds) {
      final tag = tagId == null ? null : tagsById[tagId];
      sections.add(
        NoteDirectorySection(
          label: tag?.name ?? 'No tag',
          tag: tag,
          entries: List.unmodifiable(entriesByTagId[tagId]!),
        ),
      );
    }
    return List.unmodifiable(sections);
  }

  int _compareEntries(NoteDirectoryEntry left, NoteDirectoryEntry right) {
    final comparison = switch (sortField) {
      NoteDirectorySortField.lastEdited => left.note.updatedAt.compareTo(
        right.note.updatedAt,
      ),
      NoteDirectorySortField.dateCreated => left.note.createdAt.compareTo(
        right.note.createdAt,
      ),
      NoteDirectorySortField.title => left.note.title.toLowerCase().compareTo(
        right.note.title.toLowerCase(),
      ),
    };
    final directedComparison = sortDirection == NoteDirectorySortDirection.ascending
        ? comparison
        : -comparison;
    if (directedComparison != 0) return directedComparison;

    final titleComparison = left.note.title.toLowerCase().compareTo(
      right.note.title.toLowerCase(),
    );
    return titleComparison != 0
        ? titleComparison
        : left.note.id.compareTo(right.note.id);
  }

  static NoteDirectorySortDirection _defaultDirectionFor(
    NoteDirectorySortField sortField,
  ) {
    return switch (sortField) {
      NoteDirectorySortField.lastEdited || NoteDirectorySortField.dateCreated =>
        NoteDirectorySortDirection.descending,
      NoteDirectorySortField.title => NoteDirectorySortDirection.ascending,
    };
  }
}
