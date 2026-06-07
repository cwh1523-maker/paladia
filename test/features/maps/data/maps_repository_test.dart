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
}
