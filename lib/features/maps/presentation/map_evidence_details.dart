import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';

enum MapEvidenceConnectionDirection { incoming, outgoing }

class MapEvidenceConnection {
  const MapEvidenceConnection({
    required this.direction,
    required this.edge,
    required this.connectedNode,
  });

  final MapEvidenceConnectionDirection direction;
  final MapEdgeModel edge;
  final MapNodeModel connectedNode;

  String get directionLabel {
    return switch (direction) {
      MapEvidenceConnectionDirection.incoming => 'Incoming from',
      MapEvidenceConnectionDirection.outgoing => 'Outgoing to',
    };
  }

  String get displayLabel {
    final label = edge.label?.trim();
    if (label != null && label.isNotEmpty) {
      return label;
    }

    final edgeType = edge.edgeType.trim();
    return edgeType.isEmpty ? 'Related' : edgeType;
  }
}

class MapEvidenceDetails {
  const MapEvidenceDetails({
    required this.selectedNode,
    required this.connections,
  });

  final MapNodeModel selectedNode;
  final List<MapEvidenceConnection> connections;
}

MapEvidenceDetails buildMapEvidenceDetails({
  required MapNodeModel selectedNode,
  required MapCanvasData data,
}) {
  final nodesById = {for (final node in data.nodes) node.id: node};
  final connections = <MapEvidenceConnection>[];

  for (final edge in data.edges) {
    if (edge.sourceNodeId == selectedNode.id) {
      final connectedNode = nodesById[edge.targetNodeId];
      if (connectedNode != null) {
        connections.add(
          MapEvidenceConnection(
            direction: MapEvidenceConnectionDirection.outgoing,
            edge: edge,
            connectedNode: connectedNode,
          ),
        );
      }
    } else if (edge.targetNodeId == selectedNode.id) {
      final connectedNode = nodesById[edge.sourceNodeId];
      if (connectedNode != null) {
        connections.add(
          MapEvidenceConnection(
            direction: MapEvidenceConnectionDirection.incoming,
            edge: edge,
            connectedNode: connectedNode,
          ),
        );
      }
    }
  }

  return MapEvidenceDetails(
    selectedNode: selectedNode,
    connections: connections,
  );
}
