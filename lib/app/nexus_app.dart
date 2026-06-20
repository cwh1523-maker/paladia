import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/features/auth/presentation/auth_gate.dart';

class NexusApp extends StatelessWidget {
  const NexusApp({super.key, this.home});

  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nexus',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.light,
      home: home ?? const AuthGate(),
    );
  }
}
