import 'package:nexus/features/generation/data/generation_provenance.dart';

class MapModel {
  const MapModel({
    required this.id,
    required this.ownerId,
    required this.sourceNoteId,
    required this.title,
    required this.isPinned,
    required this.createdAt,
    required this.updatedAt,
    this.archivedAt,
    this.isTitleCustom = false,
    this.archivedWithNoteId,
    this.provenance = GenerationProvenance.unknown,
  });

  final String id;
  final String ownerId;
  final String? sourceNoteId;
  final String title;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? archivedAt;
  final bool isTitleCustom;
  final String? archivedWithNoteId;
  final GenerationProvenance provenance;

  factory MapModel.fromMap(Map<String, dynamic> map) {
    return MapModel(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      sourceNoteId: map['source_note_id'] as String?,
      title: (map['title'] as String?) ?? '',
      isPinned: (map['is_pinned'] as bool?) ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      archivedAt: map['archived_at'] == null
          ? null
          : DateTime.parse(map['archived_at'] as String),
      isTitleCustom: (map['is_title_custom'] as bool?) ?? false,
      archivedWithNoteId: map['archived_with_note_id'] as String?,
      provenance: GenerationProvenance.fromDatabase(map),
    );
  }
}
