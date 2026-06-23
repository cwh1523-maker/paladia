import 'dart:io';

import 'package:nexus/core/config/ai_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum WorkspaceStatusTone { success, warning, error }

class WorkspaceStatusState {
  const WorkspaceStatusState({required this.label, required this.tone});

  final String label;
  final WorkspaceStatusTone tone;
}

class WorkspaceStatusSnapshot {
  const WorkspaceStatusSnapshot({
    required this.session,
    required this.supabase,
    required this.backend,
  });

  final WorkspaceStatusState session;
  final WorkspaceStatusState supabase;
  final WorkspaceStatusState backend;
}

class WorkspaceStatusRepository {
  const WorkspaceStatusRepository();

  Future<WorkspaceStatusSnapshot> load() async {
    final session = Supabase.instance.client.auth.currentSession;
    final sessionState = session == null
        ? const WorkspaceStatusState(
            label: 'No session',
            tone: WorkspaceStatusTone.error,
          )
        : const WorkspaceStatusState(
            label: 'Active',
            tone: WorkspaceStatusTone.success,
          );

    final checks = await Future.wait<WorkspaceStatusState>([
      _checkSupabaseReachability(),
      _checkBackendReachability(),
    ]);

    return WorkspaceStatusSnapshot(
      session: sessionState,
      supabase: checks[0],
      backend: checks[1],
    );
  }

  Future<WorkspaceStatusState> _checkSupabaseReachability() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return const WorkspaceStatusState(
        label: 'Signed out',
        tone: WorkspaceStatusTone.warning,
      );
    }

    try {
      await Supabase.instance.client
          .from('profiles')
          .select('id')
          .eq('id', user.id)
          .maybeSingle();
      return const WorkspaceStatusState(
        label: 'Reachable',
        tone: WorkspaceStatusTone.success,
      );
    } catch (_) {
      return const WorkspaceStatusState(
        label: 'Unavailable',
        tone: WorkspaceStatusTone.error,
      );
    }
  }

  Future<WorkspaceStatusState> _checkBackendReachability() async {
    if (!AiConfig.isConfigured) {
      return const WorkspaceStatusState(
        label: 'Not configured',
        tone: WorkspaceStatusTone.warning,
      );
    }

    final client = HttpClient();
    try {
      final request = await client
          .getUrl(Uri.parse('${AiConfig.baseUrl}/health'))
          .timeout(const Duration(seconds: 2));
      final response = await request.close().timeout(
        const Duration(seconds: 2),
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return const WorkspaceStatusState(
          label: 'Reachable',
          tone: WorkspaceStatusTone.success,
        );
      }

      return WorkspaceStatusState(
        label: 'HTTP ${response.statusCode}',
        tone: WorkspaceStatusTone.error,
      );
    } catch (_) {
      return const WorkspaceStatusState(
        label: 'Unavailable',
        tone: WorkspaceStatusTone.error,
      );
    } finally {
      client.close(force: true);
    }
  }
}
