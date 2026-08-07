import 'dart:async';

import 'package:flutter/material.dart';

const _archiveUndoDuration = Duration(seconds: 4);

void showArchiveUndoNotice(
  BuildContext context, {
  required String message,
  required Future<void> Function() onUndo,
}) {
  final messenger = ScaffoldMessenger.of(context);
  // Archive feedback is intentionally one-at-a-time: a newer archive replaces
  // the previous notice instead of creating a stale undo queue.
  messenger.removeCurrentSnackBar();

  late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
  controller;
  controller = messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: _archiveUndoDuration,
      behavior: SnackBarBehavior.fixed,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () {
          controller.close();
          unawaited(onUndo());
        },
      ),
    ),
  );

  // SnackBar actions can remain on-screen indefinitely when Android's
  // accessibility navigation mode is active. Archive feedback is transient,
  // so close this specific notice deterministically.
  unawaited(
    Future<void>.delayed(_archiveUndoDuration).then((_) => controller.close()),
  );
}
