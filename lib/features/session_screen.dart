import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/html_text.dart';
import '../design_system/widgets.dart';

/// جلسة أسئلة سؤالًا بسؤال: دراسة درس (study) أو أخطائي (wrong)
/// أو مفضلتي (favorites)، مع استئناف من حيث توقف الطالب.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({
    super.key,
    required this.branchId,
    required this.categoryId,
    this.mode = 'study',
  });

  final String branchId;
  final int categoryId;

  /// study | wrong | favorites
  final String mode;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  Branch get _branch => Branch.fromId(widget.branchId);
  String get _sessionKey =>
      'session:${widget.branchId}:${widget.categoryId}:${widget.mode}';

  bool _loading = true;
  bool _failed = false;
  bool _finished = false;
  String _title = 'جلسة دراسة';
  List<QuestionItem> _questions = const [];
  Map<int, Passage> _passages = const {};
  int _index = 0;
  final Map<String, int> _answers = {};
  final Set<String> _revealed = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(selectedBranchProvider) != _branch) {
        ref.read(selectedBranchProvider.notifier).state = _branch;
      }
    });
    _load();
  }

  Future<void> _load({bool fresh = false}) async {
    setState(() {
      _loading = true;
      _failed = false;
      _finished = false;
    });
    try {
      final store = ref.read(userStoreProvider);
      late final List<QuestionItem> questions;
      var passages = const <int, Passage>{};
      var title = 'جلسة دراسة';

      switch (widget.mode) {
        case 'wrong':
          questions = await store.wrongQuestions(_branch);
          title = 'أخطائي';
        case 'favorites':
          questions = await store.favorites(_branch);
          title = 'مفضلتي';
        default:
          final data = await ref.read(branchDataProvider(_branch).future);
          final node = data.findCategory(widget.categoryId);
          title = node?.name ?? 'جلسة دراسة';
          questions = node == null ? const [] : data.questionsUnder(node);
          passages = data.passages;
      }

      var index = 0;
      final answers = <String, int>{};
      final revealed = <String>{};
      if (!fresh && questions.isNotEmpty) {
        final saved = await store.getSession(_sessionKey);
        if (saved != null) {
          index = ((saved['index'] as num?)?.toInt() ?? 0)
              .clamp(0, questions.length - 1);
          final savedAnswers = saved['answers'];
          if (savedAnswers is Map) {
            for (final entry in savedAnswers.entries) {
              final value = (entry.value as num?)?.toInt();
              if (value != null) answers['${entry.key}'] = value;
            }
          }
          final savedRevealed = saved['revealed'];
          if (savedRevealed is List) {
            revealed.addAll(savedRevealed.map((e) => '$e'));
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _questions = questions;
        _passages = passages;
        _title = title;
        _index = index;
        _answers
          ..clear()
          ..addAll(answers);
        _revealed
          ..clear()
          ..addAll(revealed);
        _loading = false;
      });
      if (questions.isNotEmpty) unawaited(_savePosition());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _savePosition() async {
    try {
      final store = ref.read(userStoreProvider);
      await store.setSession(_sessionKey, {
        'index': _index,
        'total': _questions.length,
        'answers': _answers,
        'revealed': _revealed.toList(),
        'updatedAt': DateTime.now().toIso8601String(),
      });
      await store.setSession('last_session', {
        'branch': widget.branchId,
        'categoryId': widget.categoryId,
        'mode': widget.mode,
        'title': _title,
        'index': _index,
        'total': _questions.length,
        'updatedAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {
      // الاستئناف رفاهية؛ فشله لا يوقف الجلسة.
    }
  }

  void _select(QuestionItem question, AnswerItem answer) {
    if (_answers.containsKey(question.key)) return;
    setState(() => _answers[question.key] = answer.id);
    if (widget.mode == 'study') {
      unawaited(
        ref
            .read(userStoreProvider)
            .recordAnswer(question, correct: answer.correct)
            .catchError((_) {}),
      );
    }
    unawaited(_savePosition());
  }

  void _reveal(QuestionItem question) {
    setState(() => _revealed.add(question.key));
    unawaited(_savePosition());
  }

  void _goTo(int index) {
    setState(() => _index = index.clamp(0, _questions.length - 1));
    unawaited(_savePosition());
  }

  Future<void> _finish() async {
    setState(() => _finished = true);
    try {
      final store = ref.read(userStoreProvider);
      await store.clearSession(_sessionKey);
      await store.clearSession('last_session');
    } catch (_) {}
    ref.invalidate(statsProvider(_branch));
  }

  Future<void> _restart() async {
    try {
      await ref.read(userStoreProvider).clearSession(_sessionKey);
    } catch (_) {}
    await _load(fresh: true);
  }

  ({int correct, int wrong, int answered}) get _score {
    var correct = 0;
    var answered = 0;
    for (final question in _questions) {
      final selectedId = _answers[question.key];
      if (selectedId == null) continue;
      answered++;
      if (question.correctAnswer?.id == selectedId) correct++;
    }
    return (correct: correct, wrong: answered - correct, answered: answered);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          IconButton(
            tooltip: 'الرئيسية',
            icon: const Icon(Icons.home_outlined),
            onPressed: () => context.go('/home'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: SizedBox.expand(child: _body(context)),
        ),
      ),
      bottomNavigationBar: _bottomBar(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SizedBox(height: 420, child: LoadingSkeleton()),
      );
    }
    if (_failed) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: ErrorState(
          message: 'تعذّر تحميل أسئلة هذه الجلسة.',
          onRetry: () => _load(),
        ),
      );
    }
    if (_questions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: switch (widget.mode) {
          'wrong' => EmptyState(
              icon: Icons.celebration_outlined,
              title: 'لا أخطاء مسجلة',
              message: 'أحسنت! كل ما أجبت عنه حتى الآن صحيح، '
                  'أو لم تبدأ الدراسة بعد.',
              actionLabel: 'إلى المواد',
              onAction: () => context.go('/subjects'),
            ),
          'favorites' => EmptyState(
              icon: Icons.favorite_outline,
              title: 'مفضلتك فارغة',
              message: 'اضغط قلب أي سؤال أثناء الدراسة ليظهر هنا.',
              actionLabel: 'إلى المواد',
              onAction: () => context.go('/subjects'),
            ),
          _ => EmptyState(
              icon: Icons.inbox_outlined,
              title: 'لا أسئلة في هذا الدرس',
              message: 'هذا القسم لا يحمل أسئلة على جهازك حاليًا.',
              actionLabel: 'رجوع للمواد',
              onAction: () => context.go('/subjects'),
            ),
        },
      );
    }
    if (_finished) return _summary(context);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final question = _questions[_index];
    final score = _score;

    return ListView(
      key: ValueKey(question.key),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'سؤال ${_index + 1} من ${_questions.length}',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 8),
            Chip(
              avatar: Icon(Icons.check_circle_outline,
                  size: 18, color: scheme.primary),
              label: Text('صح ${score.correct}'),
            ),
            const SizedBox(width: 8),
            Chip(
              avatar:
                  Icon(Icons.cancel_outlined, size: 18, color: scheme.error),
              label: Text('خطأ ${score.wrong}'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: (_index + 1) / _questions.length,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          child: _QuestionView(
            question: question,
            passage: question.passageId == null
                ? null
                : _passages[question.passageId],
            selectedAnswerId: _answers[question.key],
            revealed: _revealed.contains(question.key),
            onSelect: (answer) => _select(question, answer),
            onReveal: () => _reveal(question),
          ),
        ),
      ],
    );
  }

  Widget? _bottomBar(BuildContext context) {
    if (_loading || _failed || _questions.isEmpty || _finished) return null;
    final isLast = _index >= _questions.length - 1;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _index == 0 ? null : () => _goTo(_index - 1),
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('السابق'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ProButton(
                    label: isLast ? 'إنهاء وعرض الملخص' : 'التالي',
                    onPressed: isLast
                        ? () => unawaited(_finish())
                        : () => _goTo(_index + 1),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final score = _score;
    final total = _questions.length;
    final unanswered = total - score.answered;
    final accuracy = score.answered == 0 ? 0.0 : score.correct / score.answered;
    final revealedCount =
        _questions.where((q) => _revealed.contains(q.key)).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
      children: [
        FadeSlideIn(
          child: ProCard(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    'انتهت الجلسة',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _title,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 20),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      ProgressRing(value: accuracy),
                      Text(
                        '${(accuracy * 100).round()}٪',
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'نسبة الصواب مما أجبت عنه',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      StatChip(
                          icon: Icons.check_circle_outline,
                          label: 'صح',
                          value: '${score.correct}'),
                      StatChip(
                          icon: Icons.cancel_outlined,
                          label: 'خطأ',
                          value: '${score.wrong}'),
                      StatChip(
                          icon: Icons.help_outline,
                          label: 'بلا جواب',
                          value: '$unanswered'),
                      if (revealedCount > 0)
                        StatChip(
                            icon: Icons.visibility_outlined,
                            label: 'إجابات مكشوفة',
                            value: '$revealedCount'),
                      StatChip(
                          icon: Icons.format_list_numbered_outlined,
                          label: 'المجموع',
                          value: '$total'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ProButton(
          label: 'إعادة الجلسة',
          icon: Icons.refresh,
          onPressed: () => unawaited(_restart()),
        ),
        if (widget.mode == 'study' && score.wrong > 0) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () =>
                context.push('/session/${widget.branchId}/0/wrong'),
            icon: const Icon(Icons.error_outline),
            label: const Text('راجع أخطاءك الآن'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/home'),
          icon: const Icon(Icons.arrow_back),
          label: const Text('رجوع'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
        ),
      ],
    );
  }
}

/// عرض سؤال واحد تفاعليًا — تشاركه الجلسة وشاشة تفاصيل السؤال.
class _QuestionView extends StatelessWidget {
  const _QuestionView({
    required this.question,
    required this.selectedAnswerId,
    required this.revealed,
    required this.onSelect,
    required this.onReveal,
    this.passage,
  });

  final QuestionItem question;
  final Passage? passage;
  final int? selectedAnswerId;
  final bool revealed;
  final ValueChanged<AnswerItem> onSelect;
  final VoidCallback onReveal;

  static const _letters = ['أ', 'ب', 'ج', 'د', 'هـ', 'و', 'ز', 'ح'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final answered = selectedAnswerId != null;
    final selectedCorrect =
        answered && question.correctAnswer?.id == selectedAnswerId;
    final explanation = question.explanationHtml.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // المسار وشارات الدورة/السنة ونمط السؤال
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: const Icon(Icons.menu_book_outlined, size: 18),
              label: Text(
                question.path.isEmpty
                    ? question.subjectName
                    : question.path.join(' › '),
              ),
            ),
            for (final session in question.examSessions)
              Chip(
                avatar: const Icon(Icons.event_outlined, size: 18),
                label: Text(session),
                backgroundColor: scheme.tertiaryContainer,
              ),
            if (question.style == QuestionStyle.chooseIncorrect)
              Chip(
                avatar: const Icon(Icons.warning_amber_outlined, size: 18),
                label: const Text('اختر العبارة الخاطئة'),
                backgroundColor: scheme.errorContainer,
              )
            else if (question.style == QuestionStyle.chooseCorrect)
              const Chip(
                avatar: Icon(Icons.task_alt_outlined, size: 18),
                label: Text('اختر الإجابة الصحيحة'),
              ),
          ],
        ),
        const SizedBox(height: 14),

        if (passage != null) ...[
          ProCard(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              title: Text(
                passage!.title.isEmpty ? 'النص المرافق' : passage!.title,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                for (final paragraph in passage!.paragraphs) ...[
                  HtmlText(html: paragraph, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 8),
                ],
                for (final entry in passage!.glossary.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${entry.key}: ${entry.value}',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // نص السؤال
        ProCard(
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: HtmlText(
              html: question.titleHtml,
              style: theme.textTheme.titleMedium
                  ?.copyWith(height: 1.7, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // الخيارات أو زر الكشف
        if (question.isReveal) ...[
          if (!revealed)
            ProButton(
              label: 'إظهار الإجابة',
              icon: Icons.visibility_outlined,
              onPressed: onReveal,
            )
          else
            ProCard(
              padding: EdgeInsets.zero,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lightbulb_outline,
                            color: scheme.onSecondaryContainer),
                        const SizedBox(width: 8),
                        Text(
                          'الإجابة والشرح',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    HtmlText(
                      html: explanation.isNotEmpty
                          ? explanation
                          : (question.answers.isEmpty
                              ? ''
                              : question.answers.first.titleHtml),
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.7),
                    ),
                  ],
                ),
              ),
            ),
        ] else ...[
          for (var i = 0; i < question.answers.length; i++) ...[
            _optionTile(context, question.answers[i], i),
            const SizedBox(height: 10),
          ],
          if (answered) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: selectedCorrect
                    ? scheme.primaryContainer
                    : scheme.errorContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    selectedCorrect
                        ? Icons.check_circle
                        : Icons.cancel_outlined,
                    color: selectedCorrect
                        ? scheme.onPrimaryContainer
                        : scheme.onErrorContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      selectedCorrect
                          ? 'أحسنت، إجابة صحيحة.'
                          : 'إجابة غير صحيحة. الصواب: '
                              '${plainText(question.correctAnswer?.titleHtml ?? '')}',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: selectedCorrect
                            ? scheme.onPrimaryContainer
                            : scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (explanation.isNotEmpty) ...[
              const SizedBox(height: 12),
              ProCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  key: ValueKey('exp-${question.key}'),
                  initiallyExpanded: true,
                  title: Text(
                    'الشرح',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    HtmlText(
                      html: explanation,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.7),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],

        const SizedBox(height: 16),
        _QuestionActions(question: question),
      ],
    );
  }

  Widget _optionTile(BuildContext context, AnswerItem answer, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final answered = selectedAnswerId != null;
    final isSelected = selectedAnswerId == answer.id;
    final showCorrect = answered && answer.correct;
    final showWrong = answered && isSelected && !answer.correct;

    final background = showCorrect
        ? scheme.primaryContainer
        : showWrong
            ? scheme.errorContainer
            : null;
    final borderColor = showCorrect
        ? scheme.primary
        : showWrong
            ? scheme.error
            : scheme.outlineVariant;
    final foreground = showCorrect
        ? scheme.onPrimaryContainer
        : showWrong
            ? scheme.onErrorContainer
            : scheme.onSurface;

    return ProCard(
      padding: EdgeInsets.zero,
      onTap: answered ? null : () => onSelect(answer),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: borderColor,
              width: answered && (showCorrect || showWrong) ? 2 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: showCorrect
                    ? scheme.primary
                    : showWrong
                        ? scheme.error
                        : scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Text(
                index < _letters.length ? _letters[index] : '${index + 1}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: showCorrect
                      ? scheme.onPrimary
                      : showWrong
                          ? scheme.onError
                          : scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: HtmlText(
                  html: answer.titleHtml,
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(height: 1.6, color: foreground),
                ),
              ),
            ),
            if (showCorrect)
              Icon(Icons.check_circle, color: scheme.primary)
            else if (showWrong)
              Icon(Icons.cancel, color: scheme.error),
          ],
        ),
      ),
    );
  }
}

/// أزرار السؤال: مفضلة، ملاحظة، حفظ كنقطة ذهبية.
class _QuestionActions extends ConsumerStatefulWidget {
  const _QuestionActions({required this.question});

  final QuestionItem question;

  @override
  ConsumerState<_QuestionActions> createState() => _QuestionActionsState();
}

class _QuestionActionsState extends ConsumerState<_QuestionActions> {
  bool _favorite = false;
  bool _hasNote = false;
  bool _goldenSaved = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_QuestionActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question.key != widget.question.key) {
      _favorite = false;
      _hasNote = false;
      _goldenSaved = false;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final store = ref.read(userStoreProvider);
      final favorite = await store.isFavorite(widget.question.key);
      final note = await store.noteFor(widget.question.key);
      if (!mounted) return;
      setState(() {
        _favorite = favorite;
        _hasNote = note != null && note.trim().isNotEmpty;
      });
    } catch (_) {}
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleFavorite() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final store = ref.read(userStoreProvider);
      await store.toggleFavorite(widget.question);
      final favorite = await store.isFavorite(widget.question.key);
      if (!mounted) return;
      setState(() => _favorite = favorite);
      ref.invalidate(statsProvider(widget.question.branch));
      _snack(favorite ? 'أُضيف إلى مفضلتك.' : 'أُزيل من مفضلتك.');
    } catch (_) {
      _snack('تعذّر تحديث المفضلة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editNote() async {
    String existing = '';
    try {
      existing =
          await ref.read(userStoreProvider).noteFor(widget.question.key) ?? '';
    } catch (_) {}
    if (!mounted) return;

    final controller = TextEditingController(text: existing);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ملاحظتي على هذا السؤال'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'اكتب ما تريد تذكّره عن هذا السؤال…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          if (existing.trim().isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(''),
              child: const Text('حذف الملاحظة'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;

    try {
      await ref
          .read(userStoreProvider)
          .saveNote(widget.question, result.trim());
      if (!mounted) return;
      setState(() => _hasNote = result.trim().isNotEmpty);
      ref.invalidate(statsProvider(widget.question.branch));
      _snack(result.trim().isEmpty ? 'حُذفت ملاحظتك.' : 'حُفظت ملاحظتك.');
    } catch (_) {
      _snack('تعذّر حفظ الملاحظة.');
    }
  }

  Future<void> _saveGolden() async {
    if (_busy || _goldenSaved) return;
    setState(() => _busy = true);
    try {
      final question = widget.question;
      final explanationText = plainText(question.explanationHtml).trim();
      final titleText = plainText(question.titleHtml).trim();
      await ref.read(userStoreProvider).saveGolden(
            GoldenCard(
              questionKey: question.key,
              branch: question.branch,
              subjectName: question.subjectName,
              lessonName: question.lessonName,
              title: titleText.length > 140
                  ? '${titleText.substring(0, 140)}…'
                  : titleText,
              body: explanationText.isNotEmpty ? explanationText : titleText,
              createdAt: DateTime.now(),
            ),
          );
      if (!mounted) return;
      setState(() => _goldenSaved = true);
      _snack('حُفظت كنقطة ذهبية في مكتبتك.');
    } catch (_) {
      _snack('تعذّر حفظ النقطة الذهبية.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _toggleFavorite,
          icon: Icon(
            _favorite ? Icons.favorite : Icons.favorite_outline,
            color: _favorite ? scheme.error : null,
          ),
          label: Text(_favorite ? 'في مفضلتي' : 'أضف للمفضلة'),
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _editNote,
          icon: Icon(
            _hasNote ? Icons.sticky_note_2 : Icons.sticky_note_2_outlined,
          ),
          label: Text(_hasNote ? 'ملاحظتي' : 'أضف ملاحظة'),
        ),
        OutlinedButton.icon(
          onPressed: _busy || _goldenSaved ? null : _saveGolden,
          icon: Icon(
            _goldenSaved ? Icons.star : Icons.star_outline,
            color: _goldenSaved ? scheme.tertiary : null,
          ),
          label: Text(_goldenSaved ? 'نقطة ذهبية محفوظة' : 'احفظ كنقطة ذهبية'),
        ),
      ],
    );
  }
}

/// تفاصيل سؤال واحد (من البحث أو المفضلة أو الأخطاء): عرض تفاعلي
/// بنفس تجربة الجلسة، مع زر فتح جلسة درسه كاملة.
class QuestionDetailScreen extends ConsumerStatefulWidget {
  const QuestionDetailScreen({
    super.key,
    required this.branchId,
    required this.categoryId,
    required this.questionId,
  });

  final String branchId;
  final int categoryId;
  final int questionId;

  @override
  ConsumerState<QuestionDetailScreen> createState() =>
      _QuestionDetailScreenState();
}

class _QuestionDetailScreenState extends ConsumerState<QuestionDetailScreen> {
  bool _loading = true;
  bool _failed = false;
  QuestionItem? _question;
  Passage? _passage;
  int? _selectedAnswerId;
  bool _revealed = false;

  Branch get _branch => Branch.fromId(widget.branchId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await ref.read(branchDataProvider(_branch).future);
      QuestionItem? found;
      for (final q in data.questionsByCategory[widget.categoryId] ?? const []) {
        if (q.questionId == widget.questionId) {
          found = q;
          break;
        }
      }
      if (found == null) {
        for (final q in data.allQuestions) {
          if (q.questionId == widget.questionId &&
              q.categoryId == widget.categoryId) {
            found = q;
            break;
          }
        }
      }
      if (found == null) {
        for (final q in data.allQuestions) {
          if (q.questionId == widget.questionId) {
            found = q;
            break;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _question = found;
        _passage =
            found?.passageId == null ? null : data.passages[found!.passageId];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _select(AnswerItem answer) {
    final question = _question;
    if (question == null || _selectedAnswerId != null) return;
    setState(() => _selectedAnswerId = answer.id);
    unawaited(
      ref
          .read(userStoreProvider)
          .recordAnswer(question, correct: answer.correct)
          .catchError((_) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final question = _question;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل السؤال'),
        actions: [
          IconButton(
            tooltip: 'الرئيسية',
            icon: const Icon(Icons.home_outlined),
            onPressed: () => context.go('/home'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: SizedBox.expand(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: SizedBox(height: 420, child: LoadingSkeleton()),
                  )
                : _failed
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: ErrorState(
                          message: 'تعذّر تحميل هذا السؤال.',
                          onRetry: _load,
                        ),
                      )
                    : question == null
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: EmptyState(
                              icon: Icons.search_off_outlined,
                              title: 'لم نجد هذا السؤال',
                              message:
                                  'ربما تغيّرت البيانات على جهازك منذ حفظه.',
                              actionLabel: 'إلى المواد',
                              onAction: () => context.go('/subjects'),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                            children: [
                              FadeSlideIn(
                                child: _QuestionView(
                                  question: question,
                                  passage: _passage,
                                  selectedAnswerId: _selectedAnswerId,
                                  revealed: _revealed,
                                  onSelect: _select,
                                  onReveal: () =>
                                      setState(() => _revealed = true),
                                ),
                              ),
                              const SizedBox(height: 20),
                              ProButton(
                                label: 'افتح جلسة دراسة هذا الدرس',
                                icon: Icons.play_arrow,
                                onPressed: () => context.push(
                                  '/session/${widget.branchId}/${question.categoryId}/study',
                                ),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () => context.push(
                                  '/tree/${widget.branchId}/${question.categoryId}',
                                ),
                                icon: const Icon(Icons.account_tree_outlined),
                                label: const Text('عرض الدرس في الشجرة'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(52),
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
