import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/widgets.dart';

/// كل مواد الفرع الحالي: عدّاد أسئلة، تقدّم كل مادة، حالة الأوفلاين،
/// وبحث محلي بالمواد.
class SubjectsScreen extends ConsumerStatefulWidget {
  const SubjectsScreen({super.key});

  @override
  ConsumerState<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends ConsumerState<SubjectsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final branch = ref.watch(selectedBranchProvider);
    final data = ref.watch(branchDataProvider(branch));

    return Scaffold(
      appBar: AppBar(
        title: const Text('المواد'),
        actions: [
          IconButton(
            tooltip: 'بحث في الأسئلة',
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Text(
                'مواد ${branch.title}',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                branch.subtitle,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              SearchField(
                hint: 'ابحث عن مادة…',
                onChanged: (value) => setState(() => _query = value.trim()),
              ),
              const SizedBox(height: 16),
              data.when(
                loading: () =>
                    const SizedBox(height: 360, child: LoadingSkeleton()),
                error: (error, _) => ErrorState(
                  message: 'تعذّر تحميل مواد ${branch.title}.',
                  onRetry: () => ref.invalidate(branchDataProvider(branch)),
                ),
                data: (branchData) {
                  final subjects = branchData.subjects
                      .where((s) => _query.isEmpty || s.name.contains(_query))
                      .toList(growable: false);

                  if (branchData.subjects.isEmpty) {
                    return const EmptyState(
                      icon: Icons.menu_book_outlined,
                      title: 'لا مواد بعد',
                      message: 'لم نجد مواد لهذا الفرع على جهازك.',
                    );
                  }
                  if (subjects.isEmpty) {
                    return EmptyState(
                      icon: Icons.search_off_outlined,
                      title: 'لا نتيجة لـ«$_query»',
                      message: 'جرّب اسم مادة آخر، أو امسح البحث لعرض الكل.',
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Chip(
                            avatar: const Icon(Icons.cloud_off_outlined, size: 18),
                            label: Text(
                              branchData.isDemo
                                  ? 'بيانات تجريبية — متاحة دون اتصال'
                                  : 'كل المواد متاحة دون اتصال',
                            ),
                            backgroundColor: scheme.secondaryContainer,
                          ),
                          Chip(
                            avatar: const Icon(Icons.quiz_outlined, size: 18),
                            label: Text(
                              '${branchData.totalQuestions} سؤال في الفرع',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _grid(context, branch, subjects),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grid(
    BuildContext context,
    Branch branch,
    List<CategoryNode> subjects,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 600
                ? 3
                : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: subjects.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 212,
          ),
          itemBuilder: (context, i) => FadeSlideIn(
            child: _SubjectCard(branch: branch, subject: subjects[i]),
          ),
        );
      },
    );
  }
}

/// بطاقة مادة مع تقدّمها التقريبي من مخزن الطالب.
class _SubjectCard extends ConsumerStatefulWidget {
  const _SubjectCard({required this.branch, required this.subject});

  final Branch branch;
  final CategoryNode subject;

  @override
  ConsumerState<_SubjectCard> createState() => _SubjectCardState();
}

class _SubjectCardState extends ConsumerState<_SubjectCard> {
  late Future<int> _answered;

  @override
  void initState() {
    super.initState();
    _answered = _load();
  }

  @override
  void didUpdateWidget(_SubjectCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branch != widget.branch ||
        oldWidget.subject.id != widget.subject.id) {
      _answered = _load();
    }
  }

  Future<int> _load() => ref
      .read(userStoreProvider)
      .answeredCountInCategory(widget.branch, widget.subject.id)
      .catchError((_) => 0);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subject = widget.subject;

    return ProCard(
      padding: EdgeInsets.zero,
      onTap: () async {
        await context.push('/tree/${widget.branch.id}/${subject.id}');
        if (!mounted) return;
        setState(() => _answered = _load());
      },
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SubjectAvatar(name: subject.name),
                const Spacer(),
                Icon(
                  Icons.cloud_off_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              subject.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              '${subject.questionsCount} سؤال • متاحة دون اتصال',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const Spacer(),
            FutureBuilder<int>(
              future: _answered,
              builder: (context, snapshot) {
                final answered = snapshot.data ?? 0;
                final total = subject.questionsCount;
                final value =
                    total == 0 ? 0.0 : (answered / total).clamp(0.0, 1.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(
                      value: snapshot.hasData ? value : null,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      snapshot.hasData
                          ? 'أجبت عن $answered من $total (${(value * 100).round()}٪)'
                          : 'جارٍ حساب تقدّمك…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
