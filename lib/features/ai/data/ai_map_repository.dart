import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';
import 'package:nexus/core/config/ai_config.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/generation/data/generation_provenance.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/notes/data/note_model.dart';

class AiGeneratedMapResult {
  const AiGeneratedMapResult({
    required this.mapTitle,
    required this.nodes,
    required this.edges,
    this.provenance = GenerationProvenance.unknown,
  });

  final String mapTitle;
  final List<GeneratedMapNodeInput> nodes;
  final List<GeneratedMapEdgeInput> edges;
  final GenerationProvenance provenance;
}

class AiMapRepository {
  const AiMapRepository();

  @visibleForTesting
  static String? extractGeneratedEvidence(Map<String, dynamic> row) {
    final directEvidence = (row['evidence'] as String?)?.trim();
    if (directEvidence != null && directEvidence.isNotEmpty) {
      return directEvidence;
    }

    final metadata = row['metadata'];
    if (metadata is! Map) {
      return null;
    }

    final metadataEvidence = metadata['evidence'];
    if (metadataEvidence is! String) {
      return null;
    }

    final trimmed = metadataEvidence.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @visibleForTesting
  static String buildGenerationFailureMessage({
    required int statusCode,
    required String rawBody,
  }) {
    final backendError = _extractBackendError(rawBody);
    final backendSuffix = backendError == null ? '' : ' Backend: $backendError';

    if (statusCode == 401) {
      return 'Your session could not be verified. Sign in again, then retry map generation.$backendSuffix';
    }
    if (statusCode == 403 || statusCode == 404) {
      return 'This note could not be verified for generation. Reopen the note from My Notes, save it, then retry.$backendSuffix';
    }
    if (statusCode == 500) {
      return 'The AI backend is not ready to generate maps. Check the backend environment or wait a moment, then retry.$backendSuffix';
    }
    if (statusCode == 502 || statusCode == 503 || statusCode == 504) {
      return 'The hosted AI backend may be waking up or temporarily unavailable. Warm the /health check, then retry.$backendSuffix';
    }

    return 'AI map generation failed ($statusCode). Check the backend status, then retry.$backendSuffix';
  }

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
          buildGenerationFailureMessage(
            statusCode: response.statusCode,
            rawBody: rawBody,
          ),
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
            evidence: extractGeneratedEvidence(row),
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
            evidence: extractGeneratedEvidence(rawEdge),
          ),
        );
      }

      return AiGeneratedMapResult(
        mapTitle: (mapTitle == null || mapTitle.isEmpty)
            ? '${note.title} Map'
            : mapTitle,
        nodes: nodes,
        edges: edges,
        provenance: GenerationProvenance.fromResponse(json['generation']),
      );
    } on SocketException {
      throw const AppException(
        'Cannot reach the AI backend. Check your connection and AI_BACKEND_BASE_URL, warm /health if hosted, then retry.',
      );
    } on HttpException {
      throw const AppException(
        'The AI backend connection closed unexpectedly. Check backend status, then retry generation.',
      );
    } on FormatException {
      throw const AppException(
        'AI backend returned an unreadable response. Check backend logs, then retry generation.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static String? _extractBackendError(String rawBody) {
    if (rawBody.trim().isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is String && error.trim().isNotEmpty) {
          return error.trim();
        }
      }
    } on FormatException {
      final trimmed = rawBody.trim();
      return trimmed.length > 160 ? '${trimmed.substring(0, 160)}...' : trimmed;
    }

    return null;
  }
}
