import 'package:flutter/foundation.dart';
import 'package:flutter_open_chinese_convert/flutter_open_chinese_convert.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

enum NoteTranslationLanguage {
  chineseSimplified,
  chineseTraditional,
  bahasaMalaysia,
  englishUs,
  englishUk,
  japanese,
  french,
}

class NoteTranslationOption {
  const NoteTranslationOption({
    required this.language,
    required this.label,
    required this.baseLanguage,
  });

  final NoteTranslationLanguage language;
  final String label;
  final TranslateLanguage baseLanguage;
}

class NoteLanguageDetection {
  const NoteLanguageDetection({
    required this.label,
    required this.baseLanguage,
    required this.isSupported,
  });

  final String label;
  final TranslateLanguage? baseLanguage;
  final bool isSupported;
}

class NoteTranslationResult {
  const NoteTranslationResult({
    required this.detectedLanguageLabel,
    required this.option,
    required this.translatedTitle,
    required this.translatedContent,
  });

  final String detectedLanguageLabel;
  final NoteTranslationOption option;
  final String translatedTitle;
  final String translatedContent;
}

class NoteTranslationService {
  NoteTranslationService()
    : _languageIdentifier = LanguageIdentifier(confidenceThreshold: 0.5);

  static const List<NoteTranslationOption> supportedTargets = [
    NoteTranslationOption(
      language: NoteTranslationLanguage.chineseSimplified,
      label: 'Chinese (Simplified)',
      baseLanguage: TranslateLanguage.chinese,
    ),
    NoteTranslationOption(
      language: NoteTranslationLanguage.chineseTraditional,
      label: 'Chinese (Traditional)',
      baseLanguage: TranslateLanguage.chinese,
    ),
    NoteTranslationOption(
      language: NoteTranslationLanguage.bahasaMalaysia,
      label: 'Bahasa Malaysia',
      baseLanguage: TranslateLanguage.malay,
    ),
    NoteTranslationOption(
      language: NoteTranslationLanguage.englishUs,
      label: 'English (US)',
      baseLanguage: TranslateLanguage.english,
    ),
    NoteTranslationOption(
      language: NoteTranslationLanguage.englishUk,
      label: 'English (UK)',
      baseLanguage: TranslateLanguage.english,
    ),
    NoteTranslationOption(
      language: NoteTranslationLanguage.japanese,
      label: 'Japanese',
      baseLanguage: TranslateLanguage.japanese,
    ),
    NoteTranslationOption(
      language: NoteTranslationLanguage.french,
      label: 'French',
      baseLanguage: TranslateLanguage.french,
    ),
  ];

  final LanguageIdentifier _languageIdentifier;
  final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();

  Future<NoteLanguageDetection> detectLanguage(String text) async {
    final sample = text.trim();
    if (sample.isEmpty) {
      return const NoteLanguageDetection(
        label: 'Unknown',
        baseLanguage: null,
        isSupported: false,
      );
    }

    final rawCode = await _languageIdentifier.identifyLanguage(sample);
    if (_looksChinese(sample)) {
      final label = await _detectChineseVariantLabel(sample);
      return NoteLanguageDetection(
        label: label,
        baseLanguage: TranslateLanguage.chinese,
        isSupported: true,
      );
    }

    if (rawCode == 'und') {
      if (_looksEnglish(sample)) {
        return NoteLanguageDetection(
          label: _detectEnglishVariantLabel(sample),
          baseLanguage: TranslateLanguage.english,
          isSupported: true,
        );
      }
      return const NoteLanguageDetection(
        label: 'Unknown',
        baseLanguage: null,
        isSupported: false,
      );
    }

    if (rawCode.startsWith('en')) {
      return NoteLanguageDetection(
        label: _detectEnglishVariantLabel(sample),
        baseLanguage: TranslateLanguage.english,
        isSupported: true,
      );
    }

    if (rawCode.startsWith('fr')) {
      return const NoteLanguageDetection(
        label: 'French',
        baseLanguage: TranslateLanguage.french,
        isSupported: true,
      );
    }

    if (rawCode.startsWith('ja')) {
      return const NoteLanguageDetection(
        label: 'Japanese',
        baseLanguage: TranslateLanguage.japanese,
        isSupported: true,
      );
    }

    if (rawCode.startsWith('ms')) {
      return const NoteLanguageDetection(
        label: 'Bahasa Malaysia',
        baseLanguage: TranslateLanguage.malay,
        isSupported: true,
      );
    }

    if (rawCode.startsWith('zh')) {
      final label = await _detectChineseVariantLabel(sample);
      return NoteLanguageDetection(
        label: label,
        baseLanguage: TranslateLanguage.chinese,
        isSupported: true,
      );
    }

    return NoteLanguageDetection(
      label: rawCode,
      baseLanguage: null,
      isSupported: false,
    );
  }

  Future<NoteTranslationResult> translateNote({
    required String title,
    required String content,
    required NoteTranslationOption target,
    void Function(String message)? onProgress,
  }) async {
    onProgress?.call('Checking the note language...');
    final combined = <String>[
      if (title.trim().isNotEmpty) title.trim(),
      if (content.trim().isNotEmpty) content.trim(),
    ].join('\n\n');

    final detection = await detectLanguage(combined);
    final sourceLanguage = detection.baseLanguage;
    if (!detection.isSupported || sourceLanguage == null) {
      throw const NoteTranslationException(
        'This note language is not supported yet. Use English, Chinese, Bahasa Malaysia, Japanese, or French.',
      );
    }

    final translatedTitle = await _translateSegment(
      title,
      sourceLanguage: sourceLanguage,
      target: target,
      onProgress: onProgress,
      progressLabel: 'Translating note title...',
    );
    final translatedContent = await _translateSegment(
      content,
      sourceLanguage: sourceLanguage,
      target: target,
      onProgress: onProgress,
      progressLabel: 'Translating note content...',
    );

    return NoteTranslationResult(
      detectedLanguageLabel: detection.label,
      option: target,
      translatedTitle: translatedTitle,
      translatedContent: translatedContent,
    );
  }

  Future<String> _translateSegment(
    String text, {
    required TranslateLanguage sourceLanguage,
    required NoteTranslationOption target,
    required String progressLabel,
    void Function(String message)? onProgress,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return text;
    }

    String output = text;
    if (sourceLanguage != target.baseLanguage) {
      output = await _runTranslator(
        text,
        sourceLanguage: sourceLanguage,
        targetLanguage: target.baseLanguage,
        onProgress: onProgress,
        progressLabel: progressLabel,
      );
    }

    output = await _postProcessTranslation(
      output,
      target: target,
      onProgress: onProgress,
    );
    return output;
  }

  Future<String> _runTranslator(
    String text, {
    required TranslateLanguage sourceLanguage,
    required TranslateLanguage targetLanguage,
    required String progressLabel,
    void Function(String message)? onProgress,
  }) async {
    final sourceCode = sourceLanguage.bcpCode;
    final targetCode = targetLanguage.bcpCode;

    final sourceReady = await _modelManager.isModelDownloaded(sourceCode);
    if (!sourceReady) {
      onProgress?.call('Preparing the source language model...');
      final downloaded = await _modelManager.downloadModel(sourceCode);
      if (!downloaded) {
        throw const NoteTranslationException(
          'The source language model could not be prepared on this device.',
        );
      }
    }

    final targetReady = await _modelManager.isModelDownloaded(targetCode);
    if (!targetReady) {
      onProgress?.call('Downloading the target language model...');
      final downloaded = await _modelManager.downloadModel(targetCode);
      if (!downloaded) {
        throw const NoteTranslationException(
          'The target language model could not be prepared on this device.',
        );
      }
    }

    final translator = OnDeviceTranslator(
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
    );

    try {
      onProgress?.call(progressLabel);
      return await translator.translateText(text);
    } finally {
      translator.close();
    }
  }

  Future<String> _postProcessTranslation(
    String text, {
    required NoteTranslationOption target,
    void Function(String message)? onProgress,
  }) async {
    switch (target.language) {
      case NoteTranslationLanguage.chineseSimplified:
        onProgress?.call('Applying Simplified Chinese cleanup...');
        return ChineseConverter.convert(text, T2S());
      case NoteTranslationLanguage.chineseTraditional:
        onProgress?.call('Applying Traditional Chinese cleanup...');
        return ChineseConverter.convert(text, S2TW());
      case NoteTranslationLanguage.englishUs:
        onProgress?.call('Adjusting the English variant...');
        return _applyEnglishVariant(text, toUk: false);
      case NoteTranslationLanguage.englishUk:
        onProgress?.call('Adjusting the English variant...');
        return _applyEnglishVariant(text, toUk: true);
      case NoteTranslationLanguage.bahasaMalaysia:
      case NoteTranslationLanguage.japanese:
      case NoteTranslationLanguage.french:
        return text;
    }
  }

  Future<String> _detectChineseVariantLabel(String text) async {
    final simplified = await ChineseConverter.convert(text, T2S());
    final traditional = await ChineseConverter.convert(text, S2TW());

    if (simplified != text && traditional == text) {
      return 'Chinese (Traditional)';
    }
    if (traditional != text && simplified == text) {
      return 'Chinese (Simplified)';
    }
    return 'Chinese';
  }

  String _detectEnglishVariantLabel(String text) {
    final normalized = text.toLowerCase();
    const ukMarkers = [
      'colour',
      'favourite',
      'organise',
      'centre',
      'analyse',
      'defence',
    ];
    const usMarkers = [
      'color',
      'favorite',
      'organize',
      'center',
      'analyze',
      'defense',
    ];

    for (final marker in ukMarkers) {
      if (normalized.contains(marker)) {
        return 'English (UK)';
      }
    }
    for (final marker in usMarkers) {
      if (normalized.contains(marker)) {
        return 'English (US)';
      }
    }
    return 'English';
  }

  bool _looksChinese(String text) {
    return RegExp(r'[\u3400-\u9FFF]').hasMatch(text);
  }

  bool _looksEnglish(String text) {
    final lettersOnly = text.replaceAll(RegExp(r'[^A-Za-z]'), '');
    return lettersOnly.isNotEmpty && lettersOnly.length >= text.length * 0.45;
  }

  String _applyEnglishVariant(String text, {required bool toUk}) {
    final replacements = toUk ? _englishUsToUk : _englishUkToUs;
    var output = text;
    for (final entry in replacements.entries) {
      output = output.replaceAllMapped(
        RegExp('\\b${entry.key}\\b', caseSensitive: false),
        (match) => _matchWordCase(match.group(0)!, entry.value),
      );
    }
    return output;
  }

  String _matchWordCase(String source, String replacement) {
    if (source.toUpperCase() == source) {
      return replacement.toUpperCase();
    }
    if (source[0].toUpperCase() == source[0] &&
        source.substring(1).toLowerCase() == source.substring(1)) {
      return '${replacement[0].toUpperCase()}${replacement.substring(1)}';
    }
    return replacement;
  }

  void dispose() {
    _languageIdentifier.close();
  }

  static const Map<String, String> _englishUsToUk = {
    'analyze': 'analyse',
    'behavior': 'behaviour',
    'center': 'centre',
    'color': 'colour',
    'defense': 'defence',
    'favorite': 'favourite',
    'organize': 'organise',
    'summarize': 'summarise',
  };

  static const Map<String, String> _englishUkToUs = {
    'analyse': 'analyze',
    'behaviour': 'behavior',
    'centre': 'center',
    'colour': 'color',
    'defence': 'defense',
    'favourite': 'favorite',
    'organise': 'organize',
    'summarise': 'summarize',
  };
}

class NoteTranslationException implements Exception {
  const NoteTranslationException(this.message);

  final String message;

  @override
  String toString() => message;
}

bool isNoteTranslationSupportedPlatform() {
  if (kIsWeb) {
    return false;
  }

  final platform = defaultTargetPlatform;
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}
