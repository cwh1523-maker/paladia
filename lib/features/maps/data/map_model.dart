class MapModel {
  const MapModel({
    required this.id,
    required this.ownerId,
    required this.sourceNoteId,
    required this.title,
    required this.isPinned,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final String? sourceNoteId;
  final String title;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory MapModel.fromMap(Map<String, dynamic> map) {
    return MapModel(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      sourceNoteId: map['source_note_id'] as String?,
      title: (map['title'] as String?) ?? '',
      isPinned: (map['is_pinned'] as bool?) ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}
