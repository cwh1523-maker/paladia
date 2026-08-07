import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';
import 'package:nexus/features/maps/presentation/map_evidence_details.dart';

void main() {
  group('buildMapEvidenceDetails', () {
    final now = DateTime.utc(2026, 6, 12);

    MapNodeModel node(String id, String label) {
      return MapNodeModel(
        id: id,
        mapId: 'map-1',
        label: label,
        body: null,
        nodeType: 'concept',
        x: 0,
        y: 0,
        metadata: const {},
        createdAt: now,
        updatedAt: now,
      );
    }

    MapEdgeModel edge({
      required String id,
      required String sourceNodeId,
      required String targetNodeId,
      String? label,
      String edgeType = 'related',
      Map<String, dynamic> metadata = const {},
    }) {
      return MapEdgeModel(
        id: id,
        mapId: 'map-1',
        sourceNodeId: sourceNodeId,
        targetNodeId: targetNodeId,
        label: label,
        edgeType: edgeType,
        metadata: metadata,
        createdAt: now,
        updatedAt: now,
      );
    }

    test('returns incoming and outgoing connections for selected node', () {
      final selected = node('node-a', 'Selected');
      final outgoingTarget = node('node-b', 'Target');
      final incomingSource = node('node-c', 'Source');
      final details = buildMapEvidenceDetails(
        selectedNode: selected,
        data: MapCanvasData(
          nodes: [selected, outgoingTarget, incomingSource],
          edges: [
            edge(
              id: 'edge-1',
              sourceNodeId: 'node-a',
              targetNodeId: 'node-b',
              label: 'supports',
              metadata: {'evidence': 'Edge quote'},
            ),
            edge(
              id: 'edge-2',
              sourceNodeId: 'node-c',
              targetNodeId: 'node-a',
              label: 'depends on',
            ),
          ],
          positions: const {},
        ),
      );

      expect(details.selectedNode, selected);
      expect(details.connections, hasLength(2));
      expect(
        details.connections[0].direction,
        MapEvidenceConnectionDirection.outgoing,
      );
      expect(details.connections[0].connectedNode, outgoingTarget);
      expect(details.connections[0].displayLabel, 'supports');
      expect(details.connections[0].edge.evidence, 'Edge quote');
      expect(
        details.connections[1].direction,
        MapEvidenceConnectionDirection.incoming,
      );
      expect(details.connections[1].connectedNode, incomingSource);
    });

    test('skips edges whose other node is not loaded', () {
      final selected = node('node-a', 'Selected');
      final details = buildMapEvidenceDetails(
        selectedNode: selected,
        data: MapCanvasData(
          nodes: [selected],
          edges: [
            edge(
              id: 'edge-1',
              sourceNodeId: 'node-a',
              targetNodeId: 'missing-node',
            ),
          ],
          positions: const {},
        ),
      );

      expect(details.connections, isEmpty);
    });

    test('falls back to edge type when edge label is absent', () {
      final selected = node('node-a', 'Selected');
      final target = node('node-b', 'Target');
      final details = buildMapEvidenceDetails(
        selectedNode: selected,
        data: MapCanvasData(
          nodes: [selected, target],
          edges: [
            edge(
              id: 'edge-1',
              sourceNodeId: 'node-a',
              targetNodeId: 'node-b',
              edgeType: 'related',
            ),
          ],
          positions: const {},
        ),
      );

      expect(details.connections.single.displayLabel, 'related');
    });

    test(
      'groups repeated example relationship variants for concise review',
      () {
        final selected = node('node-a', 'Fact definition');
        final space = node('node-b', 'Space fact');
        final biology = node('node-c', 'Biology fact');
        final history = node('node-d', 'History fact');
        final details = buildMapEvidenceDetails(
          selectedNode: selected,
          data: MapCanvasData(
            nodes: [selected, space, biology, history],
            edges: [
              edge(
                id: 'edge-1',
                sourceNodeId: 'node-b',
                targetNodeId: 'node-a',
                label: 'is example of',
              ),
              edge(
                id: 'edge-2',
                sourceNodeId: 'node-c',
                targetNodeId: 'node-a',
                label: 'is an example of',
              ),
              edge(
                id: 'edge-3',
                sourceNodeId: 'node-d',
                targetNodeId: 'node-a',
                label: 'illustrates',
              ),
            ],
            positions: const {},
          ),
        );

        expect(details.connectionGroups, hasLength(1));
        expect(details.connectionGroups.single.label, 'Examples');
        expect(details.connectionGroups.single.isCollection, isTrue);
        expect(details.connectionGroups.single.connections, hasLength(3));
      },
    );

    test('keeps a single example relationship as a regular connection', () {
      final selected = node('node-a', 'Definition');
      final example = node('node-b', 'Example');
      final details = buildMapEvidenceDetails(
        selectedNode: selected,
        data: MapCanvasData(
          nodes: [selected, example],
          edges: [
            edge(
              id: 'edge-1',
              sourceNodeId: 'node-b',
              targetNodeId: 'node-a',
              label: 'illustrates',
            ),
          ],
          positions: const {},
        ),
      );

      expect(details.connectionGroups, hasLength(1));
      expect(details.connectionGroups.single.isCollection, isFalse);
      expect(details.connectionGroups.single.label, 'illustrates');
    });
  });
}
