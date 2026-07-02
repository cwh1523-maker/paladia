import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

enum SpeechCaptureStatus {
  idle,
  initializing,
  listening,
  stopping,
  unavailable,
  error,
}

class SpeechCaptureState {
  const SpeechCaptureState({
    required this.status,
    this.transcript = '',
    this.isFinal = false,
    this.soundLevel = 0,
    this.errorMessage,
    this.isPermanentError = false,
  });

  const SpeechCaptureState.idle() : this(status: SpeechCaptureStatus.idle);

  final SpeechCaptureStatus status;
  final String transcript;
  final bool isFinal;
  final double soundLevel;
  final String? errorMessage;
  final bool isPermanentError;

  bool get isListening => status == SpeechCaptureStatus.listening;
  bool get hasTranscript => transcript.trim().isNotEmpty;
  bool get canStart {
    return status == SpeechCaptureStatus.idle ||
        status == SpeechCaptureStatus.error ||
        status == SpeechCaptureStatus.unavailable;
  }

  SpeechCaptureState copyWith({
    SpeechCaptureStatus? status,
    String? transcript,
    bool? isFinal,
    double? soundLevel,
    String? errorMessage,
    bool? isPermanentError,
    bool clearError = false,
  }) {
    return SpeechCaptureState(
      status: status ?? this.status,
      transcript: transcript ?? this.transcript,
      isFinal: isFinal ?? this.isFinal,
      soundLevel: soundLevel ?? this.soundLevel,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      isPermanentError: clearError
          ? false
          : isPermanentError ?? this.isPermanentError,
    );
  }
}

typedef SpeechCaptureStateChanged = void Function(SpeechCaptureState state);

class SpeechCaptureService {
  SpeechCaptureService({stt.SpeechToText? speech})
    : _speech = speech ?? stt.SpeechToText();

  static const String englishLocaleId = 'en_US';
  static const Duration defaultListenFor = Duration(seconds: 45);
  static const Duration defaultPauseFor = Duration(seconds: 4);

  final stt.SpeechToText _speech;

  SpeechCaptureState _state = const SpeechCaptureState.idle();
  SpeechCaptureStateChanged? _onStateChanged;
  bool _initialized = false;
  bool _available = false;

  SpeechCaptureState get state => _state;
  bool get isListening => _speech.isListening;
  bool get isAvailable => _available && _speech.isAvailable;

  Future<bool> initialize({SpeechCaptureStateChanged? onStateChanged}) async {
    _onStateChanged = onStateChanged ?? _onStateChanged;

    if (!isSpeechCaptureSupportedPlatform()) {
      _emit(
        const SpeechCaptureState(
          status: SpeechCaptureStatus.unavailable,
          errorMessage:
              'Live speech capture is currently available on Android and iOS.',
          isPermanentError: true,
        ),
      );
      return false;
    }

    if (_initialized) {
      return _available;
    }

    _emit(_state.copyWith(status: SpeechCaptureStatus.initializing));
    try {
      _available = await _speech.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
        options: [stt.SpeechToText.androidNoBluetooth],
      );
      _initialized = true;
    } catch (_) {
      _available = false;
      _initialized = false;
      _emit(
        _state.copyWith(
          status: SpeechCaptureStatus.error,
          errorMessage: 'Speech recognition could not be prepared.',
          isPermanentError: true,
        ),
      );
      return false;
    }

    if (!_available) {
      _emit(
        _state.copyWith(
          status: SpeechCaptureStatus.unavailable,
          errorMessage:
              'Speech recognition is unavailable or microphone permission was denied.',
          isPermanentError: true,
        ),
      );
      return false;
    }

    _emit(_state.copyWith(status: SpeechCaptureStatus.idle, clearError: true));
    return true;
  }

  Future<bool> startListening({
    required SpeechCaptureStateChanged onStateChanged,
    String localeId = englishLocaleId,
    Duration listenFor = defaultListenFor,
    Duration pauseFor = defaultPauseFor,
  }) async {
    _onStateChanged = onStateChanged;

    if (_speech.isListening) {
      return true;
    }

    final ready = await initialize(onStateChanged: onStateChanged);
    if (!ready) {
      return false;
    }

    _emit(
      _state.copyWith(
        status: SpeechCaptureStatus.listening,
        transcript: '',
        isFinal: false,
        soundLevel: 0,
        clearError: true,
      ),
    );

    try {
      await _speech.listen(
        onResult: _handleResult,
        onSoundLevelChange: _handleSoundLevel,
        listenOptions: stt.SpeechListenOptions(
          localeId: localeId,
          listenFor: listenFor,
          pauseFor: pauseFor,
          partialResults: true,
          cancelOnError: false,
          listenMode: stt.ListenMode.dictation,
        ),
      );
      return true;
    } catch (_) {
      _emit(
        _state.copyWith(
          status: SpeechCaptureStatus.error,
          errorMessage: 'Speech capture could not start on this device.',
        ),
      );
      return false;
    }
  }

  Future<void> stopListening() async {
    if (!_speech.isListening) {
      _emit(_state.copyWith(status: SpeechCaptureStatus.idle));
      return;
    }

    _emit(_state.copyWith(status: SpeechCaptureStatus.stopping));
    await _speech.stop();
    _emit(_state.copyWith(status: SpeechCaptureStatus.idle));
  }

  Future<void> cancelListening() async {
    if (_speech.isListening) {
      _emit(_state.copyWith(status: SpeechCaptureStatus.stopping));
      await _speech.cancel();
    }
    _emit(const SpeechCaptureState.idle());
  }

  void clearDraft() {
    _emit(const SpeechCaptureState.idle());
  }

  void _handleResult(SpeechRecognitionResult result) {
    _emit(
      _state.copyWith(
        status: _speech.isListening
            ? SpeechCaptureStatus.listening
            : SpeechCaptureStatus.idle,
        transcript: result.recognizedWords.trim(),
        isFinal: result.finalResult,
      ),
    );
  }

  void _handleSoundLevel(double level) {
    _emit(_state.copyWith(soundLevel: level));
  }

  void _handleStatus(String status) {
    if (status == stt.SpeechToText.listeningStatus) {
      _emit(_state.copyWith(status: SpeechCaptureStatus.listening));
      return;
    }

    if (status == stt.SpeechToText.doneStatus ||
        status == stt.SpeechToText.notListeningStatus) {
      _emit(_state.copyWith(status: SpeechCaptureStatus.idle));
    }
  }

  void _handleError(SpeechRecognitionError error) {
    _emit(
      _state.copyWith(
        status: error.permanent
            ? SpeechCaptureStatus.unavailable
            : SpeechCaptureStatus.error,
        errorMessage: _messageForError(error),
        isPermanentError: error.permanent,
      ),
    );
  }

  String _messageForError(SpeechRecognitionError error) {
    final raw = error.errorMsg.trim();
    if (raw.isEmpty) {
      return error.permanent
          ? 'Speech recognition is unavailable on this device.'
          : 'Speech capture stopped before a transcript was ready.';
    }
    return raw;
  }

  void _emit(SpeechCaptureState nextState) {
    _state = nextState;
    _onStateChanged?.call(nextState);
  }
}

bool isSpeechCaptureSupportedPlatform() {
  if (kIsWeb) {
    return false;
  }

  final platform = defaultTargetPlatform;
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}
