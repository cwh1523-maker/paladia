import 'package:flutter/material.dart';
import 'package:nexus/app/nexus_navigation.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/features/auth/presentation/auth_gate.dart';
import 'package:nexus/features/generation/application/generation_job_controller.dart';
import 'package:nexus/features/generation/presentation/generation_status_overlay.dart';

class NexusApp extends StatelessWidget {
  const NexusApp({super.key, this.home});

  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: nexusNavigatorKey,
      scaffoldMessengerKey: nexusScaffoldMessengerKey,
      title: 'Paladia',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        return GenerationStatusOverlay(
          controller: GenerationJobController.instance,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: home ?? const AuthGate(),
    );
  }
}
