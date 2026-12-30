import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/theme.dart';

final _pendingOpsProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(userStoreProvider).pendingOpsCount(),
);

String _fmtBytes(int bytes) {
  if (bytes < 1024) return '$bytes بايت';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} كيلوبايت';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} ميغابايت';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} غيغابايت';
}

/// حالة الأوفلاين بصدق: المحتوى مضمّن محليًا، ولا تنزيل خادميًا في هذا الإصدار.
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branch = ref.watch(selectedBranchProvider);
    final dataAsync = ref.watch(branchDataProvider(branch));
    final pendingAsync = ref.watch(_pendingOpsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('التنزيلات والأوفلاين'),
        actions: [
          IconButton(
            tooltip: 'تحديث الحالة',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(branchDataProvider(branch));
              ref.invalidate(_pendingOpsProvider);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(branchDataProvider(branch));
          ref.invalidate(_pendingOpsProvider);
          try {
            await ref.read(branchDataProvider(branch).future);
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
                    Card(
                      color: scheme.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.offline_bolt_outlined,
                                size: 34, color: scheme.onPrimaryContainer),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'المحتوى كله على جهازك',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'أسئلة هذا الفرع مضمّنة محليًا داخل التطبيق، '
                                    'وتعمل الدراسة والبحث والامتحانات بلا إنترنت. '
                                    'لا يوجد تنزيل من خادم في هذا الإصدار، '
                                    'فلا شيء ينتظر التحميل ولا شيء يُستهلك من باقتك.',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    dataAsync.when(
                      loading: () => const Card(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Column(
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 14),
                              Text('جارٍ قراءة بيانات الفرع المحلية…'),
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
                                'تعذّرت قراءة بيانات ${branch.title} المحلية.\n$e',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () => ref
                                    .invalidate(branchDataProvider(branch)),
                                icon: const Icon(Icons.refresh),
                                label: const Text('إعادة المحاولة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (data) => _BranchDataCard(data: data),
                    ),
                    const SizedBox(height: 16),
                    pendingAsync.when(
                      loading: () => const Card(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Row(
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(width: 14),
                              Expanded(
                                  child: Text(
                                      'جارٍ عدّ العمليات المعلّقة…')),
                            ],
                          ),
                        ),
                      ),
                      error: (e, _) => Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              Icon(Icons.error_outline, color: scheme.error),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                    'تعذّر عدّ العمليات المعلّقة.\n$e'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    ref.invalidate(_pendingOpsProvider),
                                child: const Text('إعادة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      data: (count) => Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                count == 0
                                    ? Icons.cloud_done_outlined
                                    : Icons.cloud_upload_outlined,
                                size: 32,
                                color: count == 0
                                    ? scheme.primary
                                    : scheme.tertiary,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      count == 0
                                          ? 'لا عمليات معلّقة'
                                          : '$count عملية معلّقة للمزامنة',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      count == 0
                                          ? 'كل تقدمك محفوظ على الجهاز، ولا شيء بانتظار المزامنة حاليًا.'
                                          : 'هذه إجابات ومفضلة وملاحظات وامتحانات محفوظة على جهازك '
                                              'ومسجلة كعمليات جاهزة لمزامنة مستقبلية عند توفر حساب وخادم. '
                                              'هي لا تُفقد الآن، ولا تحتاج منك أي إجراء في هذا الإصدار.',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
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
                            Text('ماذا يعني هذا عمليًا؟',
                                style: theme.textTheme.titleMedium),
                            const SizedBox(height: 10),
                            const _FactRow(
                              icon: Icons.wifi_off_outlined,
                              text:
                                  'الدراسة والبحث والامتحانات والمكتبة تعمل كلها دون اتصال.',
                            ),
                            const _FactRow(
                              icon: Icons.storage_outlined,
                              text:
                                  'تقدمك وملاحظاتك ومفضلتك محفوظة محليًا على هذا الجهاز.',
                            ),
                            const _FactRow(
                              icon: Icons.cloud_off_outlined,
                              text:
                                  'لا حساب ولا مزامنة سحابية في هذا الإصدار؛ نقل التقدم لجهاز آخر غير متاح بعد.',
                            ),
                            const _FactRow(
                              icon: Icons.update_outlined,
                              text:
                                  'تحديث المحتوى يصل مع تحديث التطبيق نفسه، لا بتنزيل منفصل من هنا.',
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
    );
  }
}

class _BranchDataCard extends StatelessWidget {
  const _BranchDataCard({required this.data});
  final BranchData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    // أحجام المواد تقديرية نسبية بحسب حصتها من أسئلة الفرع.
    final subjectCounts = <(CategoryNode, int)>[
      for (final s in data.subjects) (s, data.questionsUnder(s).length),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final maxCount = subjectCounts.isEmpty
        ? 0
        : subjectCounts.map((e) => e.$2).reduce((a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('بيانات ${data.branch.title}',
                      style: theme.textTheme.titleLarge),
                ),
                if (data.isDemo)
                  Chip(
                    avatar: Icon(Icons.science_outlined,
                        size: 16, color: scheme.error),
                    label: const Text('بيانات تجريبية'),
                    visualDensity: VisualDensity.compact,
                  )
                else
                  Chip(
                    avatar: Icon(Icons.check_circle_outline,
                        size: 16, color: scheme.primary),
                    label: const Text('جاهز أوفلاين'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _FactChip(
                  icon: Icons.folder_zip_outlined,
                  label: 'حجم بيانات الفرع',
                  value: _fmtBytes(data.assetBytes),
                ),
                _FactChip(
                  icon: Icons.quiz_outlined,
                  label: 'الأسئلة',
                  value: '${data.totalQuestions}',
                ),
                _FactChip(
                  icon: Icons.menu_book_outlined,
                  label: 'المواد',
                  value: '${data.subjects.length}',
                ),
                if (data.passages.isNotEmpty)
                  _FactChip(
                    icon: Icons.article_outlined,
                    label: 'النصوص',
                    value: '${data.passages.length}',
                  ),
              ],
            ),
            if (data.isDemo) ...[
              const SizedBox(height: 12),
              Text(
                'تنبيه صادق: بيانات هذا الفرع تجريبية في هذه النسخة، '
                'وليست بنك الأسئلة الكامل بعد.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.error),
              ),
            ],
            const SizedBox(height: 20),
            Text('المواد وأحجامها التقديرية النسبية',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'الحجم التقديري لكل مادة = حجم بيانات الفرع × حصتها من الأسئلة. '
              'هو تقدير نسبي للاطّلاع، لا قياس منفصل لكل مادة.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            if (subjectCounts.isEmpty)
              Text(
                'لا مواد في بيانات هذا الفرع بعد.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              )
            else
              for (final (subject, count) in subjectCounts) ...[
                Row(
                  children: [
                    CircleAvatar(
                      radius: 7,
                      backgroundColor: subjectColor(subject.name, brightness: Theme.of(context).brightness),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(subject.name,
                          style: theme.textTheme.bodyLarge),
                    ),
                    Text(
                      '$count سؤالًا',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 92,
                      child: Text(
                        data.totalQuestions == 0
                            ? '—'
                            : '≈ ${_fmtBytes((data.assetBytes * count / data.totalQuestions).round())}',
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: maxCount == 0 ? 0 : count / maxCount,
                    minHeight: 8,
                    backgroundColor: scheme.surfaceContainerHighest,
                    valueColor:
                        AlwaysStoppedAnimation(subjectColor(subject.name, brightness: Theme.of(context).brightness)),
                  ),
                ),
                const SizedBox(height: 14),
              ],
          ],
        ),
      ),
    );
  }
}

class _FactChip extends StatelessWidget {
  const _FactChip({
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              Text(label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  )),
            ],
          ),
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
