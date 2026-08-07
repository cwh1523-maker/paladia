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

  List<MapEvidenceConnectionGroup> get connectionGroups {
    final examples = <MapEvidenceConnection>[];
    final groups = <MapEvidenceConnectionGroup>[];
    var exampleInsertIndex = -1;

    for (final connection in connections) {
      if (_isExampleRelationship(connection.displayLabel)) {
        if (exampleInsertIndex == -1) {
          exampleInsertIndex = groups.length;
        }
        examples.add(connection);
      } else {
        groups.add(MapEvidenceConnectionGroup.single(connection));
      }
    }

    if (examples.length > 1) {
      groups.insert(
        exampleInsertIndex,
        MapEvidenceConnectionGroup.examples(examples),
      );
    } else if (examples.length == 1) {
      groups.insert(
        exampleInsertIndex,
        MapEvidenceConnectionGroup.single(examples.single),
      );
    }
    return groups;
  }
}

class MapEvidenceConnectionGroup {
  const MapEvidenceConnectionGroup._({
    required this.label,
    required this.connections,
    required this.isCollection,
  });

  factory MapEvidenceConnectionGroup.single(MapEvidenceConnection connection) {
    return MapEvidenceConnectionGroup._(
      label: connection.displayLabel,
      connections: [connection],
      isCollection: false,
    );
  }

  factory MapEvidenceConnectionGroup.examples(
    List<MapEvidenceConnection> connections,
  ) {
    return MapEvidenceConnectionGroup._(
      label: 'Examples',
      connections: List.unmodifiable(connections),
      isCollection: true,
    );
  }

  final String label;
  final List<MapEvidenceConnection> connections;
  final bool isCollection;
}

bool _isExampleRelationship(String label) {
  final normalized = label.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return normalized == 'illustrates' ||
      normalized == 'is example of' ||
      normalized == 'is an example of';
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
