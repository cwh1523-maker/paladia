class MapNodeModel {
  const MapNodeModel({
    required this.id,
    required this.mapId,
    required this.label,
    required this.body,
    required this.nodeType,
    required this.x,
    required this.y,
    required this.metadata,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String mapId;
  final String label;
  final String? body;
  final String nodeType;
  final double x;
  final double y;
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

  factory MapNodeModel.fromMap(Map<String, dynamic> map) {
    final rawMetadata = map['metadata'];
    final metadata = rawMetadata is Map
        ? Map<String, dynamic>.from(rawMetadata)
        : <String, dynamic>{};

    return MapNodeModel(
      id: map['id'] as String,
      mapId: map['map_id'] as String,
      label: (map['label'] as String?) ?? '',
      body: map['body'] as String?,
      nodeType: (map['node_type'] as String?) ?? 'concept',
      x: ((map['x'] as num?) ?? 0).toDouble(),
      y: ((map['y'] as num?) ?? 0).toDouble(),
      metadata: metadata,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}
