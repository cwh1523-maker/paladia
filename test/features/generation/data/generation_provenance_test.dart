import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/generation/data/generation_provenance.dart';

void main() {
  group('GenerationProvenance', () {
    test('parses provider response and persists the model', () {
      final provenance = GenerationProvenance.fromResponse({
        'mode': 'provider',
        'model': 'gemini-3.5-flash-lite',
        'fallback_reason': null,
      });

      expect(provenance.mode, GenerationMode.provider);
      expect(provenance.model, 'gemini-3.5-flash-lite');
      expect(provenance.fallbackReason, isNull);
      expect(provenance.toDatabaseColumns(), {
        'generation_mode': 'provider',
        'generation_model': 'gemini-3.5-flash-lite',
        'generation_fallback_reason': null,
      });
    });

    test('does not claim a provider model when fallback was used', () {
      final provenance = GenerationProvenance.fromResponse({
        'mode': 'deterministic_fallback',
        'model': 'attempted-model',
        'fallback_reason': 'provider_timeout',
      });

      expect(provenance.mode, GenerationMode.deterministicFallback);
      expect(provenance.model, isNull);
      expect(provenance.fallbackReason, 'provider_timeout');
    });

    test('older database rows remain readable as unknown provenance', () {
      final provenance = GenerationProvenance.fromDatabase(const {});

      expect(provenance.mode, GenerationMode.unknown);
      expect(provenance.isRecorded, isFalse);
    });
  });
}
