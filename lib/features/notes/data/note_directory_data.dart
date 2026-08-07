import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/tags/data/tag_model.dart';

/// The directory's complete, user-owned data set loaded in one batch.
///
/// Presentation code can build tag-aware rows from this object without issuing
/// an additional request for each note.
class NoteDirectoryData {
  const NoteDirectoryData({
    required this.notes,
    required this.tags,
    required this.tagLinks,
  });

  final List<NoteModel> notes;
  final List<TagModel> tags;
  final List<NoteTagLinkModel> tagLinks;

  NoteDirectoryData copyWith({List<NoteModel>? notes}) {
    return NoteDirectoryData(
      notes: notes ?? this.notes,
      tags: tags,
      tagLinks: tagLinks,
    );
  }
}
