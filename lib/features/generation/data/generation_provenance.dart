enum GenerationMode { provider, deterministicFallback, unknown }

class GenerationProvenance {
  const GenerationProvenance({
    required this.mode,
    this.model,
    this.fallbackReason,
  });

  static const unknown = GenerationProvenance(mode: GenerationMode.unknown);

  final GenerationMode mode;
  final String? model;
  final String? fallbackReason;

  bool get isRecorded => mode != GenerationMode.unknown;

  factory GenerationProvenance.fromResponse(Object? value) {
    if (value is! Map) return unknown;
    return GenerationProvenance._fromValues(
      mode: value['mode'],
      model: value['model'],
      fallbackReason: value['fallback_reason'],
    );
  }

  factory GenerationProvenance.fromDatabase(Map<String, dynamic> row) {
    return GenerationProvenance._fromValues(
      mode: row['generation_mode'],
      model: row['generation_model'],
      fallbackReason: row['generation_fallback_reason'],
    );
  }

  factory GenerationProvenance._fromValues({
    required Object? mode,
    required Object? model,
    required Object? fallbackReason,
  }) {
    final normalizedMode = _trimmed(mode);
    final parsedMode = switch (normalizedMode) {
      'provider' => GenerationMode.provider,
      'deterministic_fallback' => GenerationMode.deterministicFallback,
      _ => GenerationMode.unknown,
    };
    return GenerationProvenance(
      mode: parsedMode,
      model: parsedMode == GenerationMode.provider ? _trimmed(model) : null,
      fallbackReason: parsedMode == GenerationMode.deterministicFallback
          ? _trimmed(fallbackReason)
          : null,
    );
  }

  Map<String, dynamic> toDatabaseColumns() {
    return {
      'generation_mode': switch (mode) {
        GenerationMode.provider => 'provider',
        GenerationMode.deterministicFallback => 'deterministic_fallback',
        GenerationMode.unknown => null,
      },
      'generation_model': mode == GenerationMode.provider ? model : null,
      'generation_fallback_reason': mode == GenerationMode.deterministicFallback
          ? fallbackReason
          : null,
    };
  }

  static String? _trimmed(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
