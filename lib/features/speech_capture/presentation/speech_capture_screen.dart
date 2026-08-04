import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/speech_capture/data/speech_capture_service.dart';
import 'package:nexus/features/speech_capture/data/speech_transcript_formatter.dart';

class SpeechCaptureScreenResult {
  const SpeechCaptureScreenResult({
    required this.transcript,
    required this.elapsed,
  });

  final String transcript;
  final Duration elapsed;
}

class SpeechCaptureScreen extends StatefulWidget {
  const SpeechCaptureScreen({super.key, this.initialTranscript = ''});

  final String initialTranscript;

  @override
  State<SpeechCaptureScreen> createState() => _SpeechCaptureScreenState();
}

class _SpeechCaptureScreenState extends State<SpeechCaptureScreen> {
  final _speechCaptureService = SpeechCaptureService();
  final _scrollController = ScrollController();

  SpeechCaptureState _state = const SpeechCaptureState.idle();
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  String get _transcript => SpeechTranscriptFormatter.format(_state.transcript);

  @override
  void initState() {
    super.initState();
    final initialTranscript = widget.initialTranscript.trim();
    if (initialTranscript.isNotEmpty) {
      _state = SpeechCaptureState(
        status: SpeechCaptureStatus.idle,
        transcript: initialTranscript,
        isFinal: true,
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_speechCaptureService.cancelListening());
    _scrollController.dispose();
    super.dispose();
  }

  void _handleStateChanged(SpeechCaptureState state) {
    if (!mounted) return;
    setState(() {
      _state = state;
    });

    if (state.isListening) {
      _startTimer();
    } else {
      _stopTimer(reset: false);
    }

    if (state.hasTranscript) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  void _startTimer() {
    if (_timer?.isActive == true) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_state.isListening) {
        _stopTimer(reset: false);
        return;
      }
      setState(() {
        _elapsed += const Duration(seconds: 1);
      });
    });
  }

  void _stopTimer({required bool reset}) {
    _timer?.cancel();
    _timer = null;
    if (reset && mounted) {
      setState(() {
        _elapsed = Duration.zero;
      });
    }
  }

  Future<void> _startCapture() async {
    _stopTimer(reset: true);
    final started = await _speechCaptureService.startListening(
      onStateChanged: _handleStateChanged,
    );
    if (!mounted || started) return;
    final message = _state.errorMessage;
    if (message != null && message.trim().isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _stopCapture() async {
    await _speechCaptureService.stopListening();
    if (!mounted) return;
    _stopTimer(reset: false);
  }

  Future<void> _cancelCapture() async {
    await _speechCaptureService.cancelListening();
    if (!mounted) return;
    _stopTimer(reset: true);
  }

  void _clearDraft() {
    _speechCaptureService.clearDraft();
    _stopTimer(reset: true);
  }

  Future<void> _close() async {
    if (_state.isListening) {
      await _stopCapture();
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _keepDraft() async {
    if (_state.isListening) {
      await _stopCapture();
    }
    if (!mounted) return;
    final transcript = _transcript;
    if (transcript.isEmpty) {
      Navigator.pop(context);
      return;
    }
    Navigator.pop(
      context,
      SpeechCaptureScreenResult(transcript: transcript, elapsed: _elapsed),
    );
  }

  String _formatElapsed(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final isListening = _state.status == SpeechCaptureStatus.listening;
    final isPreparing = _state.status == SpeechCaptureStatus.initializing;
    final isStopping = _state.status == SpeechCaptureStatus.stopping;
    final hasDraft = _state.hasTranscript;
    final hasError =
        _state.status == SpeechCaptureStatus.error ||
        _state.status == SpeechCaptureStatus.unavailable;
    final accent = hasError ? tokens.danger : tokens.source;
    final statusLabel = isListening
        ? 'Listening'
        : isPreparing
        ? 'Preparing'
        : isStopping
        ? 'Stopping'
        : hasDraft
        ? 'Draft ready'
        : hasError
        ? 'Unavailable'
        : 'Ready';
    final helperText = hasError
        ? _state.errorMessage ?? 'Speech recognition could not start.'
        : isListening
        ? 'Speak naturally. Short spoken study notes work best.'
        : hasDraft
        ? 'Review the draft, then keep it for note actions.'
        : 'Capture a short spoken note with device speech recognition.';

    final systemUiOverlayStyle = AppTheme.systemOverlayStyleFor(
      tokens,
      Theme.of(context).brightness,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemUiOverlayStyle,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          unawaited(_close());
        },
        child: Scaffold(
        backgroundColor: tokens.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    _RecorderIconButton(
                      icon: Icons.arrow_back_rounded,
                      label: 'Close recorder',
                      onPressed: () => unawaited(_close()),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Live speech capture',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              color: accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _RecorderStatusPill(
                      label: _formatElapsed(_elapsed),
                      accent: accent,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                  child: Column(
                    children: [
                      Expanded(
                        child: _TranscriptStage(
                          transcript: _transcript,
                          helperText: helperText,
                          hasError: hasError,
                          accent: accent,
                          scrollController: _scrollController,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _RecorderDock(
                        state: _state,
                        elapsedLabel: _formatElapsed(_elapsed),
                        accent: accent,
                        onStart: _startCapture,
                        onStop: _stopCapture,
                        onCancel: _cancelCapture,
                        onClearDraft: _clearDraft,
                        onKeepDraft: _keepDraft,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _TranscriptStage extends StatelessWidget {
  const _TranscriptStage({
    required this.transcript,
    required this.helperText,
    required this.hasError,
    required this.accent,
    required this.scrollController,
  });

  final String transcript;
  final String helperText;
  final bool hasError;
  final Color accent;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final hasTranscript = transcript.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.surfaceRaised,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: accent.withValues(alpha: 0.12)),
      ),
      child: hasTranscript
          ? Scrollbar(
              controller: scrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                child: SelectableText(
                  transcript,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 18,
                    height: 1.58,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            )
          : Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: accent.withValues(alpha: 0.18)),
                    ),
                    child: Icon(
                      hasError ? Icons.mic_off_rounded : Icons.mic_rounded,
                      color: accent,
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    hasError ? 'Capture unavailable' : 'Ready when you are',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Text(
                      helperText,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: tokens.textSecondary.withValues(
                          alpha: 0.86,
                        ),
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _RecorderDock extends StatelessWidget {
  const _RecorderDock({
    required this.state,
    required this.elapsedLabel,
    required this.accent,
    required this.onStart,
    required this.onStop,
    required this.onCancel,
    required this.onClearDraft,
    required this.onKeepDraft,
  });

  final SpeechCaptureState state;
  final String elapsedLabel;
  final Color accent;
  final Future<void> Function() onStart;
  final Future<void> Function() onStop;
  final Future<void> Function() onCancel;
  final VoidCallback onClearDraft;
  final Future<void> Function() onKeepDraft;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final isListening = state.status == SpeechCaptureStatus.listening;
    final isPreparing = state.status == SpeechCaptureStatus.initializing;
    final isStopping = state.status == SpeechCaptureStatus.stopping;
    final hasDraft = state.hasTranscript;
    final isBusy = isPreparing || isStopping;

    return Semantics(
      container: true,
      liveRegion: true,
      label: isListening
          ? 'Recording speech. Waveform is reacting to microphone input.'
          : 'Speech recorder controls.',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(
          color: tokens.surfaceStrong,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: tokens.border.withValues(alpha: 0.72)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.24),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
            if (isListening)
              BoxShadow(
                color: accent.withValues(alpha: 0.14),
                blurRadius: 24,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 54,
              child: Row(
                children: [
                  _RecorderIconButton(
                    icon: isListening
                        ? Icons.close_rounded
                        : Icons.delete_outline_rounded,
                    label: isListening ? 'Cancel capture' : 'Clear draft',
                    onPressed: isListening
                        ? () => unawaited(onCancel())
                        : hasDraft
                        ? onClearDraft
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SpeechWaveform(
                      soundLevel: state.soundLevel,
                      isListening: isListening,
                      hasTranscript: hasDraft,
                      accent: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  _RecorderIconButton(
                    icon: isListening
                        ? Icons.stop_rounded
                        : hasDraft
                        ? Icons.check_rounded
                        : Icons.mic_rounded,
                    label: isListening
                        ? 'Stop capture'
                        : hasDraft
                        ? 'Keep draft'
                        : 'Start capture',
                    accent: isListening
                        ? tokens.danger
                        : accent,
                    onPressed: isBusy
                        ? null
                        : isListening
                        ? () => unawaited(onStop())
                        : hasDraft
                        ? () => unawaited(onKeepDraft())
                        : () => unawaited(onStart()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _RecorderStatusPill(label: elapsedLabel, accent: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isListening
                        ? 'Listening...'
                        : hasDraft
                        ? 'Draft ready'
                        : isPreparing
                        ? 'Preparing microphone...'
                        : 'Tap mic to start',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textSecondary.withValues(
                        alpha: 0.9,
                      ),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeechWaveform extends StatefulWidget {
  const _SpeechWaveform({
    required this.soundLevel,
    required this.isListening,
    required this.hasTranscript,
    required this.accent,
  });

  final double soundLevel;
  final bool isListening;
  final bool hasTranscript;
  final Color accent;

  @override
  State<_SpeechWaveform> createState() => _SpeechWaveformState();
}

class _SpeechWaveformState extends State<_SpeechWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _SpeechWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _syncAnimation() {
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.isListening && !disableAnimations) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.isListening
          ? 'Voice waveform reacting to microphone input.'
          : 'Voice waveform idle.',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _SpeechWaveformPainter(
              soundLevel: widget.soundLevel,
              isListening: widget.isListening,
              hasTranscript: widget.hasTranscript,
              accent: widget.accent,
              isLight: Theme.of(context).brightness == Brightness.light,
              phase: _controller.value,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _SpeechWaveformPainter extends CustomPainter {
  const _SpeechWaveformPainter({
    required this.soundLevel,
    required this.isListening,
    required this.hasTranscript,
    required this.accent,
    required this.isLight,
    required this.phase,
  });

  final double soundLevel;
  final bool isListening;
  final bool hasTranscript;
  final Color accent;
  final bool isLight;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 42;
    final centerY = size.height / 2;
    final widthStep = size.width / barCount;
    final normalizedLevel = ((soundLevel + 2) / 12).clamp(0.0, 1.0).toDouble();
    final intensity = isListening
        ? math.max(0.18, normalizedLevel)
        : hasTranscript
        ? 0.3
        : 0.08;
    final paint = Paint()
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    final baselinePaint = Paint()
      ..color = (isLight ? const Color(0xFF9FAFBE) : Colors.white).withValues(
        alpha: isLight ? 0.34 : 0.08,
      )
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;

    for (var index = 0; index < barCount; index++) {
      final x = widthStep * index + widthStep / 2;
      if (index.isEven) {
        canvas.drawLine(
          Offset(x, centerY),
          Offset(x + widthStep * 0.18, centerY),
          baselinePaint,
        );
      }

      final distanceFromCenter =
          (index - (barCount - 1) / 2).abs() / ((barCount - 1) / 2);
      final envelope = 1 - distanceFromCenter * 0.55;
      final pulse = math.sin(index * 0.72 + phase * math.pi * 2);
      final secondaryPulse = math.cos(index * 0.37 + phase * math.pi * 3);
      final motion = isListening
          ? 0.62 + pulse.abs() * 0.28 + secondaryPulse.abs() * 0.1
          : 0.72;
      final height = 6 + (size.height - 12) * envelope * intensity * motion;
      final opacity = isListening
          ? 0.48 + envelope * 0.42
          : hasTranscript
          ? 0.34 + envelope * 0.28
          : 0.22;

      paint.color = Color.lerp(
        isLight ? const Color(0xFF425466) : Colors.white,
        accent,
        isListening ? 0.36 + envelope * 0.38 : 0.16,
      )!.withValues(alpha: opacity);
      canvas.drawLine(
        Offset(x, centerY - height / 2),
        Offset(x, centerY + height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpeechWaveformPainter oldDelegate) {
    return soundLevel != oldDelegate.soundLevel ||
        isListening != oldDelegate.isListening ||
        hasTranscript != oldDelegate.hasTranscript ||
        accent != oldDelegate.accent ||
        isLight != oldDelegate.isLight ||
        phase != oldDelegate.phase;
  }
}

class _RecorderIconButton extends StatelessWidget {
  const _RecorderIconButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.accent,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final tint = accent ?? tokens.textPrimary;
    return Semantics(
      button: true,
      label: label,
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: onPressed == null
              ? tokens.surface.withValues(alpha: 0.68)
              : tint.withValues(alpha: 0.12),
          foregroundColor: onPressed == null
              ? tokens.textMuted.withValues(alpha: 0.58)
              : tint,
          minimumSize: const Size(46, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: onPressed == null
                  ? tokens.border.withValues(alpha: 0.5)
                  : tint.withValues(alpha: 0.18),
            ),
          ),
        ),
        icon: Icon(icon, size: 22),
      ),
    );
  }
}

class _RecorderStatusPill extends StatelessWidget {
  const _RecorderStatusPill({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.18)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
