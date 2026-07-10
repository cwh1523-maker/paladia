import 'package:flutter/material.dart';

final GlobalKey<NavigatorState> nexusNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> nexusScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void showNexusSnackBar(String message) {
  final messenger = nexusScaffoldMessengerKey.currentState;
  if (messenger == null) {
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Route<T> buildNexusWorkspaceRoute<T>(Widget child) {
  return PageRouteBuilder<T>(
    pageBuilder: (context, animation, secondaryAnimation) => child,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}
