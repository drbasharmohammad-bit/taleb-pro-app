import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/widgets.dart';

final _attemptsProvider =
    FutureProvider.autoDispose.family<List<ExamAttempt>, Branch>(
  (ref, branch) => ref.watch(userStoreProvider).attempts(branch, limit: 100),
);

String _fmtDateTime(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} — ${two(d.hour)}:${two(d.minute)}';
}

String _fmtDuration(int totalSeconds) {
  if (totalSeconds < 60) return '$totalSeconds ثانية';
  final m = totalSeconds ~/ 60;
  final r = totalSeconds % 60;
  return r == 0 ? '$m دقيقة' : '$m دقيقة و$r ثانية';
}

class AttemptsScreen extends ConsumerWidget {
  const AttemptsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branch = ref.watch(selectedBranchProvider);
    final attemptsAsync = ref.watch(_attemptsProvider(branch));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('سجل المحاولات')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(_attemptsProvider(branch));
          try {
            await ref.read(_attemptsProvider(branch).future);
          } catch (_) {
            // الخطأ يظهر في جسم الشاشة مع زر إعادة.
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<Branch>(
                      segments: [
                        for (final b in Branch.values)
                          ButtonSegment<Branch>(
                            value: b,
                            label: Text(b.title),
                          ),
                      ],
                      selected: {branch},
                      onSelectionChanged: (s) {
                        ref.read(selectedBranchProvider.notifier).state =
                            s.first;
                        // حفظ الاختيار بنفس مفتاح إقلاع التطبيق.
                        unawaited(ref
                            .read(userStoreProvider)
                            .setSetting('branch', s.first.id));
                      },
                    ),
                    const SizedBox(height: 16),
                    attemptsAsync.when(
                      loading: () => const Card(
                        child: Padding(
                          padding: EdgeInsets.all(28),
                          child: Column(
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 14),
                              Text('جارٍ تحميل محاولاتك…'),
                            ],
                          ),
                        ),
                      ),
                      error: (e, _) => Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Icon(Icons.error_outline,
                                  size: 48, color: scheme.error),
                              const SizedBox(height: 12),
                              Text(
                                'تعذّر تحميل سجل محاولات ${branch.title}.\n$e',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () => ref
                                    .invalidate(_attemptsProvider(branch)),
                                icon: const Icon(Icons.refresh),
                                label: const Text('إعادة المحاولة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (attempts) {
                        if (attempts.isEmpty) {
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  Icon(Icons.history_toggle_off,
                                      size: 56,
                                      color: scheme.onSurfaceVariant),
                                  const SizedBox(height: 14),
                                  Text('لا محاولات بعد في ${branch.title}',
                                      style: theme.textTheme.titleLarge),
                                  const SizedBox(height: 8),
                                  Text(
                                    'عند إنهاء أول امتحان ستظهر نتيجته هنا '
                                    'مع مراجعة كل سؤال وشرحه.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium
                                        ?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  FilledButton.icon(
                                    onPressed: () => context.go('/home'),
                                    icon: const Icon(Icons.play_arrow),
                                    label:
                                        const Text('ابدأ امتحانًا من الرئيسية'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final sorted = List<ExamAttempt>.of(attempts)
                          ..sort((a, b) =>
                              b.finishedAt.compareTo(a.finishedAt));
                        final avg = sorted.fold<double>(
                                0, (sum, a) => sum + a.percent) /
                            sorted.length;
                        final best = sorted
                            .map((a) => a.percent)
                            .reduce((a, b) => a > b ? a : b);

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Card(
                              color: scheme.secondaryContainer,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Wrap(
                                  spacing: 18,
                                  runSpacing: 10,
                                  children: [
                                    _SummaryItem(
                                      icon: Icons.quiz_outlined,
                                      label: 'المحاولات',
                                      value: '${sorted.length}',
                                    ),
                                    _SummaryItem(
                                      icon: Icons.percent,
                                      label: 'متوسط النتيجة',
                                      value: '${(avg * 100).round()}%',
                                    ),
                                    _SummaryItem(
                                      icon: Icons.emoji_events_outlined,
                                      label: 'أفضل نتيجة',
                                      value: '${(best * 100).round()}%',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            for (final a in sorted) ...[
                              _AttemptCard(attempt: a),
                              const SizedBox(height: 10),
                            ],
                            if (sorted.length >= 100)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  'تظهر أحدث 100 محاولة في هذا الفرع.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onContainer = theme.colorScheme.onSecondaryContainer;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: onContainer),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                color: onContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(color: onContainer),
            ),
          ],
        ),
      ],
    );
  }
}

class _AttemptCard extends StatelessWidget {
  const _AttemptCard({required this.attempt});
  final ExamAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = (attempt.percent * 100).round();
    final unanswered =
        attempt.answers.values.where((v) => v == -1).length;
    final wrong = attempt.total - attempt.correct - unanswered;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: attempt.id == null
            ? null
            : () => context.push('/exam-result/${attempt.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProgressRing(
                value: attempt.percent,
                size: 64,
                label: '$pct%',
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(attempt.title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      _fmtDateTime(attempt.finishedAt),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          avatar: Icon(Icons.check_circle_outline,
                              size: 16, color: scheme.primary),
                          label: Text('صحيح ${attempt.correct}'),
                          visualDensity: VisualDensity.compact,
                        ),
                        Chip(
                          avatar: Icon(Icons.cancel_outlined,
                              size: 16, color: scheme.error),
                          label: Text('خطأ $wrong'),
                          visualDensity: VisualDensity.compact,
                        ),
                        if (unanswered > 0)
                          Chip(
                            avatar: const Icon(
                                Icons.remove_circle_outline,
                                size: 16),
                            label: Text('بلا جواب $unanswered'),
                            visualDensity: VisualDensity.compact,
                          ),
                        Chip(
                          avatar: const Icon(Icons.timer_outlined, size: 16),
                          label: Text(_fmtDuration(attempt.durationSeconds)),
                          visualDensity: VisualDensity.compact,
                        ),
                        Chip(
                          avatar: const Icon(Icons.quiz_outlined, size: 16),
                          label: Text('من ${attempt.total} سؤالًا'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_left, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
