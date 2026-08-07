import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/generation/data/generation_provenance.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:meta/meta.dart';

class GeneratedMapNodeInput {
  const GeneratedMapNodeInput({
    required this.clientNodeId,
    required this.label,
    required this.body,
    required this.nodeType,
    required this.evidence,
    required this.x,
    required this.y,
  });

  final String clientNodeId;
  final String label;
  final String? body;
  final String nodeType;
  final String? evidence;
  final double x;
  final double y;
}

class GeneratedMapEdgeInput {
  const GeneratedMapEdgeInput({
    required this.sourceClientNodeId,
    required this.targetClientNodeId,
    required this.label,
    required this.edgeType,
    required this.evidence,
  });

  final String sourceClientNodeId;
  final String targetClientNodeId;
  final String? label;
  final String edgeType;
  final String? evidence;
}

class MapsRepository {
  const MapsRepository();

  String _requireUserId() {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Not authenticated');
    }
    return userId;
  }

  @visibleForTesting
  static Future<MapModel> persistGeneratedMap({
    required Future<MapModel> Function() createMap,
    required Future<void> Function(String mapId) persistNodesAndEdges,
    required Future<void> Function(String mapId) rollbackMap,
  }) async {
    String? createdMapId;
    try {
      final createdMap = await createMap();
      createdMapId = createdMap.id;
      await persistNodesAndEdges(createdMapId);
      return createdMap;
    } catch (_) {
      if (createdMapId != null) {
        await rollbackMap(createdMapId);
      }
      rethrow;
    }
  }

  @visibleForTesting
  static Future<MapModel> finalizeGeneratedMapReplacement({
    required Future<MapModel> Function() persistFreshMap,
    required Future<void> Function(String freshMapId) cleanupSupersededMaps,
    required Future<void> Function(String freshMapId) rollbackFreshMap,
  }) async {
    final freshMap = await persistFreshMap();
    try {
      await cleanupSupersededMaps(freshMap.id);
      return freshMap;
    } catch (_) {
      await rollbackFreshMap(freshMap.id);
      rethrow;
    }
  }

  @visibleForTesting
  static Map<String, dynamic>? buildGeneratedEdgeRow({
    required String mapId,
    required GeneratedMapEdgeInput edge,
    required Map<String, String> nodeIdMap,
  }) {
    final sourceNodeId = nodeIdMap[edge.sourceClientNodeId];
    final targetNodeId = nodeIdMap[edge.targetClientNodeId];
    if (sourceNodeId == null || targetNodeId == null) {
      return null;
    }
    if (sourceNodeId == targetNodeId) {
      return null;
    }

    final evidence = edge.evidence?.trim();

    return {
      'map_id': mapId,
      'source_node_id': sourceNodeId,
      'target_node_id': targetNodeId,
      'label': edge.label,
      'edge_type': edge.edgeType,
      'metadata': {
        if (evidence != null && evidence.isNotEmpty) 'evidence': evidence,
      },
    };
  }

  Future<MapModel> createMapFromNote({
    required String noteId,
    required String title,
    bool isPinned = false,
    bool isTitleCustom = false,
    GenerationProvenance provenance = GenerationProvenance.unknown,
  }) async {
    final userId = _requireUserId();

    final row = await supabaseClient
        .from('maps')
        .insert({
          'owner_id': userId,
          'source_note_id': noteId,
          'title': title,
          'is_pinned': isPinned,
          'is_title_custom': isTitleCustom,
          ...provenance.toDatabaseColumns(),
        })
        .select()
        .single();

    return MapModel.fromMap(row);
  }

  Future<MapModel> createGeneratedMapFromNote({
    required String noteId,
    required String title,
    required List<GeneratedMapNodeInput> nodes,
    required List<GeneratedMapEdgeInput> edges,
    GenerationProvenance provenance = GenerationProvenance.unknown,
  }) async {
    final supersededMaps = await _fetchMapsForNote(noteId);
    final preservePinned = supersededMaps.any((map) => map.isPinned);
    final customTitle = resolveGeneratedMapTitle(
      generatedTitle: title,
      supersededMaps: supersededMaps,
    );

    return finalizeGeneratedMapReplacement(
      persistFreshMap: () => persistGeneratedMap(
        createMap: () => createMapFromNote(
          noteId: noteId,
          title: customTitle.title,
          isPinned: preservePinned,
          isTitleCustom: customTitle.isCustom,
          provenance: provenance,
        ),
        persistNodesAndEdges: (createdMapId) async {
          if (nodes.isEmpty) {
            return;
          }

          final nodeRows = await supabaseClient
              .from('map_nodes')
              .insert(
                nodes
                    .map(
                      (node) => {
                        'map_id': createdMapId,
                        'label': node.label,
                        'body': node.body,
                        'node_type': node.nodeType,
                        'x': node.x,
                        'y': node.y,
                        'metadata': {
                          'client_node_id': node.clientNodeId,
                          if (node.evidence != null &&
                              node.evidence!.trim().isNotEmpty)
                            'evidence': node.evidence,
                        },
                      },
                    )
                    .toList(),
              )
              .select('id,metadata');

          final nodeIdMap = <String, String>{};
          for (final dynamic raw in (nodeRows as List<dynamic>)) {
            final row = raw as Map<String, dynamic>;
            final metadata =
                (row['metadata'] as Map<String, dynamic>?) ?? const {};
            final clientNodeId = metadata['client_node_id'] as String?;
            final dbNodeId = row['id'] as String?;
            if (clientNodeId != null && dbNodeId != null) {
              nodeIdMap[clientNodeId] = dbNodeId;
            }
          }

          final edgeRows = <Map<String, dynamic>>[];
          for (final edge in edges) {
            final row = buildGeneratedEdgeRow(
              mapId: createdMapId,
              edge: edge,
              nodeIdMap: nodeIdMap,
            );
            if (row != null) {
              edgeRows.add(row);
            }
          }

          if (edgeRows.isNotEmpty) {
            await supabaseClient.from('map_edges').insert(edgeRows);
          }
        },
        rollbackMap: _rollbackGeneratedMap,
      ),
      cleanupSupersededMaps: (_) =>
          _deleteMaps(supersededMaps.map((map) => map.id).toList()),
      rollbackFreshMap: _rollbackGeneratedMap,
    );
  }

  Future<void> _deleteGeneratedMapRows(String mapId) async {
    final userId = _requireUserId();
    final ownedMap = await supabaseClient
        .from('maps')
        .select('id')
        .eq('id', mapId)
        .eq('owner_id', userId)
        .maybeSingle();
    if (ownedMap == null) {
      throw StateError('The map could not be permanently deleted.');
    }
    await supabaseClient.from('map_edges').delete().eq('map_id', mapId);
    await supabaseClient.from('map_nodes').delete().eq('map_id', mapId);
    await supabaseClient.from('maps').delete().eq('id', mapId);
  }

  Future<void> _rollbackGeneratedMap(String mapId) async {
    try {
      await _deleteGeneratedMapRows(mapId);
    } catch (_) {
      // Best-effort cleanup; preserve original failure from caller path.
    }
  }

  Future<void> deleteMap(String mapId) async {
    await _deleteGeneratedMapRows(mapId);
  }

  Future<void> deleteMapsForNote(String noteId) async {
    final maps = await _fetchAllMapsForNote(noteId);
    for (final map in maps) {
      await _deleteGeneratedMapRows(map.id);
    }
  }

  Future<List<MapModel>> _fetchMapsForNote(String noteId) async {
    final userId = _requireUserId();
    final rows = await supabaseClient
        .from('maps')
        .select()
        .eq('source_note_id', noteId)
        .eq('owner_id', userId)
        .isFilter('archived_at', null)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MapModel.fromMap)
        .toList();
  }

  Future<void> _deleteMaps(List<String> mapIds) async {
    for (final mapId in mapIds) {
      await _rollbackGeneratedMap(mapId);
    }
  }

  Future<List<MapModel>> fetchMaps() async {
    final userId = _requireUserId();
    final rows = await supabaseClient
        .from('maps')
        .select()
        .eq('owner_id', userId)
        .isFilter('archived_at', null)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MapModel.fromMap)
        .toList();
  }

  Future<List<MapModel>> fetchMapsForNote(String noteId) async {
    final userId = _requireUserId();
    final rows = await supabaseClient
        .from('maps')
        .select()
        .eq('source_note_id', noteId)
        .eq('owner_id', userId)
        .isFilter('archived_at', null)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MapModel.fromMap)
        .toList();
  }

  Future<void> updatePinned({
    required String mapId,
    required bool isPinned,
  }) async {
    final userId = _requireUserId();
    await supabaseClient
        .from('maps')
        .update({'is_pinned': isPinned})
        .eq('id', mapId)
        .eq('owner_id', userId);
  }

  @visibleForTesting
  static ({String title, bool isCustom}) resolveGeneratedMapTitle({
    required String generatedTitle,
    required List<MapModel> supersededMaps,
  }) {
    for (final map in supersededMaps) {
      if (map.isTitleCustom) {
        return (title: map.title, isCustom: true);
      }
    }
    return (title: generatedTitle, isCustom: false);
  }

  Future<List<MapModel>> fetchArchivedMaps() async {
    final userId = _requireUserId();
    final rows = await supabaseClient
        .from('maps')
        .select()
        .eq('owner_id', userId)
        .not('archived_at', 'is', null)
        .order('archived_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MapModel.fromMap)
        .toList();
  }

  Future<List<MapModel>> _fetchAllMapsForNote(String noteId) async {
    final userId = _requireUserId();
    final rows = await supabaseClient
        .from('maps')
        .select()
        .eq('source_note_id', noteId)
        .eq('owner_id', userId)
        .order('updated_at', ascending: false);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MapModel.fromMap)
        .toList();
  }

  Future<void> archiveMap(String mapId) async {
    final userId = _requireUserId();
    await supabaseClient
        .from('maps')
        .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', mapId)
        .eq('owner_id', userId)
        .isFilter('archived_at', null);
  }

  Future<void> restoreMap(String mapId) async {
    final userId = _requireUserId();
    await supabaseClient
        .from('maps')
        .update({'archived_at': null, 'archived_with_note_id': null})
        .eq('id', mapId)
        .eq('owner_id', userId)
        .isFilter('archived_with_note_id', null);
  }

  Future<void> renameMap({required String mapId, required String title}) async {
    final userId = _requireUserId();
    await supabaseClient
        .from('maps')
        .update({'title': title, 'is_title_custom': true})
        .eq('id', mapId)
        .eq('owner_id', userId);
  }

  Future<List<MapNodeModel>> fetchMapNodes(String mapId) async {
    final rows = await supabaseClient
        .from('map_nodes')
        .select()
        .eq('map_id', mapId)
        .order('created_at', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MapNodeModel.fromMap)
        .toList();
  }

  Future<List<MapEdgeModel>> fetchMapEdges(String mapId) async {
    final rows = await supabaseClient
        .from('map_edges')
        .select()
        .eq('map_id', mapId)
        .order('created_at', ascending: true);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(MapEdgeModel.fromMap)
        .toList();
  }

  Future<void> updateNodePosition({
    required String nodeId,
    required double x,
    required double y,
  }) async {
    await supabaseClient
        .from('map_nodes')
        .update({'x': x, 'y': y})
        .eq('id', nodeId);
  }
}
