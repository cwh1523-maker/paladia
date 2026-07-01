class MapEdgeModel {
  const MapEdgeModel({
    required this.id,
    required this.mapId,
    required this.sourceNodeId,
    required this.targetNodeId,
    required this.label,
    required this.edgeType,
    required this.metadata,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String mapId;
  final String sourceNodeId;
  final String targetNodeId;
  final String? label;
  final String edgeType;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime updatedAt;

  String? get evidence {
    final value = metadata['evidence'];
    if (value is! String) {
      return null;
    }

    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  factory MapEdgeModel.fromMap(Map<String, dynamic> map) {
    final rawMetadata = map['metadata'];
    final metadata = rawMetadata is Map
        ? Map<String, dynamic>.from(rawMetadata)
        : <String, dynamic>{};

    return MapEdgeModel(
      id: map['id'] as String,
      mapId: map['map_id'] as String,
      sourceNodeId: map['source_node_id'] as String,
      targetNodeId: map['target_node_id'] as String,
      label: map['label'] as String?,
      edgeType: (map['edge_type'] as String?) ?? 'related',
      metadata: metadata,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}
