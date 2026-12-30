import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/theme.dart';
import '../design_system/widgets.dart';

/// عقدة من شجرة المحتوى (مادة/وحدة/درس): مسارها، أبناؤها،
/// وزرّا جلسة الدراسة والامتحان الموقوت إن حملت أسئلة.
class TreeScreen extends ConsumerWidget {
  const TreeScreen({
    super.key,
    required this.branchId,
    required this.categoryId,
  });

  final String branchId;
  final int categoryId;

  String _typeLabel(CategoryNode node) => switch (node.type) {
        'SUBJECT' => 'مادة',
        'QUESTIONS' => 'درس',
        'GOLDEN' => 'نقاط ذهبية',
        _ => node.children.isEmpty ? 'درس' : 'وحدة',
      };

  /// مسار العقدة من المادة حتى العقدة نفسها (شاملًا الطرفين).
  List<CategoryNode>? _pathTo(BranchData data, int targetId) {
    List<CategoryNode>? walk(CategoryNode node, List<CategoryNode> trail) {
      final next = [...trail, node];
      if (node.id == targetId) return next;
      for (final child in node.children) {
        final hit = walk(child, next);
        if (hit != null) return hit;
      }
      return null;
    }

    for (final subject in data.subjects) {
      final hit = walk(subject, const []);
      if (hit != null) return hit;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branch = Branch.fromId(branchId);
    final data = ref.watch(branchDataProvider(branch));

    // رابط عميق لفرع آخر: نزامن الفرع المختار مع ما يُعرض فعلًا.
    if (ref.read(selectedBranchProvider) != branch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ref.read(selectedBranchProvider) != branch) {
          ref.read(selectedBranchProvider.notifier).state = branch;
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(data.valueOrNull?.findCategory(categoryId)?.name ?? 'المحتوى'),
        actions: [
          IconButton(
            tooltip: 'بحث',
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
          IconButton(
            tooltip: 'الرئيسية',
            icon: const Icon(Icons.home_outlined),
            onPressed: () => context.go('/home'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: data.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(height: 360, child: LoadingSkeleton()),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorState(
                message: 'تعذّر تحميل محتوى ${branch.title}.',
                onRetry: () => ref.invalidate(branchDataProvider(branch)),
              ),
            ),
            data: (branchData) => _body(context, ref, branch, branchData),
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    Branch branch,
    BranchData branchData,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final path = _pathTo(branchData, categoryId);
    final node = path?.last;

    if (path == null || node == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyState(
          icon: Icons.folder_off_outlined,
          title: 'لم نجد هذا المحتوى',
          message: 'ربما تغيّرت البيانات على جهازك. ارجع للمواد واختر من جديد.',
          actionLabel: 'إلى المواد',
          onAction: () => context.go('/subjects'),
        ),
      );
    }

    final actualQuestions = branchData.questionsUnder(node).length;
    final questionCount =
        actualQuestions > 0 ? actualQuestions : node.questionsCount;
    final canStudy = actualQuestions > 0;
    final accent = subjectColor(path.first.name, brightness: theme.brightness);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // المسار (فتات الخبز)
        if (path.length > 1) ...[
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < path.length; i++) ...[
                if (i > 0)
                  Icon(
                    Icons.chevron_left,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: i == path.length - 1
                      ? null
                      : () => context.push('/tree/${branch.id}/${path[i].id}'),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Text(
                      path[i].name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: i == path.length - 1
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontWeight: i == path.length - 1
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
        ],

        // ترويسة العقدة
        FadeSlideIn(
          child: ProCard(
      padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SubjectAvatar(name: path.first.name),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          node.name,
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Chip(
                              avatar: Icon(
                                Icons.account_tree_outlined,
                                size: 18,
                                color: accent,
                              ),
                              label: Text(_typeLabel(node)),
                            ),
                            Chip(
                              avatar: const Icon(Icons.quiz_outlined, size: 18),
                              label: Text('$questionCount سؤال'),
                            ),
                            if (node.children.isNotEmpty)
                              Chip(
                                avatar: const Icon(
                                  Icons.folder_outlined,
                                  size: 18,
                                ),
                                label: Text('${node.children.length} قسمًا'),
                              ),
                            const Chip(
                              avatar:
                                  Icon(Icons.cloud_off_outlined, size: 18),
                              label: Text('دون اتصال'),
                            ),
                          ],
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

        // جلسة / امتحان
        if (canStudy) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final study = ProButton(
                label: 'جلسة دراسة ($questionCount سؤالًا)',
                icon: Icons.play_arrow,
                onPressed: () =>
                    context.push('/session/${branch.id}/${node.id}/study'),
              );
              final exam = OutlinedButton.icon(
                onPressed: () => context.push('/exam/${branch.id}/${node.id}'),
                icon: const Icon(Icons.timer_outlined),
                label: const Text('امتحان موقوت'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              );
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [study, const SizedBox(height: 10), exam],
                );
              }
              return Row(
                children: [
                  Expanded(child: study),
                  const SizedBox(width: 12),
                  Expanded(child: exam),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
        ],

        // الأبناء
        if (node.children.isNotEmpty) ...[
          const SectionHeader(title: 'الأقسام والدروس'),
          const SizedBox(height: 8),
          for (final child in node.children) ...[
            FadeSlideIn(child: _childCard(context, branch, child)),
            const SizedBox(height: 10),
          ],
        ] else if (!canStudy)
          const EmptyState(
            icon: Icons.inbox_outlined,
            title: 'لا أسئلة هنا بعد',
            message: 'هذا القسم فارغ حاليًا على جهازك.',
          ),
      ],
    );
  }

  Widget _childCard(BuildContext context, Branch branch, CategoryNode child) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLesson = child.children.isEmpty;

    return ProCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push('/tree/${branch.id}/${child.id}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                isLesson
                    ? Icons.quiz_outlined
                    : Icons.folder_open_outlined,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      _typeLabel(child),
                      if (child.questionsCount > 0)
                        '${child.questionsCount} سؤال',
                      if (child.children.isNotEmpty)
                        '${child.children.length} قسمًا',
                    ].join(' • '),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_left, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
