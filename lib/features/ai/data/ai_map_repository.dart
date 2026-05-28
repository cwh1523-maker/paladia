import 'dart:convert';
import 'dart:io';

import 'package:nexus/core/config/ai_config.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/notes/data/note_model.dart';

class AiGeneratedMapResult {
  const AiGeneratedMapResult({
    required this.mapTitle,
    required this.nodes,
    required this.edges,
  });

  final String mapTitle;
  final List<GeneratedMapNodeInput> nodes;
  final List<GeneratedMapEdgeInput> edges;
}

class AiMapRepository {
  const AiMapRepository();

  Future<AiGeneratedMapResult> generateMapFromNote(NoteModel note) async {
    if (!AiConfig.isConfigured) {
      throw const AppException(
        'AI backend is not configured. Provide AI_BACKEND_BASE_URL via --dart-define.',
      );
    }

    final accessToken = supabaseClient.auth.currentSession?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw const AppException('You must be signed in to generate AI maps.');
    }

    final client = HttpClient();
    try {
      final request = await client.postUrl(
        Uri.parse('${AiConfig.baseUrl}/generate-map-from-note'),
      );
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      request.add(
        utf8.encode(
          jsonEncode({
            'note_id': note.id,
            'title': note.title,
            'content': note.content,
          }),
        ),
      );

      final response = await request.close();
      final rawBody = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppException(
          'AI map generation failed (${response.statusCode}). ${rawBody.isEmpty ? '' : rawBody}',
        );
      }

      final json = jsonDecode(rawBody);
      if (json is! Map<String, dynamic>) {
        throw const AppException('AI backend returned an invalid response.');
      }

      final rawNodes = (json['nodes'] as List<dynamic>? ?? const []);
      final rawEdges = (json['edges'] as List<dynamic>? ?? const []);
      final mapTitle = (json['map_title'] as String?)?.trim();

      final nodes = <GeneratedMapNodeInput>[];
      for (var i = 0; i < rawNodes.length; i++) {
        final row = rawNodes[i];
        if (row is! Map<String, dynamic>) continue;
        final nodeId = (row['id'] as String?)?.trim();
        final label = (row['label'] as String?)?.trim() ?? '';
        if (label.isEmpty) continue;
        nodes.add(
          GeneratedMapNodeInput(
            clientNodeId: nodeId == null || nodeId.isEmpty ? 'n$i' : nodeId,
            label: label,
            body: (row['body'] as String?)?.trim(),
            nodeType: ((row['node_type'] as String?)?.trim().isNotEmpty ?? false)
                ? (row['node_type'] as String).trim()
                : 'concept',
            evidence: (row['evidence'] as String?)?.trim(),
            x: ((row['x'] as num?) ?? 0).toDouble(),
            y: ((row['y'] as num?) ?? 0).toDouble(),
          ),
        );
      }

      if (nodes.isEmpty) {
        throw const AppException('AI backend returned no nodes.');
      }

      final validNodeIds = nodes.map((node) => node.clientNodeId).toSet();
      final edges = <GeneratedMapEdgeInput>[];
      for (final rawEdge in rawEdges) {
        if (rawEdge is! Map<String, dynamic>) continue;
        final source = (rawEdge['source_id'] as String?)?.trim();
        final target = (rawEdge['target_id'] as String?)?.trim();
        if (source == null || target == null) continue;
        if (!validNodeIds.contains(source) || !validNodeIds.contains(target)) {
          continue;
        }
        edges.add(
          GeneratedMapEdgeInput(
            sourceClientNodeId: source,
            targetClientNodeId: target,
            label: (rawEdge['label'] as String?)?.trim(),
            edgeType: ((rawEdge['edge_type'] as String?)?.trim().isNotEmpty ?? false)
                ? (rawEdge['edge_type'] as String).trim()
                : 'related',
            evidence: (rawEdge['evidence'] as String?)?.trim(),
          ),
        );
      }

      return AiGeneratedMapResult(
        mapTitle: (mapTitle == null || mapTitle.isEmpty)
            ? '${note.title} Map'
            : mapTitle,
        nodes: nodes,
        edges: edges,
      );
    } on SocketException {
      throw const AppException(
        'Cannot reach AI backend. Check AI_BACKEND_BASE_URL and backend server status.',
      );
    } on FormatException {
      throw const AppException('AI backend returned malformed JSON.');
    } finally {
      client.close(force: true);
    }
  }
}

