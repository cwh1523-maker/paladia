class TagModel {
  const TagModel({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.normalizedName,
    required this.createdAt,
    required this.updatedAt,
    this.colorKey,
  });

  final String id;
  final String ownerId;
  final String name;
  final String normalizedName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? colorKey;

  factory TagModel.fromMap(Map<String, dynamic> map) {
    return TagModel(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      name: (map['name'] as String?) ?? '',
      normalizedName: (map['normalized_name'] as String?) ?? '',
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      colorKey: map['color_key'] as String?,
    );
  }
}

class NoteTagLinkModel {
  const NoteTagLinkModel({required this.noteId, required this.tagId});

  final String noteId;
  final String tagId;

  factory NoteTagLinkModel.fromMap(Map<String, dynamic> map) {
    return NoteTagLinkModel(
      noteId: map['note_id'] as String,
      tagId: map['tag_id'] as String,
    );
  }
}
