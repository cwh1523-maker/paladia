import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';

void main() {
  group('MapEdgeModel.fromMap', () {
    const now = '2026-06-12T00:00:00.000Z';

    Map<String, dynamic> edgeMap({Map<String, dynamic>? metadata}) {
      final row = <String, dynamic>{
        'id': 'edge-1',
        'map_id': 'map-1',
        'source_node_id': 'node-a',
        'target_node_id': 'node-b',
        'label': 'supports',
        'edge_type': 'supports',
        'created_at': now,
        'updated_at': now,
      };
      if (metadata != null) {
        row['metadata'] = metadata;
      }
      return row;
    }

    test('parses evidence from metadata', () {
      final edge = MapEdgeModel.fromMap(
        edgeMap(metadata: {'evidence': '  Related by source section 2.  '}),
      );

      expect(edge.metadata['evidence'], '  Related by source section 2.  ');
      expect(edge.evidence, 'Related by source section 2.');
    });

    test('defaults metadata for older edges', () {
      final edge = MapEdgeModel.fromMap(edgeMap());

      expect(edge.metadata, isEmpty);
      expect(edge.evidence, isNull);
    });

    test('ignores blank or non-string evidence', () {
      final blankEvidence = MapEdgeModel.fromMap(
        edgeMap(metadata: {'evidence': '   '}),
      );
      final nonStringEvidence = MapEdgeModel.fromMap(
        edgeMap(metadata: {'evidence': 123}),
      );

      expect(blankEvidence.evidence, isNull);
      expect(nonStringEvidence.evidence, isNull);
    });
  });
}
