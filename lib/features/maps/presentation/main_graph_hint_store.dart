import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class MainGraphHintStore {
  const MainGraphHintStore();

  static const _fileName = 'main_graph_hints.json';
  static const _oneNoteHintDismissedKey = 'oneNoteHintDismissed';

  Future<bool> isOneNoteHintDismissed() async {
    try {
      final file = await _hintFile();
      if (!await file.exists()) return false;
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return false;
      return decoded[_oneNoteHintDismissedKey] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setOneNoteHintDismissed(bool value) async {
    try {
      final file = await _hintFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({_oneNoteHintDismissedKey: value}));
    } catch (_) {
      // Hint persistence is local convenience state; graph rendering should
      // never fail because the device cannot write this file.
    }
  }

  Future<File> _hintFile() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/$_fileName');
  }
}
