import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/app/nexus_navigation.dart';
import 'package:nexus/features/generation/application/generation_job_controller.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';

class GenerationStatusOverlay extends StatelessWidget {
  const GenerationStatusOverlay({
    super.key,
    required this.controller,
    required this.child,
  });

  final GenerationJobController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (controller.hasVisibleJob)
              _FloatingGenerationStatus(controller: controller),
          ],
        );
      },
    );
  }
}

class _FloatingGenerationStatus extends StatefulWidget {
  const _FloatingGenerationStatus({required this.controller});

  final GenerationJobController controller;

  @override
  State<_FloatingGenerationStatus> createState() =>
      _FloatingGenerationStatusState();
}

class _FloatingGenerationStatusState extends State<_FloatingGenerationStatus> {
  static const double _touchSize = 64;
  static const double _edgeMargin = 18;

  Offset? _position;
  bool _isStatusSheetOpen = false;

  @override
  Widget build(BuildContext context) {
    if (_isStatusSheetOpen) {
      return const SizedBox.shrink();
    }

    final tokens = context.nexusTokens;
    final snapshot = widget.controller.current;
    final statusColor = _statusColor(tokens, snapshot);

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final position = _resolvePosition(context, constraints.biggest);
          return Stack(
            children: [
              Positioned(
                left: position.dx,
                top: position.dy,
                child: Semantics(
                  container: true,
                  button: true,
                  label: _statusSemanticsLabel(snapshot),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openStatusSheet(context),
                    onPanUpdate: (details) {
                      setState(() {
                        _position = _clampPosition(
                          (_position ?? position) + details.delta,
                          context,
                          constraints.biggest,
                        );
                      });
                    },
                    child: SizedBox(
                      width: _touchSize,
                      height: _touchSize,
                      child: Center(
                        child: AnimatedContainer(
                          key: const ValueKey('generation-status-button'),
                          duration: NexusMotion.quick,
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: tokens.surfaceStrong,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.74),
                              width: 1.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.34),
                                blurRadius: 18,
                                offset: const Offset(0, 10),
                              ),
                              BoxShadow(
                                color: statusColor.withValues(alpha: 0.12),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: Center(
                            child: _StatusGlyph(snapshot: snapshot),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Offset _resolvePosition(BuildContext context, Size size) {
    return _clampPosition(
      _position ?? _defaultPosition(context, size),
      context,
      size,
    );
  }

  Offset _defaultPosition(BuildContext context, Size size) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottom = math.max(20.0, bottomInset + 88);
    return Offset(
      size.width - _touchSize - _edgeMargin,
      size.height - _touchSize - bottom,
    );
  }

  Offset _clampPosition(Offset position, BuildContext context, Size size) {
    final padding = MediaQuery.paddingOf(context);
    final minX = math.max(_edgeMargin, padding.left + 8);
    final maxX = math.max(minX, size.width - _touchSize - _edgeMargin);
    final minY = math.max(_edgeMargin, padding.top + 8);
    final maxY = math.max(minY, size.height - _touchSize - padding.bottom - 8);
    return Offset(
      position.dx.clamp(minX, maxX).toDouble(),
      position.dy.clamp(minY, maxY).toDouble(),
    );
  }

  Future<void> _openStatusSheet(BuildContext context) async {
    if (_isStatusSheetOpen) {
      return;
    }

    setState(() {
      _isStatusSheetOpen = true;
    });
    try {
      await _showGenerationStatusSheet(context, widget.controller);
    } finally {
      if (mounted) {
        setState(() {
          _isStatusSheetOpen = false;
        });
      }
    }
  }
}

String _statusSemanticsLabel(GenerationJobSnapshot? snapshot) {
  if (snapshot == null || snapshot.isActive) {
    return 'Generation running';
  }
  if (snapshot.isComplete) {
    return 'Generation ready';
  }
  if (snapshot.isFailed) {
    return 'Generation needs attention';
  }
  return 'Generation status';
}

class _StatusGlyph extends StatelessWidget {
  const _StatusGlyph({required this.snapshot});

  final GenerationJobSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final current = snapshot;

    if (current == null || current.isActive) {
      final loaderColor = Theme.of(context).brightness == Brightness.light
          ? tokens.brandAccent
          : tokens.textPrimary;
      return NexusBoxLoader(
        size: NexusLoaderSize.sm,
        color: loaderColor,
        shadowColor: loaderColor.withValues(alpha: 0.16),
      );
    }

    if (current.isComplete) {
      return Icon(Icons.check_rounded, color: tokens.success, size: 26);
    }

    if (current.isFailed) {
      return Icon(Icons.priority_high_rounded, color: tokens.danger, size: 24);
    }

    return Icon(Icons.auto_awesome_rounded, color: tokens.brandAccent, size: 22);
  }
}

Future<void> _showGenerationStatusSheet(
  BuildContext context,
  GenerationJobController controller,
) {
  const radius = Radius.circular(NexusRadius.sheet);
  final navigatorContext = nexusNavigatorKey.currentState?.context ?? context;
  return showModalBottomSheet<void>(
    context: navigatorContext,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      return AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return _GenerationStatusSheet(controller: controller);
        },
      );
    },
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: radius),
    ),
  );
}

class _GenerationStatusSheet extends StatelessWidget {
  const _GenerationStatusSheet({required this.controller});

  final GenerationJobController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final snapshot = controller.current;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          decoration: BoxDecoration(
            color: tokens.surfaceRaised,
            borderRadius: BorderRadius.circular(NexusRadius.sheet),
            border: Border.all(color: tokens.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.34),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: snapshot == null
                ? _EmptyGenerationStatus(tokens: tokens)
                : _ActiveGenerationStatus(
                    tokens: tokens,
                    snapshot: snapshot,
                    controller: controller,
                  ),
          ),
        ),
      ),
    );
  }
}

class _EmptyGenerationStatus extends StatelessWidget {
  const _EmptyGenerationStatus({required this.tokens});

  final AppThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SheetHandle(tokens: tokens),
        const SizedBox(height: 20),
        Icon(Icons.auto_awesome_outlined, color: tokens.textMuted, size: 32),
        const SizedBox(height: 14),
        Text(
          'No generation running',
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Map, quiz, and slide generation status will appear here while Paladia stays open.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: tokens.textSecondary,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _ActiveGenerationStatus extends StatelessWidget {
  const _ActiveGenerationStatus({
    required this.tokens,
    required this.snapshot,
    required this.controller,
  });

  final AppThemeTokens tokens;
  final GenerationJobSnapshot snapshot;
  final GenerationJobController controller;

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(tokens, snapshot);
    final canOpenOrigin = snapshot.isComplete && snapshot.onOpenOrigin != null;
    final canRetry =
        snapshot.isFailed && snapshot.canRetry && snapshot.onRetry != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetHandle(tokens: tokens),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(color: statusColor.withValues(alpha: 0.28)),
              ),
              child: Center(child: _StatusGlyph(snapshot: snapshot)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: NexusMotion.quick,
                    child: Text(
                      snapshot.title,
                      key: ValueKey('title-${snapshot.stage}-${snapshot.title}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 18.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  AnimatedSwitcher(
                    duration: NexusMotion.quick,
                    child: Text(
                      snapshot.message,
                      key: ValueKey(
                        'message-${snapshot.stage}-${snapshot.message}',
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 13.5,
                        height: 1.38,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _StageRow(tokens: tokens, snapshot: snapshot),
        const SizedBox(height: 12),
        Text(
          _helperText(snapshot),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: 12,
            height: 1.35,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 18),
        if (snapshot.isActive)
          SizedBox(
            height: 52,
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Hide status',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: OutlinedButton(
                    onPressed: () {
                      controller.dismiss();
                      Navigator.of(context).pop();
                    },
                    child: const Text(
                      'Dismiss',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              if (canRetry || canOpenOrigin) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        if (canRetry) {
                          controller.retry();
                        } else {
                          controller.openOrigin();
                          controller.dismiss();
                        }
                      },
                      child: Text(
                        canRetry ? 'Retry' : 'Open Studio',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

String _helperText(GenerationJobSnapshot snapshot) {
  if (snapshot.isComplete) {
    return 'Review it now or dismiss this status.';
  }
  if (snapshot.isFailed) {
    return 'Retry keeps this note and its source selection in place.';
  }
  return 'Generation continues only while Paladia stays open.';
}

class _StageRow extends StatelessWidget {
  const _StageRow({required this.tokens, required this.snapshot});

  final AppThemeTokens tokens;
  final GenerationJobSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(tokens, snapshot);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: tokens.surfaceStrong.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(NexusRadius.lg),
        border: Border.all(color: tokens.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedSwitcher(
              duration: NexusMotion.quick,
              child: Text(
                snapshot.stage.label,
                key: ValueKey(snapshot.stage),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Text(
            snapshot.type.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle({required this.tokens});

  final AppThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 42,
        height: 4,
        decoration: BoxDecoration(
          color: tokens.borderStrong.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(NexusRadius.pill),
        ),
      ),
    );
  }
}

Color _statusColor(AppThemeTokens tokens, GenerationJobSnapshot? snapshot) {
  if (snapshot == null || snapshot.isActive) {
    return tokens.brandAccent;
  }
  if (snapshot.isComplete) {
    return tokens.success;
  }
  if (snapshot.isFailed) {
    return tokens.danger;
  }
  return tokens.textMuted;
}
