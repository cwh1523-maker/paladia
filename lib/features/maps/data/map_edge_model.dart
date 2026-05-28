class MapEdgeModel {
  const MapEdgeModel({
    required this.id,
    required this.mapId,
    required this.sourceNodeId,
    required this.targetNodeId,
    required this.label,
    required this.edgeType,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String mapId;
  final String sourceNodeId;
  final String targetNodeId;
  final String? label;
  final String edgeType;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory MapEdgeModel.fromMap(Map<String, dynamic> map) {
    return MapEdgeModel(
      id: map['id'] as String,
      mapId: map['map_id'] as String,
      sourceNodeId: map['source_node_id'] as String,
      targetNodeId: map['target_node_id'] as String,
      label: map['label'] as String?,
      edgeType: (map['edge_type'] as String?) ?? 'related',
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}
