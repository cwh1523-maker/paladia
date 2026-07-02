import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/speech_capture/data/speech_capture_service.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('SpeechCaptureState.copyWith clears error details together', () {
    const state = SpeechCaptureState(
      status: SpeechCaptureStatus.unavailable,
      transcript: 'short spoken note',
      errorMessage: 'Permission denied',
      isPermanentError: true,
    );

    final next = state.copyWith(
      status: SpeechCaptureStatus.idle,
      clearError: true,
    );

    expect(next.status, SpeechCaptureStatus.idle);
    expect(next.transcript, 'short spoken note');
    expect(next.errorMessage, isNull);
    expect(next.isPermanentError, isFalse);
  });

  test('speech capture platform support is Android and iOS only', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(isSpeechCaptureSupportedPlatform(), isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(isSpeechCaptureSupportedPlatform(), isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(isSpeechCaptureSupportedPlatform(), isFalse);
  });
}
