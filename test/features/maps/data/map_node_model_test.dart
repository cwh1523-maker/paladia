import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';

void main() {
  group('MapNodeModel.fromMap', () {
    const now = '2026-06-12T00:00:00.000Z';

    Map<String, dynamic> nodeMap({Map<String, dynamic>? metadata}) {
      final row = <String, dynamic>{
        'id': 'node-1',
        'map_id': 'map-1',
        'label': 'Node label',
        'body': 'Node body',
        'node_type': 'concept',
        'x': 12.0,
        'y': 24.0,
        'created_at': now,
        'updated_at': now,
      };
      if (metadata != null) {
        row['metadata'] = metadata;
      }
      return row;
    }

    test('parses evidence from metadata', () {
      final node = MapNodeModel.fromMap(
        nodeMap(metadata: {'evidence': '  Source quote from note.  '}),
      );

      expect(node.evidence, 'Source quote from note.');
    });

    test('defaults metadata for older nodes', () {
      final node = MapNodeModel.fromMap(nodeMap());

      expect(node.metadata, isEmpty);
      expect(node.evidence, isNull);
    });

    test('ignores blank or non-string evidence', () {
      final blankEvidence = MapNodeModel.fromMap(
        nodeMap(metadata: {'evidence': '   '}),
      );
      final nonStringEvidence = MapNodeModel.fromMap(
        nodeMap(metadata: {'evidence': 123}),
      );

      expect(blankEvidence.evidence, isNull);
      expect(nonStringEvidence.evidence, isNull);
    });
  });
}
