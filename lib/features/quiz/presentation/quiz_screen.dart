import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/generation/presentation/generation_provenance_sheet.dart';
import 'package:nexus/features/quiz/data/quiz_model.dart';
import 'package:nexus/features/quiz/data/quiz_repository.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';

enum _QuizStage { start, answering, finished }

class QuizScreen extends StatefulWidget {
  const QuizScreen({
    super.key,
    required this.quiz,
    this.repository = const QuizRepository(),
  });

  final QuizModel quiz;
  final QuizRepository repository;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {

  late Future<List<QuizQuestionWithOptions>> _questionsFuture;
  _QuizStage _stage = _QuizStage.start;
  int _currentIndex = 0;
  bool _answerRevealed = false;
  final Map<String, String> _selectedAnswers = {};

  @override
  void initState() {
    super.initState();
    _questionsFuture = widget.repository.fetchQuizQuestionsWithOptions(
      widget.quiz.id,
    );
  }

  void _reloadQuestions() {
    setState(() {
      _questionsFuture = widget.repository.fetchQuizQuestionsWithOptions(
        widget.quiz.id,
      );
      _stage = _QuizStage.start;
      _currentIndex = 0;
      _answerRevealed = false;
      _selectedAnswers.clear();
    });
  }

  void _startQuiz() {
    setState(() {
      _stage = _QuizStage.answering;
      _currentIndex = 0;
      _answerRevealed = false;
      _selectedAnswers.clear();
    });
  }

  void _selectAnswer(String optionKey) {
    if (_answerRevealed) {
      return;
    }
    setState(() {
      _selectedAnswers[_currentQuestionKey] = optionKey;
    });
  }

  void _revealAnswer() {
    if (_selectedAnswers[_currentQuestionKey] == null) {
      return;
    }
    setState(() {
      _answerRevealed = true;
    });
  }

  void _moveNext(int questionCount) {
    setState(() {
      if (_currentIndex >= questionCount - 1) {
        _stage = _QuizStage.finished;
      } else {
        _currentIndex += 1;
        _answerRevealed = false;
      }
    });
  }

  String get _currentQuestionKey => 'q$_currentIndex';

  int _score(List<QuizQuestionWithOptions> questions) {
    var total = 0;
    for (var i = 0; i < questions.length; i++) {
      final selected = _selectedAnswers['q$i'];
      if (selected != null && questions[i].isCorrectAnswer(selected)) {
        total += 1;
      }
    }
    return total;
  }

  void _showGenerationDetails() {
    showGenerationProvenanceSheet(
      context: context,
      provenance: widget.quiz.provenance,
      outputLabel: 'quiz',
      createdAt: widget.quiz.createdAt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemOverlayStyleFor(tokens, Theme.of(context).brightness),
      child: Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: FutureBuilder<List<QuizQuestionWithOptions>>(
          future: _questionsFuture,
          builder: (context, snapshot) {
            final questions =
                snapshot.data ?? const <QuizQuestionWithOptions>[];
            return Column(
              children: [
                _QuizTopBar(
                  title: widget.quiz.title,
                  onShowGenerationDetails: _showGenerationDetails,
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _buildBody(snapshot, questions),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      ),
    );
  }

  Widget _buildBody(
    AsyncSnapshot<List<QuizQuestionWithOptions>> snapshot,
    List<QuizQuestionWithOptions> questions,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const _CenteredState(
        icon: Icons.hourglass_empty_outlined,
        title: 'Loading quiz',
        message: 'Preparing questions and source-backed explanations.',
        isLoading: true,
      );
    }

    if (snapshot.hasError) {
      return _CenteredState(
        icon: Icons.error_outline,
        title: 'Quiz failed to load',
        message: 'Check your connection and try opening this quiz again.',
        actionLabel: 'Retry',
        onAction: _reloadQuestions,
      );
    }

    if (questions.isEmpty) {
      return _CenteredState(
        icon: Icons.quiz_outlined,
        title: 'No questions saved',
        message:
            'Regenerate this quiz from Studio to create revision questions.',
        actionLabel: 'Back',
        onAction: () => Navigator.maybePop(context),
      );
    }

    switch (_stage) {
      case _QuizStage.start:
        return _buildStartView(questions);
      case _QuizStage.answering:
        return _buildQuestionView(questions);
      case _QuizStage.finished:
        return _buildResultView(questions);
    }
  }

  Widget _buildStartView(List<QuizQuestionWithOptions> questions) {
    final tokens = context.nexusTokens;
    return ListView(
      key: const ValueKey<String>('quiz-start'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        _InfoPanel(
          icon: Icons.quiz_outlined,
          accent: tokens.notes,
          title: widget.quiz.title,
          subtitle: '${questions.length} questions from $_sourceLabel',
        ),
        if (_trimmed(widget.quiz.sourceWarning) != null) ...[
          const SizedBox(height: 12),
          _InfoPanel(
            icon: Icons.info_outline,
            accent: tokens.warning,
            title: 'Limited source warning',
            subtitle: _trimmed(widget.quiz.sourceWarning)!,
          ),
        ],
        if (_trimmed(widget.quiz.sourceSummary) != null) ...[
          const SizedBox(height: 12),
          _SourcePreview(
            title: 'Source focus',
            body: _trimmed(widget.quiz.sourceSummary)!,
          ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _startQuiz,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Start Quiz'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: tokens.notes,
            foregroundColor: tokens.textInverse,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => Navigator.maybePop(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: tokens.textPrimary,
            side: BorderSide(color: tokens.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text('Back to Studio'),
        ),
      ],
    );
  }

  Widget _buildQuestionView(List<QuizQuestionWithOptions> questions) {
    final tokens = context.nexusTokens;
    final item = questions[_currentIndex];
    final selectedKey = _selectedAnswers[_currentQuestionKey];
    final isCorrect = selectedKey != null && item.isCorrectAnswer(selectedKey);
    final question = item.question;
    final correctOption = item.correctOption;
    final sourceSnippet = _trimmed(question.sourceSnippet);

    return ListView(
      key: ValueKey<String>('quiz-question-$_currentIndex-$_answerRevealed'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        _ProgressHeader(
          current: _currentIndex + 1,
          total: questions.length,
          progress: (_currentIndex + 1) / questions.length,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: _panelDecoration(tokens),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Chip(label: _questionTypeLabel(question.questionType)),
                  _Chip(label: _difficultyLabel(question.difficulty)),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                question.prompt,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 22,
                  height: 1.22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ...item.options.map(
          (option) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _AnswerOption(
              option: option,
              selected: option.optionKey == selectedKey,
              revealed: _answerRevealed,
              onTap: () => _selectAnswer(option.optionKey),
            ),
          ),
        ),
        if (_answerRevealed) ...[
          const SizedBox(height: 4),
          _ExplanationPanel(
            isCorrect: isCorrect,
            explanation: question.explanation,
            correctAnswer: correctOption?.text,
            sourceSnippet: sourceSnippet,
          ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: selectedKey == null
              ? null
              : (_answerRevealed
                    ? () => _moveNext(questions.length)
                    : _revealAnswer),
          icon: Icon(
            _answerRevealed
                ? (_currentIndex >= questions.length - 1
                      ? Icons.flag_outlined
                      : Icons.arrow_forward_rounded)
                : Icons.fact_check_outlined,
          ),
          label: Text(
            _answerRevealed
                ? (_currentIndex >= questions.length - 1
                      ? 'Finish Quiz'
                      : 'Next Question')
                : 'Check Answer',
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: tokens.notes,
            disabledBackgroundColor: tokens.surfaceTint,
            disabledForegroundColor: tokens.textSecondary,
            foregroundColor: tokens.textInverse,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultView(List<QuizQuestionWithOptions> questions) {
    final tokens = context.nexusTokens;
    final score = _score(questions);
    return ListView(
      key: const ValueKey<String>('quiz-result'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        _InfoPanel(
          icon: Icons.workspace_premium_outlined,
          accent: score == questions.length ? tokens.success : tokens.notes,
          title: 'Quiz complete',
          subtitle: 'Score: $score / ${questions.length}',
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _panelDecoration(tokens),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Question review',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < questions.length; i++)
                Builder(
                  builder: (context) {
                    final item = questions[i];
                    final selectedKey = _selectedAnswers['q$i'];
                    final selectedOption = _optionForKey(item, selectedKey);
                    return _ResultRow(
                      number: i + 1,
                      prompt: item.question.prompt,
                      isCorrect: item.isCorrectAnswer(selectedKey ?? ''),
                      selectedAnswer: selectedOption?.text,
                      correctAnswer: item.correctOption?.text,
                      explanation: item.question.explanation,
                      sourceSnippet: _trimmed(item.question.sourceSnippet),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _startQuiz,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Retry'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            backgroundColor: tokens.notes,
            foregroundColor: tokens.textInverse,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => Navigator.maybePop(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: tokens.textPrimary,
            side: BorderSide(color: tokens.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text('Close'),
        ),
      ],
    );
  }

  String get _sourceLabel {
    switch (widget.quiz.sourceMode) {
      case 'pdf_note':
      case 'pdf_and_note':
        return 'PDF and note focus';
      case 'pdf_note_map':
        return 'PDF, note, and map context';
      case 'pdf_map':
        return 'PDF and map context';
      case 'note_map':
        return 'note and map context';
      case 'pdf':
        return 'PDF source';
      case 'note':
        return 'note content';
      default:
        return 'saved source material';
    }
  }

  static QuizOptionModel? _optionForKey(
    QuizQuestionWithOptions item,
    String? optionKey,
  ) {
    if (optionKey == null) {
      return null;
    }
    for (final option in item.options) {
      if (option.optionKey == optionKey) {
        return option;
      }
    }
    return null;
  }

  static String _questionTypeLabel(String value) {
    switch (value) {
      case 'true_false':
        return 'True / False';
      case 'multiple_choice':
        return 'MCQ';
      default:
        return 'Question';
    }
  }

  static String _difficultyLabel(String value) {
    return value
        .split('_')
        .where((part) => part.trim().isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }

  static String? _trimmed(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static BoxDecoration _panelDecoration(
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
}

class _QuizTopBar extends StatelessWidget {
  const _QuizTopBar({
    required this.title,
    required this.onShowGenerationDetails,
  });

  final String title;
  final VoidCallback onShowGenerationDetails;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded),
            color: tokens.textPrimary,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Generation details',
            onPressed: onShowGenerationDetails,
            icon: const Icon(Icons.info_outline_rounded),
            color: tokens.textPrimary,
          ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _QuizScreenState._panelDecoration(
        tokens,
        color: tokens.surfaceStrong,
        borderColor: accent.withValues(alpha: 0.28),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 14,
                    height: 1.42,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SourcePreview extends StatelessWidget {
  const _SourcePreview({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _QuizScreenState._panelDecoration(
        tokens,
        color: tokens.surface,
        borderColor: tokens.border,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.article_outlined,
                size: 17,
                color: tokens.notes,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: TextStyle(
              color: tokens.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({
    required this.current,
    required this.total,
    required this.progress,
  });

  final int current;
  final int total;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Question $current of $total',
              style: TextStyle(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              '${(progress * 100).round()}%',
              style: TextStyle(
                color: tokens.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: tokens.surfaceTint,
            valueColor: AlwaysStoppedAnimation<Color>(tokens.notes),
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.notesSoft,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: tokens.notes.withValues(alpha: 0.26),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _AnswerOption extends StatelessWidget {
  const _AnswerOption({
    required this.option,
    required this.selected,
    required this.revealed,
    required this.onTap,
  });

  final QuizOptionModel option;
  final bool selected;
  final bool revealed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final isCorrect = revealed && option.isCorrect;
    final isWrong = revealed && selected && !option.isCorrect;
    final borderColor = isCorrect
        ? tokens.success
        : (isWrong
              ? tokens.danger
              : (selected ? tokens.notes : tokens.border));
    final indicatorColor = isCorrect
        ? tokens.success
        : (isWrong
              ? tokens.danger
              : (selected ? tokens.notes : tokens.borderStrong));

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: _QuizScreenState._panelDecoration(
          tokens,
          color: selected
              ? tokens.surfaceStrong
              : tokens.surface,
          borderColor: borderColor.withValues(alpha: 0.72),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: indicatorColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: indicatorColor),
              ),
              child: Text(
                option.optionKey.toUpperCase(),
                style: TextStyle(
                  color: indicatorColor,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                option.text,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 15,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (isCorrect)
              Icon(
                Icons.check_circle_outline,
                color: tokens.success,
              )
            else if (isWrong)
              Icon(
                Icons.cancel_outlined,
                color: tokens.danger,
              ),
          ],
        ),
      ),
    );
  }
}

class _ExplanationPanel extends StatelessWidget {
  const _ExplanationPanel({
    required this.isCorrect,
    required this.explanation,
    required this.correctAnswer,
    required this.sourceSnippet,
  });

  final bool isCorrect;
  final String explanation;
  final String? correctAnswer;
  final String? sourceSnippet;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final accent = isCorrect
        ? tokens.success
        : tokens.danger;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _QuizScreenState._panelDecoration(
        tokens,
        color: tokens.surfaceStrong,
        borderColor: accent.withValues(alpha: 0.34),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCorrect ? Icons.check_circle_outline : Icons.cancel_outlined,
                color: accent,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isCorrect ? 'Correct' : 'Not quite',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          if (!isCorrect && correctAnswer != null) ...[
            const SizedBox(height: 10),
            Text(
              'Correct answer: $correctAnswer',
              style: TextStyle(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            explanation,
            style: TextStyle(
              color: tokens.textSecondary,
              height: 1.45,
            ),
          ),
          if (sourceSnippet != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: tokens.surfaceTint,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Source evidence',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    sourceSnippet!,
                    style: TextStyle(
                      color: tokens.textSecondary,
                      height: 1.42,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.number,
    required this.prompt,
    required this.isCorrect,
    required this.selectedAnswer,
    required this.correctAnswer,
    required this.explanation,
    required this.sourceSnippet,
  });

  final int number;
  final String prompt;
  final bool isCorrect;
  final String? selectedAnswer;
  final String? correctAnswer;
  final String explanation;
  final String? sourceSnippet;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final accent = isCorrect
        ? tokens.success
        : tokens.danger;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: _QuizScreenState._panelDecoration(
        tokens,
        color: tokens.surfaceStrong,
        borderColor: accent.withValues(alpha: 0.28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$number',
                  style: TextStyle(color: accent, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  prompt,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    height: 1.35,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(
                isCorrect ? Icons.check_circle_outline : Icons.cancel_outlined,
                color: accent,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _ResultDetail(
            label: 'Selected',
            value: selectedAnswer ?? 'No answer',
          ),
          if (!isCorrect && correctAnswer != null)
            _ResultDetail(label: 'Correct', value: correctAnswer!),
          _ResultDetail(label: 'Why', value: explanation),
          if (sourceSnippet != null)
            _ResultDetail(label: 'Evidence', value: sourceSnippet!),
        ],
      ),
    );
  }
}

class _ResultDetail extends StatelessWidget {
  const _ResultDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: RichText(
        text: TextSpan(
          style: TextStyle(
            color: tokens.textSecondary,
            height: 1.38,
            fontSize: 13,
          ),
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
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
                color: tokens.notes,
              )
            else
              Icon(icon, color: tokens.notes, size: 36),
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
