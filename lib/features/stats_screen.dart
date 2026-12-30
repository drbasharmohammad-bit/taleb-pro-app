import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';

final _recentAttemptsProvider =
    FutureProvider.autoDispose.family<List<ExamAttempt>, Branch>(
  (ref, branch) => ref.watch(userStoreProvider).attempts(branch, limit: 5),
);

String _fmtDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} — ${two(d.hour)}:${two(d.minute)}';
}

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branch = ref.watch(selectedBranchProvider);
    final statsAsync = ref.watch(statsProvider(branch));
    final attemptsAsync = ref.watch(_recentAttemptsProvider(branch));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('إحصاءاتي')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(statsProvider(branch));
          ref.invalidate(_recentAttemptsProvider(branch));
          try {
            await ref.read(statsProvider(branch).future);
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
                    statsAsync.when(
                      loading: () => const _StatsLoading(),
                      error: (e, _) => _StatsError(
                        message: 'تعذّر تحميل إحصاءات ${branch.title}.\n$e',
                        onRetry: () =>
                            ref.invalidate(statsProvider(branch)),
                      ),
                      data: (stats) => _StatsBody(branch: branch, stats: stats),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: Text('آخر المحاولات',
                              style: theme.textTheme.titleLarge),
                        ),
                        TextButton.icon(
                          onPressed: () => context.push('/attempts'),
                          icon: const Icon(Icons.history),
                          label: const Text('كل المحاولات'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    attemptsAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline,
                                  color: theme.colorScheme.error),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text('تعذّر تحميل المحاولات.\n$e')),
                              TextButton(
                                onPressed: () => ref.invalidate(
                                    _recentAttemptsProvider(branch)),
                                child: const Text('إعادة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (attempts) {
                        if (attempts.isEmpty) {
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Row(
                                children: [
                                  Icon(Icons.quiz_outlined,
                                      color:
                                          theme.colorScheme.onSurfaceVariant),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'لا محاولات امتحان في ${branch.title} بعد. '
                                      'اختر درسًا من الرئيسية وابدأ أول امتحان.',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                  FilledButton(
                                    onPressed: () => context.go('/home'),
                                    child: const Text('الرئيسية'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        final sorted = List<ExamAttempt>.of(attempts)
                          ..sort((a, b) =>
                              b.finishedAt.compareTo(a.finishedAt));
                        return Column(
                          children: [
                            for (final a in sorted) ...[
                              _AttemptTile(attempt: a),
                              const SizedBox(height: 10),
                            ],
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

class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.branch, required this.stats});

  final Branch branch;
  final StudyStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accuracyPct = (stats.accuracy * 100).round();
    final bestPct = (stats.bestExamPercent * 100).round();
    final hasActivity = stats.answered > 0 || stats.exams > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final ring = SizedBox(
                  width: 150,
                  height: 150,
                  child: CustomPaint(
                    painter: _RingPainter(
                      value: stats.accuracy,
                      color: scheme.primary,
                      trackColor: scheme.surfaceContainerHighest,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('$accuracyPct%',
                              style: theme.textTheme.headlineMedium
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          Text('الدقة',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                  ),
                );
                final summary = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(branch.title, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      hasActivity
                          ? 'أجبت عن ${stats.answered} سؤالًا: '
                              '${stats.correct} صحيحًا و${stats.wrong} خطأ.'
                          : 'لم تبدأ الدراسة في هذا الفرع بعد. '
                              'أجب عن أول سؤال وستظهر إحصاءاتك هنا.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (stats.exams > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'أفضل نتيجة امتحان: $bestPct% من ${stats.exams} محاولة.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ],
                );
                if (constraints.maxWidth < 520) {
                  return Column(
                    children: [ring, const SizedBox(height: 16), summary],
                  );
                }
                return Row(
                  children: [
                    ring,
                    const SizedBox(width: 24),
                    Expanded(child: summary),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الصحيح مقابل الخطأ',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 14),
                _BarRow(
                  label: 'صحيح',
                  value: stats.correct,
                  fraction: stats.answered == 0
                      ? 0
                      : stats.correct / stats.answered,
                  color: scheme.primary,
                ),
                const SizedBox(height: 12),
                _BarRow(
                  label: 'خطأ',
                  value: stats.wrong,
                  fraction:
                      stats.answered == 0 ? 0 : stats.wrong / stats.answered,
                  color: scheme.error,
                ),
                const SizedBox(height: 18),
                Text('الدقة مقابل أفضل امتحان',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 14),
                _BarRow(
                  label: 'الدقة العامة',
                  value: accuracyPct,
                  suffix: '%',
                  fraction: stats.accuracy,
                  color: scheme.secondary,
                ),
                const SizedBox(height: 12),
                _BarRow(
                  label: 'أفضل امتحان',
                  value: bestPct,
                  suffix: '%',
                  fraction: stats.bestExamPercent,
                  color: scheme.tertiary,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 720
                ? 4
                : constraints.maxWidth >= 460
                    ? 3
                    : 2;
            final tiles = <Widget>[
              _StatTile(
                icon: Icons.fact_check_outlined,
                label: 'أسئلة مجابة',
                value: '${stats.answered}',
                color: scheme.primary,
              ),
              _StatTile(
                icon: Icons.check_circle_outline,
                label: 'صحيح',
                value: '${stats.correct}',
                color: scheme.primary,
              ),
              _StatTile(
                icon: Icons.cancel_outlined,
                label: 'خطأ',
                value: '${stats.wrong}',
                color: scheme.error,
              ),
              _StatTile(
                icon: Icons.percent,
                label: 'الدقة',
                value: '$accuracyPct%',
                color: scheme.secondary,
              ),
              _StatTile(
                icon: Icons.favorite_border,
                label: 'المفضلة',
                value: '${stats.favorites}',
                color: scheme.error,
              ),
              _StatTile(
                icon: Icons.sticky_note_2_outlined,
                label: 'الملاحظات',
                value: '${stats.notes}',
                color: scheme.tertiary,
              ),
              _StatTile(
                icon: Icons.quiz_outlined,
                label: 'الامتحانات',
                value: '${stats.exams}',
                color: scheme.secondary,
              ),
              _StatTile(
                icon: Icons.emoji_events_outlined,
                label: 'أفضل نتيجة',
                value: stats.exams == 0 ? '—' : '$bestPct%',
                color: scheme.tertiary,
              ),
            ];
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.35,
              children: tiles,
            );
          },
        ),
        if (!hasActivity) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => context.go('/home'),
            icon: const Icon(Icons.play_arrow),
            label: const Text('ابدأ الدراسة من الرئيسية'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ],
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
    this.suffix = '',
  });

  final String label;
  final int value;
  final String suffix;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        Expanded(
          child: SizedBox(
            height: 18,
            child: CustomPaint(
              painter: _BarPainter(
                fraction: fraction.clamp(0.0, 1.0),
                color: color,
                trackColor: theme.colorScheme.surfaceContainerHighest,
                isRtl: Directionality.of(context) == TextDirection.rtl,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 64,
          child: Text(
            '$value$suffix',
            textAlign: TextAlign.end,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.fraction,
    required this.color,
    required this.trackColor,
    required this.isRtl,
  });

  final double fraction;
  final Color color;
  final Color trackColor;
  final bool isRtl;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    final trackPaint = Paint()..color = trackColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, radius),
      trackPaint,
    );
    if (fraction > 0) {
      final w = math.max(size.height, size.width * fraction);
      final barPaint = Paint()..color = color;
      // في RTL يبدأ الشريط من اليمين.
      final left = isRtl ? size.width - w : 0.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 0, w, size.height),
          radius,
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.fraction != fraction ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.isRtl != isRtl;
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
    const stroke = 13.0;
    final rect = const Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = trackColor,
    );
    final v = value.clamp(0.0, 1.0);
    if (v > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * v,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.trackColor != trackColor;
}

class _StatTile extends StatelessWidget {
  const _StatTile({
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttemptTile extends StatelessWidget {
  const _AttemptTile({required this.attempt});
  final ExamAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = (attempt.percent * 100).round();
    final color = attempt.percent >= 0.8
        ? scheme.tertiary
        : attempt.percent >= 0.5
            ? scheme.primary
            : scheme.error;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color,
          child: Text(
            '$pct%',
            style: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
        title: Text(attempt.title),
        subtitle: Text(
          '${attempt.correct} من ${attempt.total} صحيحًا — ${_fmtDate(attempt.finishedAt)}',
        ),
        trailing: const Icon(Icons.chevron_left),
        onTap: attempt.id == null
            ? null
            : () => context.push('/exam-result/${attempt.id}'),
      ),
    );
  }
}

class _StatsLoading extends StatelessWidget {
  const _StatsLoading();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget line(double factor, double height) => FractionallySizedBox(
          widthFactor: factor,
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 20),
            line(0.9, 16),
            const SizedBox(height: 10),
            line(0.65, 16),
            const SizedBox(height: 10),
            line(0.45, 16),
          ],
        ),
      ),
    );
  }
}

class _StatsError extends StatelessWidget {
  const _StatsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(Icons.error_outline, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}
