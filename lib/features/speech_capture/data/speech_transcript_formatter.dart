class SpeechTranscriptFormatter {
  const SpeechTranscriptFormatter._();

  static String format(String input) {
    var text = input.trim();
    if (text.isEmpty) {
      return '';
    }

    text = text
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\bnew paragraph\b', caseSensitive: false), '.\n\n')
        .replaceAll(RegExp(r'\bnew line\b', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'\bcomma\b', caseSensitive: false), ',')
        .replaceAll(RegExp(r'\bfull stop\b', caseSensitive: false), '.')
        .replaceAll(RegExp(r'\bperiod\b', caseSensitive: false), '.')
        .replaceAll(RegExp(r'\bquestion mark\b', caseSensitive: false), '?')
        .replaceAll(RegExp(r'\bexclamation mark\b', caseSensitive: false), '!');

    text = _normalizePunctuationSpacing(text);
    text = _capitalizeSentences(text);

    if (text.isNotEmpty && !RegExp(r'[.!?]$').hasMatch(text)) {
      text = '$text.';
    }

    return text;
  }

  static String _normalizePunctuationSpacing(String input) {
    var text = input;
    text = text.replaceAllMapped(
      RegExp(r'\s+([,.!?])'),
      (match) => match.group(1)!,
    );
    text = text.replaceAllMapped(
      RegExp(r'([.!?])\s+\.'),
      (match) => match.group(1)!,
    );
    text = text.replaceAllMapped(
      RegExp(r'([,.!?])(?=\S)'),
      (match) => '${match.group(1)!} ',
    );
    return text
        .replaceAll(RegExp(r' {2,}'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static String _capitalizeSentences(String input) {
    final buffer = StringBuffer();
    var capitalizeNext = true;

    for (var index = 0; index < input.length; index++) {
      final character = input[index];
      if (capitalizeNext && RegExp(r'[A-Za-z]').hasMatch(character)) {
        buffer.write(character.toUpperCase());
        capitalizeNext = false;
        continue;
      }

      buffer.write(character);

      if (RegExp(r'[.!?]').hasMatch(character) || character == '\n') {
        capitalizeNext = true;
      } else if (character.trim().isNotEmpty) {
        capitalizeNext = false;
      }
    }

    return buffer.toString();
  }
}
