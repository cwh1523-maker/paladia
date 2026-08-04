import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/nexus_navigation.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/app/theme_controller.dart';
import 'package:nexus/features/auth/presentation/auth_gate.dart';
import 'package:nexus/features/generation/application/generation_job_controller.dart';
import 'package:nexus/features/generation/presentation/generation_status_overlay.dart';

class NexusApp extends StatelessWidget {
  const NexusApp({super.key, required this.themeController, this.home});

  final Widget? home;
  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return ThemeControllerScope(
      controller: themeController,
      child: AnimatedBuilder(
        animation: themeController,
        builder: (context, _) => MaterialApp(
          navigatorKey: nexusNavigatorKey,
          scaffoldMessengerKey: nexusScaffoldMessengerKey,
          title: 'Paladia',
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeController.themeMode,
          builder: (context, child) {
            final tokens = context.nexusTokens;
            final brightness = Theme.of(context).brightness;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: AppTheme.systemOverlayStyleFor(tokens, brightness),
              child: GenerationStatusOverlay(
                controller: GenerationJobController.instance,
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: home ?? const AuthGate(),
        ),
      ),
    );
  }
}
