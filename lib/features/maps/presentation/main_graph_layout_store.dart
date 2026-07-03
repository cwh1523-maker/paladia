import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

class MainGraphLayoutStore {
  const MainGraphLayoutStore();

  static const _fileName = 'main_graph_layout.json';

  Future<MainGraphLayoutSnapshot?> load() async {
    try {
      final file = await _layoutFile();
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return MainGraphLayoutSnapshot.fromMap(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(MainGraphLayoutSnapshot snapshot) async {
    try {
      final file = await _layoutFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(snapshot.toMap()));
    } catch (_) {
      // Layout persistence is local convenience state; graph rendering should
      // never fail because the device cannot write this file.
    }
  }

  Future<File> _layoutFile() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/$_fileName');
  }
}

class MainGraphLayoutSnapshot {
  const MainGraphLayoutSnapshot({
    required this.positions,
    required this.transform,
  });

  final Map<String, Offset> positions;
  final List<double>? transform;

  factory MainGraphLayoutSnapshot.fromMap(Map<String, dynamic> map) {
    final rawPositions = map['positions'];
    final positions = <String, Offset>{};
    if (rawPositions is Map<String, dynamic>) {
      for (final entry in rawPositions.entries) {
        final value = entry.value;
        if (value is! Map<String, dynamic>) continue;
        final x = value['x'];
        final y = value['y'];
        if (x is num && y is num) {
          positions[entry.key] = Offset(x.toDouble(), y.toDouble());
        }
      }
    }

    final rawTransform = map['transform'];
    final transform =
        rawTransform is List<dynamic> &&
            rawTransform.length == 16 &&
            rawTransform.every((value) => value is num)
        ? rawTransform.map((value) => (value as num).toDouble()).toList()
        : null;

    return MainGraphLayoutSnapshot(positions: positions, transform: transform);
  }

  Map<String, dynamic> toMap() {
    return {
      'positions': positions.map(
        (key, value) => MapEntry(key, {'x': value.dx, 'y': value.dy}),
      ),
      if (transform != null) 'transform': transform,
    };
  }
}
