import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/ai/data/ai_map_repository.dart';

void main() {
  group('AiMapRepository.buildGenerationFailureMessage', () {
    test('explains invalid session recovery for 401 responses', () {
      final message = AiMapRepository.buildGenerationFailureMessage(
        statusCode: 401,
        rawBody: '{"error":"invalid or expired access token"}',
      );

      expect(message, contains('Sign in again'));
      expect(message, contains('retry map generation'));
      expect(message, contains('invalid or expired access token'));
    });

    test('explains hosted backend warm-up for unavailable responses', () {
      final message = AiMapRepository.buildGenerationFailureMessage(
        statusCode: 503,
        rawBody: '',
      );

      expect(message, contains('hosted AI backend'));
      expect(message, contains('/health'));
      expect(message, contains('retry'));
    });

    test('keeps unknown status recovery actionable', () {
      final message = AiMapRepository.buildGenerationFailureMessage(
        statusCode: 418,
        rawBody: 'upstream returned unexpected response',
      );

      expect(message, contains('AI map generation failed (418)'));
      expect(message, contains('Check the backend status'));
      expect(message, contains('upstream returned unexpected response'));
    });
  });
}
