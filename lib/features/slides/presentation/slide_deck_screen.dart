import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/generation/presentation/generation_provenance_sheet.dart';
import 'package:nexus/features/slides/data/slide_deck_model.dart';
import 'package:nexus/features/slides/data/slide_deck_pptx_export_service.dart';
import 'package:nexus/features/slides/data/slide_deck_repository.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';
import 'package:url_launcher/url_launcher.dart';

class SlideDeckScreen extends StatefulWidget {
  const SlideDeckScreen({
    super.key,
    required this.deck,
    this.repository = const SlideDeckRepository(),
    this.onRegenerate,
  });

  final SlideDeckModel deck;
  final SlideDeckRepository repository;
  final Future<SlideDeckModel?> Function()? onRegenerate;

  @override
  State<SlideDeckScreen> createState() => _SlideDeckScreenState();
}

class _SlideDeckScreenState extends State<SlideDeckScreen> {
  late SlideDeckModel _deck;
  late Future<List<SlideDeckSlideModel>> _slidesFuture;
  late final PageController _pageController;
  final _pptxExportService = const SlideDeckPptxExportService();
  int _currentIndex = 0;
  bool _showEvidence = true;
  bool _isMutatingSlide = false;
  bool _isRegenerating = false;
  bool _isExportingPptx = false;

  @override
  void initState() {
    super.initState();
    _deck = widget.deck;
    _showEvidence = widget.deck.includeEvidence;
    _pageController = PageController();
    _slidesFuture = _loadSlides();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<List<SlideDeckSlideModel>> _loadSlides() {
    return widget.repository.fetchSlides(_deck.id, includeDeleted: true);
  }

  void _reloadSlides() {
    setState(() {
      _slidesFuture = _loadSlides();
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showGenerationDetails() {
    showGenerationProvenanceSheet(
      context: context,
      provenance: _deck.provenance,
      outputLabel: 'slide deck',
      createdAt: _deck.createdAt,
    );
  }

  Future<void> _goToPage(int index) async {
    if (!_pageController.hasClients || index == _currentIndex) return;
    await _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _requestRegenerate() async {
    final regenerate = widget.onRegenerate;
    if (regenerate == null || _isRegenerating) return;
    setState(() {
      _isRegenerating = true;
    });
    try {
      final nextDeck = await regenerate();
      if (!mounted) return;
      if (nextDeck == null) {
        _showMessage('Slide regeneration did not complete.');
        return;
      }
      setState(() {
        _deck = nextDeck;
        _currentIndex = 0;
        _showEvidence = nextDeck.includeEvidence;
        _slidesFuture = _loadSlides();
      });
      if (_pageController.hasClients) {
        unawaited(
          _pageController.animateToPage(
            0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          ),
        );
      }
      _showMessage('Slides regenerated.');
    } finally {
      if (mounted) {
        setState(() {
          _isRegenerating = false;
        });
      }
    }
  }

  Future<void> _leaveDuringRegeneration() async {
    _showMessage(
      'Regeneration is still running. Studio will show the latest deck when it finishes.',
    );
    Navigator.maybePop(context);
  }

  Future<void> _confirmDeleteSlide(SlideDeckSlideModel slide) async {
    if (_isMutatingSlide) return;
    await HapticFeedback.mediumImpact();
    if (!mounted) return;
    final shouldDelete = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _SlideDeleteSheet(
          title: slide.title,
          onCancel: () => Navigator.pop(sheetContext, false),
          onDelete: () => Navigator.pop(sheetContext, true),
        );
      },
    );
    if (shouldDelete == true) {
      await _softDeleteSlide(slide);
    }
  }

  Future<void> _softDeleteSlide(SlideDeckSlideModel slide) async {
    setState(() {
      _isMutatingSlide = true;
    });
    try {
      await widget.repository.softDeleteSlide(slide.id);
      if (!mounted) return;
      setState(() {
        _currentIndex = (_currentIndex - 1).clamp(0, _currentIndex);
        _slidesFuture = _loadSlides();
      });
      _showMessage('Slide hidden from this deck.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to delete slide.');
    } finally {
      if (mounted) {
        setState(() {
          _isMutatingSlide = false;
        });
      }
    }
  }

  Future<void> _restoreSlide(SlideDeckSlideModel slide) async {
    if (_isMutatingSlide) return;
    setState(() {
      _isMutatingSlide = true;
    });
    try {
      await widget.repository.restoreSlide(slide.id);
      if (!mounted) return;
      _reloadSlides();
      _showMessage('Slide restored.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to restore slide.');
    } finally {
      if (mounted) {
        setState(() {
          _isMutatingSlide = false;
        });
      }
    }
  }

  Future<void> _showDeletedSlides(
    List<SlideDeckSlideModel> deletedSlides,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _DeletedSlidesSheet(
          slides: deletedSlides,
          isBusy: _isMutatingSlide,
          onRestore: (slide) {
            Navigator.pop(sheetContext);
            unawaited(_restoreSlide(slide));
          },
        );
      },
    );
  }

  Future<void> _showCanvaHandoff(List<SlideDeckSlideModel> slides) async {
    final outline = _buildCanvaOutline(slides);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _CanvaHandoffSheet(
          outline: outline,
          onCopy: () async {
            await Clipboard.setData(ClipboardData(text: outline));
          },
          onOpenCanva: () async {
            final opened = await launchUrl(
              Uri.parse('https://www.canva.com/'),
              mode: LaunchMode.externalApplication,
            );
            if (!opened && mounted) {
              _showMessage('Could not open Canva on this device.');
            }
          },
        );
      },
    );
  }

  Future<void> _exportPptx(List<SlideDeckSlideModel> slides) async {
    if (_isExportingPptx || slides.isEmpty) return;
    setState(() {
      _isExportingPptx = true;
    });
    try {
      final bytes = _pptxExportService.buildPresentation(
        deck: _deck,
        slides: slides,
        includeEvidence: _showEvidence,
      );
      final path = await FilePicker.saveFile(
        dialogTitle: 'Save PowerPoint deck',
        fileName: _pptxExportService.suggestedFileName(_deck.title),
        type: FileType.custom,
        allowedExtensions: const ['pptx'],
        bytes: bytes,
      );
      if (!mounted) return;
      _showMessage(
        path == null ? 'PPTX export cancelled.' : 'PowerPoint deck exported.',
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to export PowerPoint deck.');
    } finally {
      if (mounted) {
        setState(() {
          _isExportingPptx = false;
        });
      }
    }
  }

  String _buildCanvaOutline(List<SlideDeckSlideModel> slides) {
    final buffer = StringBuffer()
      ..writeln('Create a university revision presentation in Canva.')
      ..writeln()
      ..writeln('Deck title: ${_deck.title}')
      ..writeln('Style: ${_styleLabel(_deck.style)} minimalist')
      ..writeln('Purpose: revision deck and study guide')
      ..writeln('Slide count: ${slides.length}')
      ..writeln()
      ..writeln('Design direction:')
      ..writeln(
        '- Use a clean 16:9 academic layout with restrained accent colors.',
      )
      ..writeln('- Keep text concise and readable on mobile.')
      ..writeln('- Treat evidence and study notes as speaker-note material.')
      ..writeln();

    final storedOutline = _deck.canvaOutline?.trim();
    if (storedOutline != null && storedOutline.isNotEmpty) {
      buffer
        ..writeln('Generated Canva outline:')
        ..writeln(storedOutline)
        ..writeln();
    }

    buffer.writeln('Slide plan:');
    for (final slide in slides) {
      buffer
        ..writeln()
        ..writeln('${slide.position}. ${slide.title}')
        ..writeln('Learning goal: ${slide.learningGoal}')
        ..writeln('Layout: ${slide.layoutType}');
      final hint = slide.canvaLayoutHint?.trim();
      if (hint != null && hint.isNotEmpty) {
        buffer.writeln('Canva layout hint: $hint');
      }
      buffer.writeln('Bullets:');
      for (final bullet in slide.bullets) {
        buffer.writeln('- $bullet');
      }
      final notes = slide.studyNotes?.trim();
      if (notes != null && notes.isNotEmpty) {
        buffer.writeln('Study notes: $notes');
      }
      final hook = slide.memoryHook?.trim();
      if (hook != null && hook.isNotEmpty) {
        buffer.writeln('Memory hook: $hook');
      }
      if (slide.evidenceSnippets.isNotEmpty) {
        buffer.writeln('Source evidence:');
        for (final snippet in slide.evidenceSnippets.take(2)) {
          buffer.writeln('- ${snippet.text} (${snippet.source})');
        }
      }
    }
    return buffer.toString().trim();
  }

  void _showEvidencePanel(
    SlideDeckSlideModel slide, {
    required bool isLandscape,
  }) {
    if (isLandscape) {
      setState(() {
        _showEvidence = !_showEvidence;
      });
      return;
    }
    setState(() {
      _showEvidence = !_showEvidence;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemOverlayStyleFor(tokens, Theme.of(context).brightness),
      child: Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            FutureBuilder<List<SlideDeckSlideModel>>(
              future: _slidesFuture,
              builder: (context, snapshot) {
                final allSlides =
                    snapshot.data ?? const <SlideDeckSlideModel>[];
                final activeSlides = allSlides
                    .where((slide) => !slide.isDeleted)
                    .toList(growable: false);
                final deletedSlides = allSlides
                    .where((slide) => slide.isDeleted)
                    .toList(growable: false);

                if (_currentIndex >= activeSlides.length &&
                    activeSlides.isNotEmpty) {
                  _currentIndex = activeSlides.length - 1;
                }

                return Column(
                  children: [
                    _SlideDeckTopBar(
                      title: _deck.title,
                      isCompact: isLandscape,
                      current: activeSlides.isEmpty ? 0 : _currentIndex + 1,
                      total: activeSlides.length,
                      style: _deck.style,
                      evidenceVisible: _showEvidence,
                      onToggleEvidence:
                          isLandscape &&
                              activeSlides.isNotEmpty &&
                              activeSlides[_currentIndex]
                                  .evidenceSnippets
                                  .isNotEmpty
                          ? () => _showEvidencePanel(
                              activeSlides[_currentIndex],
                              isLandscape: true,
                            )
                          : null,
                      onBack: () => Navigator.maybePop(context),
                      onRegenerate: widget.onRegenerate == null
                          ? null
                          : _requestRegenerate,
                      onDelete: activeSlides.isEmpty || activeSlides.length <= 1
                          ? null
                          : () => _confirmDeleteSlide(
                              activeSlides[_currentIndex],
                            ),
                      onRestore: deletedSlides.isEmpty
                          ? null
                          : () => _showDeletedSlides(deletedSlides),
                      onCanvaHandoff: activeSlides.isEmpty
                          ? null
                          : () => _showCanvaHandoff(activeSlides),
                      onExportPptx: activeSlides.isEmpty
                          ? null
                          : () => _exportPptx(activeSlides),
                      onShowGenerationDetails: _showGenerationDetails,
                    ),
                    Expanded(
                      child: _buildBody(
                        snapshot,
                        activeSlides,
                        deletedSlides,
                        isLandscape: isLandscape,
                      ),
                    ),
                  ],
                );
              },
            ),
            if (_isRegenerating)
              _BlockingProgressOverlay(
                title: 'Regenerating deck',
                message:
                    'This can take a short moment while Paladia rebuilds the latest slides from your source material.',
                actionLabel: 'Leave viewer',
                onAction: _leaveDuringRegeneration,
              ),
            if (_isExportingPptx)
              const _BlockingProgressOverlay(
                title: 'Exporting PPTX',
                message:
                    'Paladia is building an editable PowerPoint file from this revision deck.',
              ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildBody(
    AsyncSnapshot<List<SlideDeckSlideModel>> snapshot,
    List<SlideDeckSlideModel> activeSlides,
    List<SlideDeckSlideModel> deletedSlides, {
    required bool isLandscape,
  }) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const _CenteredState(
        icon: Icons.slideshow_outlined,
        title: 'Loading slides',
        message: 'Preparing the saved revision deck.',
        isLoading: true,
      );
    }

    if (snapshot.hasError) {
      return _CenteredState(
        icon: Icons.error_outline,
        title: 'Slides failed to load',
        message: 'Check your connection and try opening this deck again.',
        actionLabel: 'Retry',
        onAction: _reloadSlides,
      );
    }

    if (activeSlides.isEmpty) {
      return _DeletedSlidesOnlyState(
        deletedSlides: deletedSlides,
        isBusy: _isMutatingSlide,
        onRestore: _restoreSlide,
      );
    }

    final currentSlide = activeSlides[_currentIndex];
    if (isLandscape) {
      return _buildLandscapeViewer(activeSlides, currentSlide);
    }
    return _buildPortraitViewer(activeSlides, currentSlide);
  }

  Widget _buildPortraitViewer(
    List<SlideDeckSlideModel> activeSlides,
    SlideDeckSlideModel currentSlide,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
      children: [
        _CompactDeckStatus(
          current: _currentIndex + 1,
          total: activeSlides.length,
          style: _deck.style,
          evidenceVisible: _showEvidence,
          onToggleEvidence: currentSlide.evidenceSnippets.isEmpty
              ? null
              : () => _showEvidencePanel(currentSlide, isLandscape: false),
        ),
        const SizedBox(height: 12),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: _SlidePager(
            controller: _pageController,
            slides: activeSlides,
            deckStyle: _deck.style,
            currentIndex: _currentIndex,
            onPageChanged: (index) {
              setState(() {
                _currentIndex = index;
              });
            },
            onLongPressSlide: _confirmDeleteSlide,
          ),
        ),
        const SizedBox(height: 12),
        _SlideNavigator(
          current: _currentIndex + 1,
          total: activeSlides.length,
          onPrevious: _currentIndex == 0
              ? null
              : () => _goToPage(_currentIndex - 1),
          onNext: _currentIndex >= activeSlides.length - 1
              ? null
              : () => _goToPage(_currentIndex + 1),
        ),
        const SizedBox(height: 12),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _showEvidence
              ? _EvidenceSection(slide: currentSlide)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildLandscapeViewer(
    List<SlideDeckSlideModel> activeSlides,
    SlideDeckSlideModel currentSlide,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final evidenceWidth = (constraints.maxWidth * 0.27).clamp(
            230.0,
            280.0,
          );
          final evidenceHeight = (constraints.maxHeight * 0.82).clamp(
            210.0,
            330.0,
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: _showEvidence ? 12 : 0),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: _SlidePager(
                        controller: _pageController,
                        slides: activeSlides,
                        deckStyle: _deck.style,
                        currentIndex: _currentIndex,
                        onPageChanged: (index) {
                          setState(() {
                            _currentIndex = index;
                          });
                        },
                        onLongPressSlide: _confirmDeleteSlide,
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                width: _showEvidence ? evidenceWidth : 0,
                child: ClipRect(
                  child: _showEvidence
                      ? Align(
                          alignment: Alignment.centerRight,
                          widthFactor: 1,
                          child: SizedBox(
                            height: evidenceHeight,
                            child: _EvidenceSideSheet(slide: currentSlide),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SlideDeckTopBar extends StatelessWidget {
  const _SlideDeckTopBar({
    required this.title,
    required this.isCompact,
    required this.current,
    required this.total,
    required this.style,
    required this.evidenceVisible,
    required this.onToggleEvidence,
    required this.onBack,
    required this.onRegenerate,
    required this.onDelete,
    required this.onRestore,
    required this.onCanvaHandoff,
    required this.onExportPptx,
    required this.onShowGenerationDetails,
  });

  final String title;
  final bool isCompact;
  final int current;
  final int total;
  final String style;
  final bool evidenceVisible;
  final VoidCallback? onToggleEvidence;
  final VoidCallback onBack;
  final VoidCallback? onRegenerate;
  final VoidCallback? onDelete;
  final VoidCallback? onRestore;
  final VoidCallback? onCanvaHandoff;
  final VoidCallback? onExportPptx;
  final VoidCallback onShowGenerationDetails;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isCompact ? 2 : 8,
        12,
        isCompact ? 4 : 8,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
            color: tokens.textPrimary,
            visualDensity: isCompact ? VisualDensity.compact : null,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Revision deck',
                    style: TextStyle(
                      color: tokens.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isCompact && total > 0) ...[
            _StatusPill(label: '$current / $total', compact: true),
            const SizedBox(width: 6),
            _StatusPill(label: _styleLabel(style), compact: true),
            const SizedBox(width: 6),
            _EvidenceToggleButton(
              evidenceVisible: evidenceVisible,
              onToggleEvidence: onToggleEvidence,
              compact: true,
            ),
            const SizedBox(width: 4),
          ],
          _DeckActionMenu(
            onRegenerate: onRegenerate,
            onDelete: onDelete,
            onRestore: onRestore,
            onCanvaHandoff: onCanvaHandoff,
            onExportPptx: onExportPptx,
            onShowGenerationDetails: onShowGenerationDetails,
            compact: isCompact,
          ),
        ],
      ),
    );
  }
}

class _DeckActionMenu extends StatelessWidget {
  const _DeckActionMenu({
    required this.onRegenerate,
    required this.onDelete,
    required this.onRestore,
    required this.onCanvaHandoff,
    required this.onExportPptx,
    required this.onShowGenerationDetails,
    required this.compact,
  });

  final VoidCallback? onRegenerate;
  final VoidCallback? onDelete;
  final VoidCallback? onRestore;
  final VoidCallback? onCanvaHandoff;
  final VoidCallback? onExportPptx;
  final VoidCallback onShowGenerationDetails;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return PopupMenuButton<_SlideMenuAction>(
      tooltip: 'Deck actions',
      color: tokens.surfaceStrong,
      iconColor: tokens.textPrimary,
      elevation: 10,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.border),
      ),
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 224),
      onSelected: (action) {
        switch (action) {
          case _SlideMenuAction.regenerate:
            onRegenerate?.call();
          case _SlideMenuAction.delete:
            onDelete?.call();
          case _SlideMenuAction.restore:
            onRestore?.call();
          case _SlideMenuAction.canva:
            onCanvaHandoff?.call();
          case _SlideMenuAction.exportPptx:
            onExportPptx?.call();
          case _SlideMenuAction.generationDetails:
            onShowGenerationDetails();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<_SlideMenuAction>(
          enabled: false,
          height: 34,
          child: Text(
            'Deck actions',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        PopupMenuItem(
          value: _SlideMenuAction.canva,
          enabled: onCanvaHandoff != null,
          child: _MenuLabel(
            icon: Icons.draw_outlined,
            label: 'Canva handoff',
            accent: const Color(0xFF00C4CC),
            enabled: onCanvaHandoff != null,
          ),
        ),
        PopupMenuItem(
          value: _SlideMenuAction.exportPptx,
          enabled: onExportPptx != null,
          child: _MenuLabel(
            icon: Icons.file_download_outlined,
            label: 'Export PPTX',
            accent: const Color(0xFFD24726),
            enabled: onExportPptx != null,
          ),
        ),
        PopupMenuItem(
          value: _SlideMenuAction.generationDetails,
          child: _MenuLabel(
            icon: Icons.info_outline_rounded,
            label: 'Generation details',
            accent: tokens.textSecondary,
            enabled: true,
          ),
        ),
        const PopupMenuDivider(height: 10),
        PopupMenuItem(
          value: _SlideMenuAction.regenerate,
          enabled: onRegenerate != null,
          child: _MenuLabel(
            icon: Icons.refresh_rounded,
            label: 'Regenerate deck',
            accent: tokens.source,
            enabled: onRegenerate != null,
          ),
        ),
        PopupMenuItem(
          value: _SlideMenuAction.delete,
          enabled: onDelete != null,
          child: _MenuLabel(
            icon: Icons.delete_outline_rounded,
            label: 'Delete current slide',
            accent: tokens.danger,
            enabled: onDelete != null,
          ),
        ),
        PopupMenuItem(
          value: _SlideMenuAction.restore,
          enabled: onRestore != null,
          child: _MenuLabel(
            icon: Icons.restore_rounded,
            label: 'Restore deleted slides',
            accent: tokens.textSecondary,
            enabled: onRestore != null,
          ),
        ),
      ],
      child: Container(
        width: compact ? 38 : 44,
        height: compact ? 38 : 44,
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: tokens.border),
        ),
        child: Icon(
          Icons.more_horiz_rounded,
          color: tokens.textPrimary,
        ),
      ),
    );
  }
}

class _EvidenceToggleButton extends StatelessWidget {
  const _EvidenceToggleButton({
    required this.evidenceVisible,
    required this.onToggleEvidence,
    this.compact = false,
  });

  final bool evidenceVisible;
  final VoidCallback? onToggleEvidence;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return IconButton.filledTonal(
      tooltip: evidenceVisible ? 'Hide evidence' : 'Show evidence',
      onPressed: onToggleEvidence,
      icon: Icon(
        evidenceVisible ? Icons.fact_check_rounded : Icons.fact_check_outlined,
        size: compact ? 18 : 22,
      ),
      color: tokens.textPrimary,
      disabledColor: tokens.textSecondary.withValues(
        alpha: 0.45,
      ),
      visualDensity: compact ? VisualDensity.compact : null,
      style: IconButton.styleFrom(
        backgroundColor: evidenceVisible
            ? tokens.sourceSoft
            : tokens.surface,
        disabledBackgroundColor: tokens.surfaceTint,
        minimumSize: compact ? const Size(36, 36) : null,
        tapTargetSize: compact
            ? MaterialTapTargetSize.shrinkWrap
            : MaterialTapTargetSize.padded,
      ),
    );
  }
}

enum _SlideMenuAction {
  canva,
  exportPptx,
  generationDetails,
  regenerate,
  delete,
  restore,
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({
    required this.icon,
    required this.label,
    required this.accent,
    required this.enabled,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final contentColor = enabled
        ? tokens.textPrimary
        : tokens.textSecondary.withValues(alpha: 0.48);
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: enabled ? 0.16 : 0.06),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: enabled ? accent : contentColor, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: contentColor, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _CompactDeckStatus extends StatelessWidget {
  const _CompactDeckStatus({
    required this.current,
    required this.total,
    required this.style,
    required this.evidenceVisible,
    required this.onToggleEvidence,
  });

  final int current;
  final int total;
  final String style;
  final bool evidenceVisible;
  final VoidCallback? onToggleEvidence;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatusPill(label: '$current / $total'),
        const SizedBox(width: 8),
        _StatusPill(label: _styleLabel(style)),
        const Spacer(),
        _EvidenceToggleButton(
          evidenceVisible: evidenceVisible,
          onToggleEvidence: onToggleEvidence,
        ),
      ],
    );
  }
}

class _SlidePager extends StatelessWidget {
  const _SlidePager({
    required this.controller,
    required this.slides,
    required this.deckStyle,
    required this.currentIndex,
    required this.onPageChanged,
    required this.onLongPressSlide,
  });

  final PageController controller;
  final List<SlideDeckSlideModel> slides;
  final String deckStyle;
  final int currentIndex;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<SlideDeckSlideModel> onLongPressSlide;

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: controller,
      itemCount: slides.length,
      onPageChanged: onPageChanged,
      itemBuilder: (context, index) {
        final slide = slides[index];
        return AnimatedScale(
          duration: const Duration(milliseconds: 180),
          scale: index == currentIndex ? 1 : 0.96,
          curve: Curves.easeOutCubic,
          child: GestureDetector(
            onLongPress: () => onLongPressSlide(slide),
            child: _SlideCanvas(deckStyle: deckStyle, slide: slide),
          ),
        );
      },
    );
  }
}

class _SlideCanvas extends StatelessWidget {
  const _SlideCanvas({required this.deckStyle, required this.slide});

  final String deckStyle;
  final SlideDeckSlideModel slide;

  @override
  Widget build(BuildContext context) {
    final palette = _SlidePalette.fromStyle(deckStyle);
    return Container(
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: 960,
            height: 540,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: palette.background)),
                Positioned(
                  left: 44,
                  top: 44,
                  bottom: 44,
                  child: Container(
                    width: 15,
                    color: palette.accent.withValues(alpha: 0.42),
                  ),
                ),
                Positioned(
                  right: 42,
                  top: 42,
                  child: Text(
                    '${slide.position}',
                    style: TextStyle(
                      color: palette.accent.withValues(alpha: 0.62),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(82, 44, 58, 42),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        slide.title.toUpperCase(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 43,
                          height: 0.98,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        slide.learningGoal,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 18,
                          height: 1.28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final bullet in slide.bullets.take(4))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 9,
                                      height: 9,
                                      margin: const EdgeInsets.only(top: 9),
                                      decoration: BoxDecoration(
                                        color: palette.accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 18),
                                    Expanded(
                                      child: Text(
                                        bullet,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 19,
                                          height: 1.24,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      _SlideStudyFooter(
                        slide: slide,
                        palette: palette,
                        fontSize: 17,
                        horizontalPadding: 18,
                        verticalPadding: 13,
                        radius: 10,
                      ),
                    ],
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

class _SlideStudyFooter extends StatelessWidget {
  const _SlideStudyFooter({
    required this.slide,
    required this.palette,
    this.fontSize = 10.5,
    this.horizontalPadding = 10,
    this.verticalPadding = 7,
    this.radius = 6,
  });

  final SlideDeckSlideModel slide;
  final _SlidePalette palette;
  final double fontSize;
  final double horizontalPadding;
  final double verticalPadding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final hook = _trimmed(slide.memoryHook);
    final notes = _trimmed(slide.studyNotes);
    final text = hook ?? notes;
    if (text == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: palette.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: palette.textSecondary,
          fontSize: fontSize,
          height: 1.22,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SlideNavigator extends StatelessWidget {
  const _SlideNavigator({
    required this.current,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  final int current;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Row(
      children: [
        _RoundIconButton(
          icon: Icons.chevron_left_rounded,
          onPressed: onPrevious,
        ),
        Expanded(
          child: Text(
            'Slide $current of $total',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        _RoundIconButton(icon: Icons.chevron_right_rounded, onPressed: onNext),
      ],
    );
  }
}

class _EvidenceSection extends StatelessWidget {
  const _EvidenceSection({required this.slide});

  final SlideDeckSlideModel slide;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    if (slide.evidenceSnippets.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _panelDecoration(tokens),
      child: _EvidenceContent(slide: slide),
    );
  }
}

class _EvidenceSideSheet extends StatelessWidget {
  const _EvidenceSideSheet({required this.slide});

  final SlideDeckSlideModel slide;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      height: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(
        tokens,
        color: tokens.surfaceStrong,
      ),
      child: SingleChildScrollView(child: _EvidenceContent(slide: slide)),
    );
  }
}

class _EvidenceContent extends StatelessWidget {
  const _EvidenceContent({required this.slide});

  final SlideDeckSlideModel slide;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Source evidence',
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        for (final snippet in slide.evidenceSnippets)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${snippet.text} (${snippet.source})',
              style: TextStyle(
                color: tokens.textSecondary,
                height: 1.42,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (_trimmed(slide.studyNotes) != null) ...[
          Divider(color: tokens.border),
          const SizedBox(height: 8),
          Text(
            'Study notes',
            style: TextStyle(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _trimmed(slide.studyNotes)!,
            style: TextStyle(
              color: tokens.textSecondary,
              height: 1.42,
            ),
          ),
        ],
      ],
    );
  }
}

class _BlockingProgressOverlay extends StatelessWidget {
  const _BlockingProgressOverlay({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Positioned.fill(
      child: Material(
        color: tokens.scrim,
        child: Center(
          child: Container(
            width: 300,
            padding: const EdgeInsets.all(22),
            decoration: _panelDecoration(
              tokens,
              color: tokens.surfaceStrong,
              borderColor: tokens.source.withValues(
                alpha: 0.28,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NexusMorphLoader(
                  size: NexusLoaderSize.md,
                  color: tokens.source,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tokens.textSecondary,
                    height: 1.4,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: onAction,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tokens.textPrimary,
                      side: BorderSide(color: tokens.border),
                    ),
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SlideDeleteSheet extends StatelessWidget {
  const _SlideDeleteSheet({
    required this.title,
    required this.onCancel,
    required this.onDelete,
  });

  final String title;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: _panelDecoration(
          tokens,
          color: tokens.surfaceStrong,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Delete this slide?',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tokens.textPrimary,
                      side: BorderSide(color: tokens.border),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: onDelete,
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.danger,
                      foregroundColor: tokens.textInverse,
                    ),
                    child: const Text('Delete'),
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

class _CanvaHandoffSheet extends StatefulWidget {
  const _CanvaHandoffSheet({
    required this.outline,
    required this.onCopy,
    required this.onOpenCanva,
  });

  final String outline;
  final Future<void> Function() onCopy;
  final VoidCallback onOpenCanva;

  @override
  State<_CanvaHandoffSheet> createState() => _CanvaHandoffSheetState();
}

class _CanvaHandoffSheetState extends State<_CanvaHandoffSheet> {
  bool _copied = false;

  Future<void> _copyOutline() async {
    await widget.onCopy();
    if (!mounted) return;
    setState(() {
      _copied = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 1900));
    if (!mounted) return;
    setState(() {
      _copied = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + viewInsets.bottom),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.76,
          ),
          padding: const EdgeInsets.all(18),
          decoration: _panelDecoration(
            tokens,
            color: tokens.surfaceStrong,
            borderColor: const Color(0xFF00C4CC).withValues(alpha: 0.24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00C4CC).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.draw_outlined,
                      color: Color(0xFF00C4CC),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Canva handoff',
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Copy this outline into Canva Magic Design or a template.',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.surfaceTint,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: tokens.border),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      widget.outline,
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 12,
                        height: 1.36,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenCanva,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open Canva'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.textPrimary,
                        side: BorderSide(color: tokens.border),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _copyOutline,
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copy outline'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF00C4CC),
                        foregroundColor: tokens.textInverse,
                      ),
                    ),
                  ),
                ],
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _copied
                    ? Padding(
                        key: const ValueKey('copied'),
                        padding: const EdgeInsets.only(top: 12),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF00C4CC,
                            ).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(
                                0xFF00C4CC,
                              ).withValues(alpha: 0.32),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF00C4CC),
                                size: 18,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Outline copied. You can open Canva or close this handoff when ready.',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('empty')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeletedSlidesSheet extends StatelessWidget {
  const _DeletedSlidesSheet({
    required this.slides,
    required this.isBusy,
    required this.onRestore,
  });

  final List<SlideDeckSlideModel> slides;
  final bool isBusy;
  final ValueChanged<SlideDeckSlideModel> onRestore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: _panelDecoration(tokens, color: tokens.surfaceStrong),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Deleted slides',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            for (final slide in slides)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  slide.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                trailing: TextButton(
                  onPressed: isBusy ? null : () => onRestore(slide),
                  child: const Text('Restore'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DeletedSlidesOnlyState extends StatelessWidget {
  const _DeletedSlidesOnlyState({
    required this.deletedSlides,
    required this.isBusy,
    required this.onRestore,
  });

  final List<SlideDeckSlideModel> deletedSlides;
  final bool isBusy;
  final ValueChanged<SlideDeckSlideModel> onRestore;

  @override
  Widget build(BuildContext context) {
    if (deletedSlides.isEmpty) {
      return const _CenteredState(
        icon: Icons.slideshow_outlined,
        title: 'No slides saved',
        message: 'Regenerate this deck from Studio to create revision slides.',
      );
    }
    return _CenteredState(
      icon: Icons.delete_outline_rounded,
      title: 'All slides hidden',
      message: 'Use the menu to restore deleted slides or regenerate the deck.',
      actionLabel: 'Restore slides',
      onAction: () => onRestore(deletedSlides.first),
    );
  }
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({
    required this.icon,
    required this.title,
    required this.message,
    this.isLoading = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final bool isLoading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Center(
      key: ValueKey<String>(title),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              NexusMorphLoader(
                size: NexusLoaderSize.lg,
                color: tokens.source,
              )
            else
              Icon(icon, color: tokens.source, size: 36),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w900,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.textSecondary,
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  foregroundColor: tokens.textPrimary,
                  side: BorderSide(color: tokens.border),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return IconButton.filledTonal(
      onPressed: onPressed,
      icon: Icon(icon),
      color: tokens.textPrimary,
      disabledColor: tokens.textSecondary.withValues(
        alpha: 0.45,
      ),
      style: IconButton.styleFrom(
        backgroundColor: tokens.surface,
        disabledBackgroundColor: tokens.surfaceTint,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, this.compact = false});

  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 10,
        vertical: compact ? 5 : 6,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: tokens.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SlidePalette {
  const _SlidePalette({
    required this.background,
    required this.border,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
  });

  final Color background;
  final Color border;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;

  factory _SlidePalette.fromStyle(String style) {
    switch (style) {
      case 'dark_minimalist':
        return const _SlidePalette(
          background: Color(0xFF111821),
          border: Color(0xFF304154),
          accent: NexusColors.studioMagenta,
          textPrimary: NexusColors.darkTextPrimary,
          textSecondary: NexusColors.darkTextSecondary,
        );
      case 'neutral_simple':
        return const _SlidePalette(
          background: Color(0xFFF4F1EA),
          border: Color(0xFFD8CFBE),
          accent: Color(0xFF7C5E4B),
          textPrimary: Color(0xFF1D1B18),
          textSecondary: Color(0xFF5E554B),
        );
      case 'clean_light':
      default:
        return const _SlidePalette(
          background: Color(0xFFF8FAFC),
          border: Color(0xFFD8E2EA),
          accent: Color(0xFF2F7193),
          textPrimary: Color(0xFF111827),
          textSecondary: Color(0xFF536172),
        );
    }
  }
}

BoxDecoration _panelDecoration(
  AppThemeTokens tokens, {
  Color? color,
  Color? borderColor,
}) {
  return BoxDecoration(
    color: color ?? tokens.surface,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: borderColor ?? tokens.border),
  );
}

String _styleLabel(String style) {
  switch (style) {
    case 'dark_minimalist':
      return 'Dark';
    case 'neutral_simple':
      return 'Neutral';
    case 'clean_light':
    default:
      return 'Light';
  }
}

String? _trimmed(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}
