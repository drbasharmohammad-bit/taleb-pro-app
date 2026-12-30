import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/widgets.dart';

/// الشاشة الرئيسية: تحية، متابعة آخر جلسة، إحصاءات سريعة،
/// إجراءات سريعة، وشبكة مواد الفرع الحالي.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Map<String, dynamic>? _lastSession;
  bool _lastSessionLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadLastSession();
  }

  Future<void> _loadLastSession() async {
    try {
      final session = await ref.read(userStoreProvider).getSession('last_session');
      if (!mounted) return;
      setState(() {
        _lastSession = session;
        _lastSessionLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _lastSessionLoaded = true);
    }
  }

  /// بعد الرجوع من أي شاشة فرعية نحدّث بطاقة المتابعة والإحصاءات.
  Future<void> _pushAndRefresh(String route) async {
    await context.push(route);
    if (!mounted) return;
    await _loadLastSession();
    ref.invalidate(statsProvider(ref.read(selectedBranchProvider)));
  }

  Future<void> _switchBranch() async {
    final current = ref.read(selectedBranchProvider);
    final chosen = await showModalBottomSheet<Branch>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تبديل الفرع',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'تقدّمك في كل فرع محفوظ لوحده على جهازك.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                for (final branch in Branch.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      branch == current
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: branch == current
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outline,
                    ),
                    title: Text(branch.title),
                    subtitle: Text(branch.subtitle),
                    onTap: () => Navigator.of(sheetContext).pop(branch),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen == null || chosen == current || !mounted) return;
    try {
      await ref.read(userStoreProvider).setSetting('branch', chosen.id);
    } catch (_) {
      // التبديل بالجلسة الحالية يمشي حتى لو تعذّر الحفظ الدائم.
    }
    if (!mounted) return;
    ref.read(selectedBranchProvider.notifier).state = chosen;
    await _loadLastSession();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final branch = ref.watch(selectedBranchProvider);
    final stats = ref.watch(statsProvider(branch));
    final data = ref.watch(branchDataProvider(branch));

    return Scaffold(
      appBar: AppBar(
        title: const Text('طالب برو'),
        actions: [
          IconButton(
            tooltip: 'بحث',
            icon: const Icon(Icons.search),
            onPressed: () => _pushAndRefresh('/search'),
          ),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _pushAndRefresh('/settings'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              // التحية والفرع الحالي
              FadeSlideIn(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'أهلًا بك، واصل التقدّم',
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${branch.title} — ${branch.subtitle}',
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: _switchBranch,
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('تبديل الفرع'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // تابع من حيث توقفت
              if (_lastSessionLoaded && _lastSession != null) ...[
                FadeSlideIn(child: _continueCard(context)),
                const SizedBox(height: 20),
              ],

              // إحصاءات سريعة
              const SectionHeader(title: 'تقدّمك باختصار'),
              const SizedBox(height: 8),
              stats.when(
                loading: () => const SizedBox(height: 84, child: LoadingSkeleton()),
                error: (error, _) => ErrorState(
                  message: 'تعذّر تحميل إحصاءاتك.',
                  onRetry: () => ref.invalidate(statsProvider(branch)),
                ),
                data: (s) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    StatChip(icon: Icons.quiz_outlined, label: 'سؤال أجبت عنه', value: '${s.answered}'),
                    StatChip(
                      icon: Icons.track_changes_outlined,
                      label: 'نسبة الصواب',
                      value: '${(s.accuracy * 100).round()}٪',
                    ),
                    StatChip(icon: Icons.favorite_outline, label: 'في المفضلة', value: '${s.favorites}'),
                    StatChip(icon: Icons.timer_outlined, label: 'امتحان أنجزته', value: '${s.exams}'),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // إجراءات سريعة
              const SectionHeader(title: 'إجراءات سريعة'),
              const SizedBox(height: 8),
              _quickActions(context, branch),
              const SizedBox(height: 24),

              // مواد الفرع
              Row(
                children: [
                  const Expanded(child: SectionHeader(title: 'مواد الفرع')),
                  TextButton(
                    onPressed: () => _pushAndRefresh('/subjects'),
                    child: const Text('كل المواد'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              data.when(
                loading: () => const SizedBox(height: 320, child: LoadingSkeleton()),
                error: (error, _) => ErrorState(
                  message: 'تعذّر تحميل مواد ${branch.title}.',
                  onRetry: () => ref.invalidate(branchDataProvider(branch)),
                ),
                data: (branchData) {
                  if (branchData.subjects.isEmpty) {
                    return const EmptyState(
                      icon: Icons.menu_book_outlined,
                      title: 'لا مواد بعد',
                      message: 'لم نجد مواد لهذا الفرع على جهازك.',
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (branchData.isDemo) ...[
                        Chip(
                          avatar: const Icon(Icons.info_outline, size: 18),
                          label: const Text('بيانات تجريبية للمعاينة'),
                          backgroundColor: scheme.secondaryContainer,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _subjectsGrid(context, branch, branchData.subjects),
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

  Widget _continueCard(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = _lastSession!;
    final branchId = session['branch'] as String? ?? '';
    final categoryId = (session['categoryId'] as num?)?.toInt() ?? 0;
    final mode = session['mode'] as String? ?? 'study';
    final title = session['title'] as String? ?? 'جلسة دراسة';
    final index = (session['index'] as num?)?.toInt() ?? 0;
    final total = (session['total'] as num?)?.toInt() ?? 0;
    final branchTitle = Branch.fromId(branchId).title;

    return ProCard(
      padding: EdgeInsets.zero,
      onTap: branchId.isEmpty
          ? null
          : () => _pushAndRefresh('/session/$branchId/$categoryId/$mode'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(Icons.play_arrow, color: scheme.onPrimary, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'تابع من حيث توقفت',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    total > 0
                        ? '$title — $branchTitle • وصلت للسؤال ${index + 1} من $total'
                        : '$title — $branchTitle',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                  if (total > 0) ...[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: ((index + 1) / total).clamp(0.0, 1.0),
                      backgroundColor: scheme.surface.withValues(alpha: 0.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_left, color: scheme.onPrimaryContainer),
          ],
        ),
      ),
    );
  }

  Widget _quickActions(BuildContext context, Branch branch) {
    final actions = <(IconData, String, String)>[
      (Icons.search, 'بحث', '/search'),
      (Icons.error_outline, 'أخطائي', '/session/${branch.id}/0/wrong'),
      (Icons.favorite_outline, 'مفضلتي', '/session/${branch.id}/0/favorites'),
      (Icons.timer_outlined, 'امتحان موقوت', '/exam-picker'),
      (Icons.star_outline, 'نقاط ذهبية', '/golden'),
      (Icons.bar_chart_outlined, 'إحصاءاتي', '/stats'),
    ];
    final scheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 6
            : constraints.maxWidth >= 600
                ? 3
                : 3;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: actions.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 92,
          ),
          itemBuilder: (context, i) {
            final (icon, label, route) = actions[i];
            return ProCard(
      padding: EdgeInsets.zero,
              onTap: () => route == '/exam-picker'
                  ? _pickExamSubject(branch)
                  : _pushAndRefresh(route),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 28, color: scheme.primary),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }


  /// امتحان موقوت من الرئيسية: اختيار المادة أولًا ثم صفحة الامتحان.
  Future<void> _pickExamSubject(Branch branch) async {
    List<CategoryNode> subjects;
    try {
      subjects = (await ref.read(branchDataProvider(branch).future)).subjects;
    } catch (_) {
      if (mounted) await _pushAndRefresh('/subjects');
      return;
    }
    if (!mounted || subjects.isEmpty) {
      if (mounted) await _pushAndRefresh('/subjects');
      return;
    }
    final chosen = await showModalBottomSheet<CategoryNode>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text(
                    'امتحان موقوت — اختر المادة',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final subject in subjects)
                        ListTile(
                          leading: SubjectAvatar(name: subject.name),
                          title: Text(subject.name),
                          subtitle:
                              Text('${subject.questionsCount} سؤال'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () =>
                              Navigator.of(sheetContext).pop(subject),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
    if (chosen == null || !mounted) return;
    await _pushAndRefresh('/exam/${branch.id}/${chosen.id}');
  }

  Widget _subjectsGrid(
    BuildContext context,
    Branch branch,
    List<CategoryNode> subjects,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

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
            mainAxisExtent: 168,
          ),
          itemBuilder: (context, i) {
            final subject = subjects[i];
            return FadeSlideIn(
              child: ProCard(
      padding: EdgeInsets.zero,
                onTap: () =>
                    _pushAndRefresh('/tree/${branch.id}/${subject.id}'),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SubjectAvatar(name: subject.name),
                      const SizedBox(height: 12),
                      Text(
                        subject.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Icon(
                            Icons.quiz_outlined,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${subject.questionsCount} سؤال',
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
