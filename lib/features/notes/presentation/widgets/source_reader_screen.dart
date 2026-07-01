import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/notes/data/note_pdf_import_service.dart';
import 'package:nexus/features/notes/presentation/widgets/note_action_dialog.dart';
import 'package:nexus/features/notes/presentation/widgets/note_meta_widgets.dart';

const Color _darkCanvas = NexusColors.darkCanvas;
const Color _documentStage = NexusColors.darkSurface;
const Color _documentSurface = NexusColors.darkSurfaceRaised;
const Color _primaryPurple = NexusColors.noteLavender;
const Color _textGrey = NexusColors.darkTextSecondary;
const Color _softGold = NexusColors.sourceAmber;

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

    final selectedPage = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return NoteActionDialog(
          icon: Icons.find_in_page_outlined,
          accentColor: _softGold,
          title: 'Jump to page',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter a page number between 1 and ${widget.pages.length}. ${widget.readablePageCount} readable pages were extracted from this source.',
                style: TextStyle(
                  color: _textGrey.withValues(alpha: 0.88),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Page number',
                  hintStyle: TextStyle(
                    color: _textGrey.withValues(alpha: 0.45),
                  ),
                  filled: true,
                  fillColor: _darkCanvas,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: _softGold.withValues(alpha: 0.18),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: _softGold),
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
    final readerStage = _documentStage;
    final documentSurface = _documentSurface;
    final documentBorder = _softGold.withValues(alpha: 0.12);
    final text = _currentPage.text.trim();
    final hasReadableText = text.isNotEmpty;
    final displayText = text;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _close();
      },
      child: Scaffold(
        backgroundColor: _darkCanvas,
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            decoration: BoxDecoration(
              color: _documentStage,
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.26),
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
                          backgroundColor: _primaryPurple,
                          foregroundColor: _darkCanvas,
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
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(42),
                          side: BorderSide(
                            color: _softGold.withValues(alpha: 0.26),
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
                          color: _softGold,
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
                            style: const TextStyle(
                              color: Colors.white,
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
                              color: _textGrey.withValues(alpha: 0.82),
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
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Colors.white10),
                            ),
                            child: Text(
                              hasReadableText
                                  ? 'Extracted page view'
                                  : 'Unreadable page',
                              style: TextStyle(
                                color: _textGrey.withValues(alpha: 0.84),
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
                            border: Border.all(color: Colors.white10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.18),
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
                                              color: _softGold,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            'Page ${_currentPage.number}',
                                            style: const TextStyle(
                                              color: _softGold,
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
                                              color: Colors.white.withValues(
                                                alpha: 0.42,
                                              ),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Divider(
                                        color: Colors.white.withValues(
                                          alpha: 0.08,
                                        ),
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
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.96,
                                                          ),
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
                                                        color: Colors.white
                                                            .withValues(
                                                              alpha: 0.38,
                                                            ),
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
                                                          color: _textGrey
                                                              .withValues(
                                                                alpha: 0.88,
                                                              ),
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
                                                          color: Colors.white
                                                              .withValues(
                                                                alpha: 0.5,
                                                              ),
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
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.05),
        foregroundColor: Colors.white,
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _softGold.withValues(alpha: 0.16)),
      ),
      child: Text(
        'Page $currentPage/$totalPages',
        style: const TextStyle(
          color: Colors.white,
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
    final disabled = onPressed == null;

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: disabled
            ? _textGrey.withValues(alpha: 0.42)
            : Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.03),
        disabledForegroundColor: _textGrey.withValues(alpha: 0.42),
        disabledBackgroundColor: Colors.white.withValues(alpha: 0.03),
        minimumSize: const Size.fromHeight(42),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(
          color: Colors.white.withValues(alpha: disabled ? 0.05 : 0.1),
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
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: _softGold.withValues(alpha: 0.08),
        minimumSize: const Size.fromHeight(42),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(color: _softGold.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.find_in_page_outlined, color: _softGold, size: 17),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  color: _textGrey.withValues(alpha: 0.78),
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
