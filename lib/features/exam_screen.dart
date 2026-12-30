import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/html_text.dart';
import '../design_system/theme.dart';
import '../design_system/widgets.dart';

enum _Phase { setup, running, finished }

String _fmtClock(int totalSeconds) {
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  final m = s ~/ 60;
  final r = s % 60;
  return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
}

String _fmtDuration(int totalSeconds) {
  if (totalSeconds < 60) return '$totalSeconds ثانية';
  final m = totalSeconds ~/ 60;
  final r = totalSeconds % 60;
  return r == 0 ? '$m دقيقة' : '$m دقيقة و$r ثانية';
}

String _fmtDateTime(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} — ${two(d.hour)}:${two(d.minute)}';
}

/// شاشة امتحان لدرس/وحدة/مادة: إعداد، أخذ بمؤقت حقيقي، نتيجة ومراجعة.
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({super.key, required this.branchId, required this.categoryId});

  final String branchId;
  final int categoryId;

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> {
  _Phase _phase = _Phase.setup;

  // إعدادات
  int? _selectedCount;
  int _secondsPerQuestion = 60;
  bool _shuffle = true;

  // جلسة جارية
  List<QuestionItem> _questions = const [];
  Map<String, List<AnswerItem>> _displayAnswers = const {};
  final Map<String, int> _answers = {};
  final Set<String> _flagged = {};
  int _current = 0;
  DateTime? _startedAt;
  DateTime? _deadline;
  int _allottedSeconds = 0;
  int _remainingSeconds = 0;
  Timer? _timer;
  bool _finishing = false;

  // نتيجة
  ExamAttempt? _result;
  String? _saveError;

  Branch get _branch => Branch.fromId(widget.branchId);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ---------- بدء وإنهاء ----------

  void _start(List<QuestionItem> pool, int count, String title) {
    final rnd = math.Random();
    final picked = List<QuestionItem>.of(pool);
    if (_shuffle) picked.shuffle(rnd);
    final chosen = picked.take(count).toList(growable: false);

    final display = <String, List<AnswerItem>>{};
    for (final q in chosen) {
      final ans = List<AnswerItem>.of(q.answers);
      if (_shuffle) ans.shuffle(rnd);
      display[q.key] = ans;
    }

    _timer?.cancel();
    final now = DateTime.now();
    setState(() {
      _questions = chosen;
      _displayAnswers = display;
      _answers.clear();
      _flagged.clear();
      _current = 0;
      _startedAt = now;
      _allottedSeconds = count * _secondsPerQuestion;
      _deadline = now.add(Duration(seconds: _allottedSeconds));
      _remainingSeconds = _allottedSeconds;
      _result = null;
      _saveError = null;
      _finishing = false;
      _phase = _Phase.running;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _phase != _Phase.running || _deadline == null) return;
      final left = _deadline!.difference(DateTime.now()).inSeconds;
      if (left <= 0) {
        setState(() => _remainingSeconds = 0);
        _finish(title, auto: true);
      } else if (left != _remainingSeconds) {
        setState(() => _remainingSeconds = left);
      }
    });
  }

  Future<void> _finish(String title, {bool auto = false}) async {
    if (_finishing || _phase != _Phase.running) return;
    _finishing = true;
    _timer?.cancel();

    final finishedAt = DateTime.now();
    final startedAt = _startedAt ?? finishedAt;
    var duration = finishedAt.difference(startedAt).inSeconds;
    if (duration < 0) duration = 0;
    if (_allottedSeconds > 0 && duration > _allottedSeconds) {
      duration = _allottedSeconds;
    }

    var correct = 0;
    final answersSnapshot = <String, int>{};
    for (final q in _questions) {
      final chosenId = _answers[q.key];
      answersSnapshot[q.key] = chosenId ?? -1;
      if (chosenId != null &&
          q.answers.any((a) => a.id == chosenId && a.correct)) {
        correct++;
      }
    }

    var attempt = ExamAttempt(
      branch: _branch,
      categoryId: widget.categoryId,
      title: title,
      total: _questions.length,
      correct: correct,
      startedAt: startedAt,
      finishedAt: finishedAt,
      durationSeconds: duration,
      answers: answersSnapshot,
    );

    String? saveError;
    try {
      final store = ref.read(userStoreProvider);
      final id = await store.saveAttempt(attempt);
      attempt = ExamAttempt(
        id: id,
        branch: attempt.branch,
        categoryId: attempt.categoryId,
        title: attempt.title,
        total: attempt.total,
        correct: attempt.correct,
        startedAt: attempt.startedAt,
        finishedAt: attempt.finishedAt,
        durationSeconds: attempt.durationSeconds,
        answers: attempt.answers,
      );
      // تسجيل الإجابات الفعلية فقط؛ بلا جواب لا يُحتسب محاولة إجابة.
      for (final q in _questions) {
        final chosenId = _answers[q.key];
        if (chosenId == null) continue;
        final isCorrect =
            q.answers.any((a) => a.id == chosenId && a.correct);
        await store.recordAnswer(q, correct: isCorrect);
      }
      if (mounted) ref.invalidate(statsProvider(_branch));
    } catch (e) {
      saveError = 'تعذّر حفظ المحاولة على الجهاز: $e';
    }

    if (!mounted) return;
    setState(() {
      _result = attempt;
      _saveError = saveError;
      _phase = _Phase.finished;
      _finishing = false;
    });
    if (auto) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('انتهى الوقت، وسُلّم الامتحان تلقائيًا.')),
      );
    }
  }

  Future<void> _confirmFinish(String title) async {
    final answered = _answers.length;
    final unanswered = _questions.length - answered;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إنهاء الامتحان؟'),
        content: Text(
          'أجبت عن $answered من ${_questions.length} سؤالًا.'
          '${unanswered > 0 ? '\nيبقى $unanswered سؤالًا بلا جواب وسيُحتسب غير صحيح.' : ''}'
          '${_flagged.isNotEmpty ? '\nلديك ${_flagged.length} سؤالًا معلّمًا للمراجعة اللاحقة.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('متابعة الامتحان'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('إنهاء وتسليم'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _finish(title);
  }

  Future<bool> _confirmExit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مغادرة الامتحان؟'),
        content: const Text(
          'الامتحان جارٍ ولم يُسلَّم بعد. المغادرة الآن تلغي هذه المحاولة ولا تُحفظ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('البقاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('مغادرة وإلغاء'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _resetToSetup() {
    _timer?.cancel();
    setState(() {
      _phase = _Phase.setup;
      _questions = const [];
      _displayAnswers = const {};
      _answers.clear();
      _flagged.clear();
      _current = 0;
      _result = null;
      _saveError = null;
    });
  }

  // ---------- البناء ----------

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(branchDataProvider(_branch));

    return PopScope(
      canPop: _phase != _Phase.running,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final router = GoRouter.of(context);
        if (await _confirmExit() && mounted) {
          if (router.canPop()) {
            router.pop();
          } else {
            router.go('/home');
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(switch (_phase) {
            _Phase.setup => 'امتحان',
            _Phase.running => 'الامتحان جارٍ',
            _Phase.finished => 'نتيجة الامتحان',
          }),
          actions: [
            if (_phase == _Phase.running)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: _TimerChip(seconds: _remainingSeconds),
              ),
          ],
        ),
        body: dataAsync.when(
          loading: () => const _LoadingBody(label: 'جارٍ تحميل أسئلة الامتحان…'),
          error: (e, _) => _ErrorBody(
            message: 'تعذّر تحميل محتوى الفرع.\n$e',
            onRetry: () => ref.invalidate(branchDataProvider(_branch)),
          ),
          data: (data) => _buildWithData(context, data),
        ),
      ),
    );
  }

  Widget _buildWithData(BuildContext context, BranchData data) {
    final node = data.findCategory(widget.categoryId);
    if (node == null) {
      return _EmptyBody(
        icon: Icons.search_off,
        title: 'هذا القسم غير موجود',
        message: 'لم نعثر على القسم المطلوب في محتوى ${_branch.title}. '
            'ربما تغيّر المحتوى منذ إنشاء الرابط.',
        actionLabel: 'العودة للرئيسية',
        onAction: () => context.go('/home'),
      );
    }

    final all = data.questionsUnder(node);
    // أسئلة «كشف الإجابة» لا تُصحَّح آليًا فلا تدخل الامتحان.
    final pool = all.where((q) => !q.isReveal && q.correctAnswer != null).toList();
    final excluded = all.length - pool.length;

    if (pool.isEmpty) {
      return _EmptyBody(
        icon: Icons.quiz_outlined,
        title: 'لا أسئلة قابلة للامتحان هنا',
        message: all.isEmpty
            ? 'لا توجد أسئلة في «${node.name}» بعد.'
            : 'كل أسئلة «${node.name}» من نمط كشف الإجابة، وهي للدراسة لا للامتحان المصحَّح آليًا.',
        actionLabel: 'العودة للرئيسية',
        onAction: () => context.go('/home'),
      );
    }

    return switch (_phase) {
      _Phase.setup => _buildSetup(context, node, pool, excluded),
      _Phase.running => _buildRunning(context, node),
      _Phase.finished => _buildFinished(context, node, pool),
    };
  }

  Widget _buildSetup(
    BuildContext context,
    CategoryNode node,
    List<QuestionItem> pool,
    int excluded,
  ) {
    final theme = Theme.of(context);
    final available = pool.length;
    final countOptions = <int>[
      for (final n in const [10, 20, 30])
        if (n < available) n,
      available,
    ];
    final defaultCount = countOptions.contains(20)
        ? 20
        : countOptions[countOptions.length - 1];
    final effectiveCount =
        (_selectedCount != null && countOptions.contains(_selectedCount))
            ? _selectedCount!
            : defaultCount;
    final totalSeconds = effectiveCount * _secondsPerQuestion;

    return _CenteredScroll(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: subjectColor(pool.first.subjectName, brightness: Theme.of(context).brightness),
                      child: Icon(Icons.quiz,
                          color: theme.colorScheme.onPrimary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(node.name,
                              style: theme.textTheme.titleLarge),
                          Text(
                            '${_branch.title} — ${pool.first.subjectName}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'المتاح للامتحان: $available سؤالًا قابلًا للتصحيح الآلي.'
                  '${excluded > 0 ? ' استُبعد $excluded سؤالًا من نمط كشف الإجابة لأنها لا تُصحَّح آليًا.' : ''}',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _SetupSection(
          title: 'عدد الأسئلة',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in countOptions)
                ChoiceChip(
                  label: Text(n == available ? 'الكل ($n)' : '$n'),
                  selected: effectiveCount == n,
                  onSelected: (_) => setState(() => _selectedCount = n),
                ),
            ],
          ),
        ),
        _SetupSection(
          title: 'الزمن لكل سؤال',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in const [30, 45, 60, 90, 120])
                ChoiceChip(
                  label: Text(s < 60 ? '$s ثانية' : _fmtDuration(s)),
                  selected: _secondsPerQuestion == s,
                  onSelected: (_) =>
                      setState(() => _secondsPerQuestion = s),
                ),
            ],
          ),
        ),
        Card(
          child: SwitchListTile(
            title: const Text('خلط الأسئلة والخيارات'),
            subtitle: const Text('ترتيب عشوائي مختلف في كل محاولة.'),
            value: _shuffle,
            onChanged: (v) => setState(() => _shuffle = v),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.timer_outlined,
                    color: theme.colorScheme.onSecondaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'الزمن الكلي: ${_fmtDuration(totalSeconds)} '
                    '($effectiveCount سؤالًا × ${_fmtDuration(_secondsPerQuestion)}). '
                    'عند انتهاء الوقت يُسلَّم الامتحان تلقائيًا.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        ProButton(
          label: 'ابدأ الامتحان',
          icon: Icons.play_arrow,
          expanded: true,
          onPressed: () => _start(pool, effectiveCount, node.name),
        ),
      ],
    );
  }

  Widget _buildRunning(BuildContext context, CategoryNode node) {
    final theme = Theme.of(context);
    final q = _questions[_current];
    final answers = _displayAnswers[q.key] ?? q.answers;
    final selectedId = _answers[q.key];
    final answeredCount = _answers.length;

    return _CenteredScroll(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'السؤال ${_current + 1} من ${_questions.length}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Text(
              'أجبت عن $answeredCount',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: _questions.isEmpty
              ? 0
              : answeredCount / _questions.length,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(
                      avatar: CircleAvatar(
                        backgroundColor: subjectColor(q.subjectName, brightness: Theme.of(context).brightness),
                        radius: 6,
                      ),
                      label: Text(q.subjectName),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(q.lessonName),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (q.style == QuestionStyle.chooseIncorrect)
                      Chip(
                        avatar: Icon(Icons.warning_amber,
                            size: 16, color: theme.colorScheme.error),
                        label: const Text('اختر الإجابة الخاطئة'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                HtmlText(html: q.titleHtml, style: theme.textTheme.titleMedium),
                const SizedBox(height: 18),
                for (final a in answers) ...[
                  _AnswerTile(
                    answer: a,
                    selected: selectedId == a.id,
                    onTap: () => setState(() => _answers[q.key] = a.id),
                  ),
                  const SizedBox(height: 10),
                ],
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      if (_flagged.contains(q.key)) {
                        _flagged.remove(q.key);
                      } else {
                        _flagged.add(q.key);
                      }
                    }),
                    icon: Icon(_flagged.contains(q.key)
                        ? Icons.flag
                        : Icons.flag_outlined),
                    label: Text(_flagged.contains(q.key)
                        ? 'معلّم للمراجعة اللاحقة'
                        : 'علّم لمراجعة لاحقة'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _current > 0
                  ? () => setState(() => _current--)
                  : null,
              icon: const Icon(Icons.arrow_back),
              label: const Text('السابق'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _current < _questions.length - 1
                  ? FilledButton.icon(
                      onPressed: () => setState(() => _current++),
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text('التالي'),
                    )
                  : FilledButton.icon(
                      onPressed: () => _confirmFinish(node.name),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('إنهاء وتسليم'),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _confirmFinish(node.name),
          icon: const Icon(Icons.done_all),
          label: const Text('إنهاء الامتحان الآن'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
        ),
        const SizedBox(height: 20),
        Text('التنقل بين الأسئلة', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'الممتلئ: أجبت عنه — العلم: للمراجعة اللاحقة — الإطار: السؤال الحالي.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _questions.length; i++)
              _NavCell(
                number: i + 1,
                isCurrent: i == _current,
                isAnswered: _answers.containsKey(_questions[i].key),
                isFlagged: _flagged.contains(_questions[i].key),
                onTap: () => setState(() => _current = i),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFinished(
    BuildContext context,
    CategoryNode node,
    List<QuestionItem> pool,
  ) {
    final attempt = _result;
    if (attempt == null) {
      return const _LoadingBody(label: 'جارٍ حساب النتيجة…');
    }
    final unanswered =
        attempt.answers.values.where((v) => v == -1).length;
    final wrong = attempt.total - attempt.correct - unanswered;

    return _CenteredScroll(
      children: [
        _ResultSummary(
          attempt: attempt,
          wrong: wrong,
          unanswered: unanswered,
        ),
        if (_saveError != null) ...[
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                '${_saveError!}\nالنتيجة معروضة هنا لكنها قد لا تظهر في سجل المحاولات.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _resetToSetup,
                icon: const Icon(Icons.replay),
                label: const Text('إعادة الامتحان'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/home'),
                icon: const Icon(Icons.home_outlined),
                label: const Text('الرئيسية'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('مراجعة الأسئلة',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        for (var i = 0; i < _questions.length; i++) ...[
          _ReviewCard(
            index: i,
            question: _questions[i],
            chosenId: _answers[_questions[i].key],
            flagged: _flagged.contains(_questions[i].key),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// عرض محاولة محفوظة ومراجعتها من أسئلة المحتوى الحالي.
class ExamResultScreen extends ConsumerWidget {
  const ExamResultScreen({super.key, required this.attemptId});

  final int attemptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(userStoreProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('نتيجة محاولة سابقة')),
      body: FutureBuilder<ExamAttempt?>(
        future: store.attemptById(attemptId),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const _LoadingBody(label: 'جارٍ تحميل المحاولة…');
          }
          if (snap.hasError) {
            return _ErrorBody(
              message: 'تعذّر تحميل المحاولة.\n${snap.error}',
              onRetry: () => context.go('/attempts'),
              retryLabel: 'العودة لسجل المحاولات',
            );
          }
          final attempt = snap.data;
          if (attempt == null) {
            return _EmptyBody(
              icon: Icons.history_toggle_off,
              title: 'المحاولة غير موجودة',
              message: 'لم نعثر على محاولة بهذا الرقم على هذا الجهاز.',
              actionLabel: 'سجل المحاولات',
              onAction: () => context.go('/attempts'),
            );
          }
          return _AttemptDetail(attempt: attempt);
        },
      ),
    );
  }
}

class _AttemptDetail extends ConsumerWidget {
  const _AttemptDetail({required this.attempt});
  final ExamAttempt attempt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(branchDataProvider(attempt.branch));
    final unanswered = attempt.answers.values.where((v) => v == -1).length;
    final wrong = attempt.total - attempt.correct - unanswered;

    return _CenteredScroll(
      children: [
        _ResultSummary(attempt: attempt, wrong: wrong, unanswered: unanswered),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ExamScreen(
                      branchId: attempt.branch.id,
                      categoryId: attempt.categoryId,
                    ),
                  ),
                ),
                icon: const Icon(Icons.replay),
                label: const Text('إعادة هذا الامتحان'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/attempts'),
                icon: const Icon(Icons.history),
                label: const Text('كل المحاولات'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('مراجعة الأسئلة',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        dataAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => _InlineNote(
            text: 'تعذّر تحميل أسئلة الفرع لعرض المراجعة التفصيلية، '
                'لذلك يظهر الملخص أعلاه فقط.\n$e',
          ),
          data: (data) {
            final byKey = <String, QuestionItem>{
              for (final q in data.allQuestions) q.key: q,
            };
            final entries = attempt.answers.entries.toList();
            final found = <(QuestionItem, int?)>[];
            var missing = 0;
            for (final e in entries) {
              final q = byKey[e.key];
              if (q == null) {
                missing++;
              } else {
                found.add((q, e.value == -1 ? null : e.value));
              }
            }
            if (found.isEmpty) {
              return const _InlineNote(
                text: 'لا يمكن استرجاع أسئلة هذه المحاولة من المحتوى الحالي '
                    '(ربما تغيّر المحتوى منذ إجرائها)، لذلك يظهر الملخص أعلاه فقط بصدق.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (missing > 0) ...[
                  _InlineNote(
                    text: 'تعذّر استرجاع $missing سؤالًا من هذه المحاولة '
                        'من المحتوى الحالي، وتظهر الأسئلة المسترجعة فقط.',
                  ),
                  const SizedBox(height: 12),
                ],
                for (var i = 0; i < found.length; i++) ...[
                  _ReviewCard(
                    index: i,
                    question: found[i].$1,
                    chosenId: found[i].$2,
                    flagged: false,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

// ---------- مكوّنات مشتركة داخل الملف ----------

class _TimerChip extends StatelessWidget {
  const _TimerChip({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final urgent = seconds <= 60;
    return Chip(
      avatar: Icon(
        Icons.timer_outlined,
        size: 18,
        color: urgent ? scheme.onErrorContainer : scheme.onSecondaryContainer,
      ),
      label: Text(
        _fmtClock(seconds),
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color:
              urgent ? scheme.onErrorContainer : scheme.onSecondaryContainer,
        ),
      ),
      backgroundColor:
          urgent ? scheme.errorContainer : scheme.secondaryContainer,
      side: BorderSide.none,
    );
  }
}

class _AnswerTile extends StatelessWidget {
  const _AnswerTile({
    required this.answer,
    required this.selected,
    required this.onTap,
  });

  final AnswerItem answer;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: HtmlText(
                  html: answer.titleHtml,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: selected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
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

class _NavCell extends StatelessWidget {
  const _NavCell({
    required this.number,
    required this.isCurrent,
    required this.isAnswered,
    required this.isFlagged,
    required this.onTap,
  });

  final int number;
  final bool isCurrent;
  final bool isAnswered;
  final bool isFlagged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: isAnswered
              ? scheme.primary
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isCurrent ? scheme.tertiary : scheme.outlineVariant,
                  width: isCurrent ? 3 : 1,
                ),
              ),
              child: Text(
                '$number',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isAnswered
                      ? scheme.onPrimary
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        if (isFlagged)
          PositionedDirectional(
            top: -6,
            end: -6,
            child: Icon(Icons.flag, size: 16, color: scheme.error),
          ),
      ],
    );
  }
}

class _ResultSummary extends StatelessWidget {
  const _ResultSummary({
    required this.attempt,
    required this.wrong,
    required this.unanswered,
  });

  final ExamAttempt attempt;
  final int wrong;
  final int unanswered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = (attempt.percent * 100).round();
    final verdict = switch (attempt.percent) {
      >= 0.85 => 'ممتاز — إتقان عالٍ لهذا القسم.',
      >= 0.7 => 'جيد جدًا — راجع الأخطاء لتثبيت الباقي.',
      >= 0.5 => 'بداية طيبة — المراجعة أدناه سترفع نتيجتك.',
      _ => 'لا بأس — راجع الشروحات ثم أعد المحاولة.',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(attempt.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${attempt.branch.title} — ${_fmtDateTime(attempt.finishedAt)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: 150,
              height: 150,
              child: CustomPaint(
                painter: _RingPainter(
                  value: attempt.percent,
                  color: attempt.percent >= 0.5
                      ? scheme.primary
                      : scheme.error,
                  trackColor: scheme.surfaceContainerHighest,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$pct%',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          )),
                      Text('النتيجة',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          )),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(verdict, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                _SummaryStat(
                  icon: Icons.check_circle,
                  label: 'صحيح',
                  value: '${attempt.correct}',
                  color: scheme.primary,
                ),
                _SummaryStat(
                  icon: Icons.cancel,
                  label: 'خطأ',
                  value: '$wrong',
                  color: scheme.error,
                ),
                _SummaryStat(
                  icon: Icons.remove_circle_outline,
                  label: 'بلا جواب',
                  value: '$unanswered',
                  color: scheme.onSurfaceVariant,
                ),
                _SummaryStat(
                  icon: Icons.timer_outlined,
                  label: 'الزمن',
                  value: _fmtDuration(attempt.durationSeconds),
                  color: scheme.tertiary,
                ),
                _SummaryStat(
                  icon: Icons.quiz_outlined,
                  label: 'المجموع',
                  value: '${attempt.total}',
                  color: scheme.secondary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(value,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          Text(label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.index,
    required this.question,
    required this.chosenId,
    required this.flagged,
  });

  final int index;
  final QuestionItem question;
  final int? chosenId;
  final bool flagged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final correct = question.correctAnswer;
    AnswerItem? chosen;
    if (chosenId != null) {
      for (final a in question.answers) {
        if (a.id == chosenId) {
          chosen = a;
          break;
        }
      }
    }
    final isCorrect = chosen != null && chosen.correct;
    final statusColor = chosen == null
        ? scheme.onSurfaceVariant
        : isCorrect
            ? scheme.primary
            : scheme.error;
    final statusText = chosen == null
        ? 'بلا جواب'
        : isCorrect
            ? 'إجابة صحيحة'
            : 'إجابة خاطئة';
    final explanation = plainText(question.explanationHtml).trim();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: statusColor,
                  child: Icon(
                    chosen == null
                        ? Icons.remove
                        : isCorrect
                            ? Icons.check
                            : Icons.close,
                    size: 18,
                    color: scheme.onPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'السؤال ${index + 1} — $statusText',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: statusColor),
                  ),
                ),
                if (flagged)
                  Icon(Icons.flag, size: 18, color: scheme.error),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${question.subjectName} › ${question.lessonName}',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            HtmlText(html: question.titleHtml, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 12),
            _ReviewLine(
              label: 'جوابك',
              html: chosen?.titleHtml,
              emptyText: 'لم تجب عن هذا السؤال',
              color: statusColor,
            ),
            if (!isCorrect && correct != null) ...[
              const SizedBox(height: 8),
              _ReviewLine(
                label: 'الجواب الصحيح',
                html: correct.titleHtml,
                emptyText: '',
                color: scheme.primary,
              ),
            ],
            if (explanation.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الشرح',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    HtmlText(
                      html: question.explanationHtml,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewLine extends StatelessWidget {
  const _ReviewLine({
    required this.label,
    required this.html,
    required this.emptyText,
    required this.color,
  });

  final String label;
  final String? html;
  final String emptyText;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 4, height: 36, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: color, fontWeight: FontWeight.bold)),
              if (html != null && plainText(html!).trim().isNotEmpty)
                HtmlText(html: html!, style: theme.textTheme.bodyMedium)
              else
                Text(emptyText, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.color,
    required this.trackColor,
  });

  final double value;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = const Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = trackColor;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    final v = value.clamp(0.0, 1.0);
    if (v > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * v, false, fg);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.trackColor != trackColor;
}

class _SetupSection extends StatelessWidget {
  const _SetupSection({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _CenteredScroll extends StatelessWidget {
  const _CenteredScroll({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadingBody extends StatelessWidget {
  const _LoadingBody({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(label),
        ],
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({
    required this.message,
    required this.onRetry,
    this.retryLabel = 'إعادة المحاولة',
  });

  final String message;
  final VoidCallback onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    if (retryLabel == 'إعادة المحاولة') {
      return ErrorState(message: message, onRetry: onRetry);
    }
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 52, color: theme.colorScheme.error),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: icon,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}

class _InlineNote extends StatelessWidget {
  const _InlineNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, color: scheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}
