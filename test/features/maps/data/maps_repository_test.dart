import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';

void main() {
  group('MapsRepository.persistGeneratedMap', () {
    const now = '2026-05-29T00:00:00.000Z';

    MapModel buildMap(String id) {
      return MapModel.fromMap({
        'id': id,
        'owner_id': 'owner-1',
        'source_note_id': 'note-1',
        'title': 'Generated Map',
        'is_pinned': false,
        'created_at': now,
        'updated_at': now,
      });
    }

    test('calls rollback when persistence fails after map creation', () async {
      final calls = <String>[];
      Object thrown = StateError('edge write failed');

      await expectLater(
        () => MapsRepository.persistGeneratedMap(
          createMap: () async {
            calls.add('create');
            return buildMap('map-123');
          },
          persistNodesAndEdges: (mapId) async {
            calls.add('persist:$mapId');
            throw thrown;
          },
          rollbackMap: (mapId) async {
            calls.add('rollback:$mapId');
          },
        ),
        throwsA(same(thrown)),
      );

      expect(calls, ['create', 'persist:map-123', 'rollback:map-123']);
    });

    test('does not call rollback when create map fails', () async {
      final calls = <String>[];
      Object thrown = StateError('create failed');

      await expectLater(
        () => MapsRepository.persistGeneratedMap(
          createMap: () async {
            calls.add('create');
            throw thrown;
          },
          persistNodesAndEdges: (mapId) async {
            calls.add('persist:$mapId');
          },
          rollbackMap: (mapId) async {
            calls.add('rollback:$mapId');
          },
        ),
        throwsA(same(thrown)),
      );

      expect(calls, ['create']);
    });

    test('returns created map when all steps succeed', () async {
      final calls = <String>[];
      final result = await MapsRepository.persistGeneratedMap(
        createMap: () async {
          calls.add('create');
          return buildMap('map-ok');
        },
        persistNodesAndEdges: (mapId) async {
          calls.add('persist:$mapId');
        },
        rollbackMap: (mapId) async {
          calls.add('rollback:$mapId');
        },
      );

      expect(result.id, 'map-ok');
      expect(calls, ['create', 'persist:map-ok']);
    });
  });

  group('MapsRepository.finalizeGeneratedMapReplacement', () {
    const now = '2026-05-29T00:00:00.000Z';

    MapModel buildMap(String id) {
      return MapModel.fromMap({
        'id': id,
        'owner_id': 'owner-1',
        'source_note_id': 'note-1',
        'title': 'Generated Map',
        'is_pinned': false,
        'created_at': now,
        'updated_at': now,
      });
    }

    test('rolls back fresh map if superseded cleanup fails', () async {
      final calls = <String>[];
      final thrown = StateError('cleanup failed');

      await expectLater(
        () => MapsRepository.finalizeGeneratedMapReplacement(
          persistFreshMap: () async {
            calls.add('persistFresh');
            return buildMap('map-new');
          },
          cleanupSupersededMaps: (mapId) async {
            calls.add('cleanup:$mapId');
            throw thrown;
          },
          rollbackFreshMap: (mapId) async {
            calls.add('rollback:$mapId');
          },
        ),
        throwsA(same(thrown)),
      );

      expect(calls, ['persistFresh', 'cleanup:map-new', 'rollback:map-new']);
    });

    test('returns fresh map when superseded cleanup succeeds', () async {
      final calls = <String>[];

      final result = await MapsRepository.finalizeGeneratedMapReplacement(
        persistFreshMap: () async {
          calls.add('persistFresh');
          return buildMap('map-new');
        },
        cleanupSupersededMaps: (mapId) async {
          calls.add('cleanup:$mapId');
        },
        rollbackFreshMap: (mapId) async {
          calls.add('rollback:$mapId');
        },
      );

      expect(result.id, 'map-new');
      expect(calls, ['persistFresh', 'cleanup:map-new']);
    });
  });

  group('MapsRepository.buildGeneratedEdgeRow', () {
    const nodeIdMap = {
      'client-a': 'node-a',
      'client-b': 'node-b',
    };

    test('persists trimmed edge evidence into metadata', () {
      final row = MapsRepository.buildGeneratedEdgeRow(
        mapId: 'map-1',
        nodeIdMap: nodeIdMap,
        edge: const GeneratedMapEdgeInput(
          sourceClientNodeId: 'client-a',
          targetClientNodeId: 'client-b',
          label: 'supports',
          edgeType: 'supports',
          evidence: '  Same source summary section.  ',
        ),
      );

      expect(row, isNotNull);
      expect(row!['map_id'], 'map-1');
      expect(row['source_node_id'], 'node-a');
      expect(row['target_node_id'], 'node-b');
      expect(row['label'], 'supports');
      expect(row['edge_type'], 'supports');
      expect(row['metadata'], {'evidence': 'Same source summary section.'});
    });

    test('keeps metadata empty when edge evidence is absent', () {
      final row = MapsRepository.buildGeneratedEdgeRow(
        mapId: 'map-1',
        nodeIdMap: nodeIdMap,
        edge: const GeneratedMapEdgeInput(
          sourceClientNodeId: 'client-a',
          targetClientNodeId: 'client-b',
          label: null,
          edgeType: 'related',
          evidence: '   ',
        ),
      );

      expect(row, isNotNull);
      expect(row!['metadata'], isEmpty);
    });

    test('skips edges with missing or self-loop node ids', () {
      final missingNodeRow = MapsRepository.buildGeneratedEdgeRow(
        mapId: 'map-1',
        nodeIdMap: nodeIdMap,
        edge: const GeneratedMapEdgeInput(
          sourceClientNodeId: 'client-a',
          targetClientNodeId: 'missing-client',
          label: null,
          edgeType: 'related',
          evidence: null,
        ),
      );
      final selfLoopRow = MapsRepository.buildGeneratedEdgeRow(
        mapId: 'map-1',
        nodeIdMap: const {'client-a': 'node-a', 'client-b': 'node-a'},
        edge: const GeneratedMapEdgeInput(
          sourceClientNodeId: 'client-a',
          targetClientNodeId: 'client-b',
          label: null,
          edgeType: 'related',
          evidence: null,
        ),
      );

      expect(missingNodeRow, isNull);
      expect(selfLoopRow, isNull);
    });
  });
}
