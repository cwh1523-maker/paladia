class SourceTextDraftMerge {
  const SourceTextDraftMerge._();

  static String compose({
    required String currentContent,
    required String sourceText,
    required bool replace,
  }) {
    final normalizedSource = sourceText.trim();
    if (normalizedSource.isEmpty) {
      return currentContent.trim();
    }

    if (replace) {
      return normalizedSource;
    }

    return [
      currentContent.trim(),
      normalizedSource,
    ].where((segment) => segment.isNotEmpty).join('\n\n');
  }
}
