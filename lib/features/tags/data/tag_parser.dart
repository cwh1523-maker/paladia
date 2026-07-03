class ParsedTag {
  const ParsedTag({required this.name, required this.normalizedName});

  final String name;
  final String normalizedName;

  @override
  String toString() => 'ParsedTag($name, $normalizedName)';
}

class TagParser {
  const TagParser._();

  static List<ParsedTag> parse(String content) {
    final tagsByNormalizedName = <String, ParsedTag>{};
    var searchStart = 0;

    while (searchStart < content.length) {
      final open = content.indexOf('[[', searchStart);
      if (open < 0) break;

      final close = content.indexOf(']]', open + 2);
      if (close < 0) break;

      final nestedOpen = content.indexOf('[[', open + 2);
      if (nestedOpen >= 0 && nestedOpen < close) {
        searchStart = close + 2;
        continue;
      }

      final candidate = content.substring(open + 2, close).trim();
      final normalizedName = normalize(candidate);
      if (normalizedName != null) {
        tagsByNormalizedName.putIfAbsent(
          normalizedName,
          () => ParsedTag(name: candidate, normalizedName: normalizedName),
        );
      }

      searchStart = close + 2;
    }

    return tagsByNormalizedName.values.toList(growable: false);
  }

  static String? normalize(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('/') || trimmed.contains('\\')) return null;
    if (trimmed.contains('\n') || trimmed.contains('\r')) return null;
    if (trimmed.contains('[') || trimmed.contains(']')) return null;
    return trimmed.toLowerCase();
  }
}
