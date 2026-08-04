import 'package:flutter/material.dart';

class TagColorOption {
  const TagColorOption({
    required this.key,
    required this.label,
    required this.color,
  });

  final String key;
  final String label;
  final Color color;
}

class TagColors {
  const TagColors._();

  static const List<TagColorOption> options = [
    TagColorOption(key: 'sage', label: 'Sage', color: Color(0xFF7FAD91)),
    TagColorOption(key: 'clay', label: 'Clay', color: Color(0xFFD28A67)),
    TagColorOption(key: 'violet', label: 'Violet', color: Color(0xFFA792D3)),
    TagColorOption(
      key: 'blue_grey',
      label: 'Blue grey',
      color: Color(0xFF83A9C5),
    ),
    TagColorOption(key: 'sand', label: 'Sand', color: Color(0xFFD3B465)),
  ];

  static TagColorOption resolve({
    required String tagId,
    required String? colorKey,
  }) {
    return fromKey(colorKey) ?? automaticForTagId(tagId);
  }

  static TagColorOption? fromKey(String? colorKey) {
    if (colorKey == null) return null;
    for (final option in options) {
      if (option.key == colorKey) return option;
    }
    return null;
  }

  static TagColorOption automaticForTagId(String tagId) {
    var hash = 0;
    for (final codeUnit in tagId.codeUnits) {
      hash = ((hash * 31) + codeUnit) & 0x7fffffff;
    }
    return options[hash % options.length];
  }
}
