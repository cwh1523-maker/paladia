import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/notes/data/note_pdf_import_service.dart';
import 'package:nexus/features/notes/presentation/widgets/note_action_dialog.dart';
import 'package:nexus/features/notes/presentation/widgets/note_meta_widgets.dart';

enum SourceReaderAction { append, replace }

class SourceReaderResult {
  const SourceReaderResult({required this.selectedPageIndex, this.action});

  final int selectedPageIndex;
  final SourceReaderAction? action;
}

class SourceReaderScreen extends StatefulWidget {
  const SourceReaderScreen({
    super.key,
    required this.sourceLabel,
    required this.pages,
    required this.initialPageIndex,
    required this.readablePageCount,
  });

  final String sourceLabel;
  final List<NotePdfPage> pages;
  final int initialPageIndex;
  final int readablePageCount;

  @override
  State<SourceReaderScreen> createState() => _SourceReaderScreenState();
}

class _SourceReaderScreenState extends State<SourceReaderScreen> {
  final _scrollController = ScrollController();
  late int _currentPageIndex;

  NotePdfPage get _currentPage => widget.pages[_currentPageIndex];

  @override
  void initState() {
    super.initState();
    _currentPageIndex = widget.initialPageIndex.clamp(
      0,
      widget.pages.length - 1,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _resetReaderScroll() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(0);
  }

  void _moveToPage(int nextIndex) {
    if (nextIndex < 0 || nextIndex >= widget.pages.length) {
      return;
    }

    setState(() {
      _currentPageIndex = nextIndex;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resetReaderScroll();
    });
  }

  Future<void> _openPageFinder() async {
    final controller = TextEditingController(text: '${_currentPage.number}');
    final tokens = context.nexusTokens;

    final selectedPage = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return NoteActionDialog(
          icon: Icons.find_in_page_outlined,
          accentColor: tokens.source,
          title: 'Jump to page',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter a page number between 1 and ${widget.pages.length}. ${widget.readablePageCount} readable pages were extracted from this source.',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Page number',
                  hintStyle: TextStyle(
                    color: tokens.textMuted,
                  ),
                  filled: true,
                  fillColor: tokens.surfaceTint,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: tokens.source.withValues(alpha: 0.18),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: tokens.border,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(color: tokens.source),
                  ),
                ),
                onSubmitted: (value) {
                  final parsed = int.tryParse(value.trim());
                  Navigator.pop(dialogContext, parsed);
                },
              ),
            ],
          ),
          actions: [
            NoteDialogButtonSpec(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            NoteDialogButtonSpec(
              label: 'Go',
              isPrimary: true,
              onPressed: () => Navigator.pop(
                dialogContext,
                int.tryParse(controller.text.trim()),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || selectedPage == null) {
      return;
    }

    if (selectedPage < 1 || selectedPage > widget.pages.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Enter a page between 1 and ${widget.pages.length}.'),
        ),
      );
      return;
    }

    _moveToPage(selectedPage - 1);
  }

  void _close({SourceReaderAction? action}) {
    Navigator.pop(
      context,
      SourceReaderResult(selectedPageIndex: _currentPageIndex, action: action),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final readerStage = tokens.surface;
    final documentSurface = tokens.surfaceRaised;
    final documentBorder = tokens.source.withValues(alpha: 0.16);
    final overlayStyle = AppTheme.systemOverlayStyleFor(
      tokens,
      Theme.of(context).brightness,
    );
    final text = _currentPage.text.trim();
    final hasReadableText = text.isNotEmpty;
    final displayText = text;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _close();
      },
      child: Scaffold(
        backgroundColor: tokens.canvas,
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            decoration: BoxDecoration(
              color: readerStage,
              border: Border(
                top: BorderSide(color: tokens.border),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ReaderDockButton(
                        label: 'Previous',
                        icon: Icons.arrow_back_ios_new_rounded,
                        onPressed: _currentPageIndex <= 0
                            ? null
                            : () => _moveToPage(_currentPageIndex - 1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReaderPageFinderButton(
                        label: 'Page ${_currentPage.number}',
                        subtitle: 'Jump',
                        onPressed: _openPageFinder,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReaderDockButton(
                        label: 'Next',
                        icon: Icons.arrow_forward_ios_rounded,
                        reverse: true,
                        onPressed: _currentPageIndex >= widget.pages.length - 1
                            ? null
                            : () => _moveToPage(_currentPageIndex + 1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _close(action: SourceReaderAction.append),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tokens.notes,
                          foregroundColor: tokens.canvas,
                          minimumSize: const Size.fromHeight(42),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.playlist_add_rounded, size: 17),
                        label: const Text(
                          'Append to Notes',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _close(action: SourceReaderAction.replace),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tokens.textPrimary,
                          minimumSize: const Size.fromHeight(42),
                          side: BorderSide(
                            color: tokens.source.withValues(alpha: 0.38),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: Icon(
                          Icons.swap_horiz_rounded,
                          color: tokens.source,
                          size: 17,
                        ),
                        label: const Text(
                          'Replace Notes',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Row(
                  children: [
                    _HeaderIconButton(
                      icon: Icons.arrow_back_rounded,
                      onPressed: _close,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.sourceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Document reader',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _ReaderPageBadge(
                      currentPage: _currentPage.number,
                      totalPages: widget.pages.length,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          NoteMetaChip(
                            label: '${_currentPage.wordCount} page words',
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.surfaceTint,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: tokens.border),
                            ),
                            child: Text(
                              hasReadableText
                                  ? 'Extracted page view'
                                  : 'Unreadable page',
                              style: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                          decoration: BoxDecoration(
                            color: readerStage,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: tokens.border),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 14,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    16,
                                    16,
                                    16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: documentSurface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: documentBorder),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.14,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: tokens.source,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            'Page ${_currentPage.number}',
                                            style: TextStyle(
                                              color: tokens.source,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            hasReadableText
                                                ? 'Extracted text'
                                                : 'No readable text',
                                            style: TextStyle(
                                              color: tokens.textMuted,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Divider(
                                        color: tokens.border,
                                        height: 1,
                                      ),
                                      const SizedBox(height: 14),
                                      Expanded(
                                        child: hasReadableText
                                            ? Scrollbar(
                                                controller: _scrollController,
                                                thumbVisibility: true,
                                                child: SingleChildScrollView(
                                                  controller: _scrollController,
                                                  padding:
                                                      const EdgeInsets.only(
                                                        right: 6,
                                                      ),
                                                  child: SelectableText(
                                                    displayText,
                                                    style: TextStyle(
                                                      color: tokens.textPrimary,
                                                      fontSize: 15.5,
                                                      height: 1.72,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : Center(
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                      ),
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .text_snippet_outlined,
                                                        color: tokens.textMuted,
                                                        size: 28,
                                                      ),
                                                      const SizedBox(
                                                        height: 10,
                                                      ),
                                                      Text(
                                                        'This page does not contain readable extracted text.',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: TextStyle(
                                                          color: tokens.textSecondary,
                                                          fontSize: 13,
                                                          height: 1.45,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        'Move to another page or jump directly to a page with readable text.',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: TextStyle(
                                                          color: tokens.textMuted,
                                                          fontSize: 11.5,
                                                          height: 1.45,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return IconButton(
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: tokens.surfaceTint,
        foregroundColor: tokens.textPrimary,
        minimumSize: const Size(44, 44),
      ),
      icon: Icon(icon),
    );
  }
}

class _ReaderPageBadge extends StatelessWidget {
  const _ReaderPageBadge({required this.currentPage, required this.totalPages});

  final int currentPage;
  final int totalPages;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.source.withValues(alpha: 0.3)),
      ),
      child: Text(
        'Page $currentPage/$totalPages',
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ReaderDockButton extends StatelessWidget {
  const _ReaderDockButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.reverse = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final disabled = onPressed == null;

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: disabled
            ? tokens.textMuted.withValues(alpha: 0.58)
            : tokens.textPrimary,
        backgroundColor: tokens.surfaceTint,
        disabledForegroundColor: tokens.textMuted.withValues(alpha: 0.58),
        disabledBackgroundColor: tokens.surfaceTint,
        minimumSize: const Size.fromHeight(42),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(
          color: disabled ? tokens.border : tokens.borderStrong,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: reverse
            ? [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(icon, size: 16),
              ]
            : [
                Icon(icon, size: 16),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ],
      ),
    );
  }
}

class _ReaderPageFinderButton extends StatelessWidget {
  const _ReaderPageFinderButton({
    required this.label,
    required this.subtitle,
    required this.onPressed,
  });

  final String label;
  final String subtitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: tokens.textPrimary,
        backgroundColor: tokens.sourceSoft,
        minimumSize: const Size.fromHeight(42),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(color: tokens.source.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.find_in_page_outlined, color: tokens.source, size: 17),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
