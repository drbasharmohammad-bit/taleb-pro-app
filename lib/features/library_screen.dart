import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/html_text.dart';
import '../design_system/theme.dart';
import '../design_system/widgets.dart';

// مزوّدات محلية لهذه الشاشة فقط، فوق مخزن الطالب ومحتوى الفرع.
final _favoritesProvider =
    FutureProvider.autoDispose.family<List<QuestionItem>, Branch>(
  (ref, branch) => ref.watch(userStoreProvider).favorites(branch),
);

final _wrongProvider =
    FutureProvider.autoDispose.family<List<QuestionItem>, Branch>(
  (ref, branch) => ref.watch(userStoreProvider).wrongQuestions(branch),
);

final _notesProvider = FutureProvider.autoDispose
    .family<List<(QuestionItem, String)>, Branch>(
  (ref, branch) => ref.watch(userStoreProvider).notes(branch),
);

final _savedGoldenProvider =
    FutureProvider.autoDispose.family<List<GoldenCard>, Branch>(
  (ref, branch) => ref.watch(userStoreProvider).savedGolden(branch),
);

/// نقاط مشتقة تلقائيًا: شروحات قصيرة لأسئلة أجابها الطالب صحيحة.
/// ليست محتوى ذهبيًا أصليًا، وتُوسم صراحة في الواجهة.
final _derivedGoldenProvider =
    FutureProvider.autoDispose.family<List<GoldenCard>, Branch>(
  (ref, branch) async {
    final store = ref.watch(userStoreProvider);
    final data = await ref.watch(branchDataProvider(branch).future);
    final answered = await store.answeredKeys(branch);
    if (answered.isEmpty) return const [];
    final wrongKeys =
        (await store.wrongQuestions(branch)).map((q) => q.key).toSet();
    final savedKeys =
        (await store.savedGolden(branch)).map((c) => c.questionKey).toSet();

    final out = <GoldenCard>[];
    for (final q in data.allQuestions) {
      if (out.length >= 50) break;
      if (!answered.contains(q.key) ||
          wrongKeys.contains(q.key) ||
          savedKeys.contains(q.key)) {
        continue;
      }
      final body = plainText(q.explanationHtml).trim();
      // شرح قصير فقط: طويل بما يكفي ليكون مفيدًا، وقصير ليصلح بطاقة.
      if (body.length < 20 || body.length > 300) continue;
      out.add(
        GoldenCard(
          questionKey: q.key,
          branch: branch,
          subjectName: q.subjectName,
          lessonName: q.lessonName,
          title: plainText(q.titleHtml).trim(),
          body: body,
          createdAt: DateTime.now(),
          derived: true,
        ),
      );
    }
    return out;
  },
);

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key, this.initialTab = 0});

  /// 0 المفضلة، 1 أخطائي، 2 ملاحظاتي، 3 النقاط الذهبية (مسار /golden).
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branch = ref.watch(selectedBranchProvider);
    final favCount = ref.watch(_favoritesProvider(branch)).valueOrNull?.length;
    final wrongCount = ref.watch(_wrongProvider(branch)).valueOrNull?.length;
    final notesCount = ref.watch(_notesProvider(branch)).valueOrNull?.length;
    final savedCount =
        ref.watch(_savedGoldenProvider(branch)).valueOrNull?.length;
    final derivedCount =
        ref.watch(_derivedGoldenProvider(branch)).valueOrNull?.length;
    final goldenCount = (savedCount == null && derivedCount == null)
        ? null
        : (savedCount ?? 0) + (derivedCount ?? 0);

    String label(String base, int? count) =>
        count == null ? base : '$base ($count)';

    return DefaultTabController(
      length: 4,
      initialIndex: initialTab.clamp(0, 3),
      child: Scaffold(
        appBar: AppBar(
          title: Text('مكتبتي — ${branch.title}'),
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(
                icon: const Icon(Icons.favorite_outline),
                text: label('المفضلة', favCount),
              ),
              Tab(
                icon: const Icon(Icons.error_outline),
                text: label('أخطائي', wrongCount),
              ),
              Tab(
                icon: const Icon(Icons.sticky_note_2_outlined),
                text: label('ملاحظاتي', notesCount),
              ),
              Tab(
                icon: const Icon(Icons.auto_awesome_outlined),
                text: label('النقاط الذهبية', goldenCount),
              ),
            ],
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: TabBarView(
              children: [
                _FavoritesTab(branch: branch),
                _WrongTab(branch: branch),
                _NotesTab(branch: branch),
                _GoldenTab(branch: branch),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openQuestion(
  BuildContext context,
  WidgetRef ref,
  Branch branch,
  QuestionItem q,
) async {
  await context.push('/question/${q.branch.id}/${q.categoryId}/${q.questionId}');
  if (!context.mounted) return;
  // قد تتغير المفضلة/الأخطاء/الملاحظات داخل شاشة السؤال.
  ref.invalidate(_favoritesProvider(branch));
  ref.invalidate(_wrongProvider(branch));
  ref.invalidate(_notesProvider(branch));
  ref.invalidate(_savedGoldenProvider(branch));
  ref.invalidate(_derivedGoldenProvider(branch));
  ref.invalidate(statsProvider(branch));
}

void _openByKey(BuildContext context, String questionKey) {
  final parts = questionKey.split(':');
  if (parts.length == 3) {
    context.push('/question/${parts[0]}/${parts[1]}/${parts[2]}');
  }
}

// ---------- المفضلة ----------

class _FavoritesTab extends ConsumerWidget {
  const _FavoritesTab({required this.branch});
  final Branch branch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_favoritesProvider(branch));
    return async.when(
      loading: () => const _TabLoading(),
      error: (e, _) => _TabError(
        message: 'تعذّر تحميل المفضلة.\n$e',
        onRetry: () => ref.invalidate(_favoritesProvider(branch)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return const _TabEmpty(
            icon: Icons.favorite_border,
            title: 'لا أسئلة مفضلة بعد',
            message:
                'علّم أي سؤال كمفضل من شاشة السؤال وسيظهر هنا لمراجعة سريعة.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final q = items[i];
            return _QuestionCard(
              question: q,
              onTap: () => _openQuestion(context, ref, branch, q),
              trailing: IconButton(
                tooltip: 'إزالة من المفضلة',
                icon: Icon(Icons.favorite,
                    color: Theme.of(context).colorScheme.error),
                onPressed: () async {
                  final store = ref.read(userStoreProvider);
                  await store.toggleFavorite(q);
                  ref.invalidate(_favoritesProvider(branch));
                  ref.invalidate(statsProvider(branch));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('أُزيل من المفضلة.'),
                      action: SnackBarAction(
                        label: 'تراجع',
                        onPressed: () async {
                          await store.toggleFavorite(q);
                          ref.invalidate(_favoritesProvider(branch));
                          ref.invalidate(statsProvider(branch));
                        },
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

// ---------- أخطائي ----------

class _WrongTab extends ConsumerWidget {
  const _WrongTab({required this.branch});
  final Branch branch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_wrongProvider(branch));
    return async.when(
      loading: () => const _TabLoading(),
      error: (e, _) => _TabError(
        message: 'تعذّر تحميل أخطائك.\n$e',
        onRetry: () => ref.invalidate(_wrongProvider(branch)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return const _TabEmpty(
            icon: Icons.celebration_outlined,
            title: 'لا أخطاء مسجلة',
            message:
                'الأسئلة التي تجيب عنها خطأ ستظهر هنا. أجب عنها صحيحة لاحقًا لتخرج من هذه القائمة.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                '${items.length} سؤالًا يحتاج مراجعة — افتح السؤال وأجب عنه صحيحة ليخرج من هنا.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final q = items[i];
                  return _QuestionCard(
                    question: q,
                    onTap: () => _openQuestion(context, ref, branch, q),
                    trailing: Icon(
                      Icons.replay_circle_filled_outlined,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

// ---------- ملاحظاتي ----------

class _NotesTab extends ConsumerWidget {
  const _NotesTab({required this.branch});
  final Branch branch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_notesProvider(branch));
    return async.when(
      loading: () => const _TabLoading(),
      error: (e, _) => _TabError(
        message: 'تعذّرت قراءة ملاحظاتك.\n$e',
        onRetry: () => ref.invalidate(_notesProvider(branch)),
      ),
      data: (items) {
        if (items.isEmpty) {
          return const _TabEmpty(
            icon: Icons.sticky_note_2_outlined,
            title: 'لا ملاحظات بعد',
            message:
                'اكتب ملاحظة على أي سؤال من شاشة السؤال، وستجمعها هنا للمراجعة.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final (q, note) = items[i];
            return _QuestionCard(
              question: q,
              onTap: () => _openQuestion(context, ref, branch, q),
              footer: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.sticky_note_2_outlined,
                        size: 18,
                        color:
                            Theme.of(context).colorScheme.onSecondaryContainer),
                    const SizedBox(width: 8),
                    Expanded(child: Text(note)),
                  ],
                ),
              ),
              trailing: PopupMenuButton<String>(
                tooltip: 'خيارات الملاحظة',
                onSelected: (v) {
                  if (v == 'edit') _editNote(context, ref, q, note);
                  if (v == 'delete') _deleteNote(context, ref, q);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('تحرير الملاحظة')),
                  PopupMenuItem(value: 'delete', child: Text('حذف الملاحظة')),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _editNote(
    BuildContext context,
    WidgetRef ref,
    QuestionItem q,
    String current,
  ) async {
    final controller = TextEditingController(text: current);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تحرير الملاحظة'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'اكتب ملاحظتك على هذا السؤال…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (saved == true) {
      // ملاحظة فارغة تعني حذفها.
      await ref.read(userStoreProvider).saveNote(q, controller.text.trim());
      ref.invalidate(_notesProvider(branch));
      ref.invalidate(statsProvider(branch));
    }
    controller.dispose();
  }

  Future<void> _deleteNote(
    BuildContext context,
    WidgetRef ref,
    QuestionItem q,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الملاحظة؟'),
        content: const Text('ستُحذف ملاحظتك على هذا السؤال نهائيًا.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(userStoreProvider).saveNote(q, '');
      ref.invalidate(_notesProvider(branch));
      ref.invalidate(statsProvider(branch));
    }
  }
}

// ---------- النقاط الذهبية ----------

class _GoldenTab extends ConsumerWidget {
  const _GoldenTab({required this.branch});
  final Branch branch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedAsync = ref.watch(_savedGoldenProvider(branch));
    final derivedAsync = ref.watch(_derivedGoldenProvider(branch));
    final theme = Theme.of(context);

    if (savedAsync.isLoading && derivedAsync.isLoading) {
      return const _TabLoading();
    }
    if (savedAsync.hasError && derivedAsync.hasError) {
      return _TabError(
        message: 'تعذّر تحميل النقاط الذهبية.\n${savedAsync.error}',
        onRetry: () {
          ref.invalidate(_savedGoldenProvider(branch));
          ref.invalidate(_derivedGoldenProvider(branch));
        },
      );
    }

    final saved = savedAsync.valueOrNull ?? const <GoldenCard>[];
    final derived = derivedAsync.valueOrNull ?? const <GoldenCard>[];

    if (saved.isEmpty && derived.isEmpty) {
      return const _TabEmpty(
        icon: Icons.auto_awesome_outlined,
        title: 'لا نقاط ذهبية بعد',
        message:
            'احفظ نقطة من شاشة السؤال لتظهر هنا. وستظهر أيضًا بطاقات مشتقة من شروحات قصيرة لأسئلة أجبتها صحيحة، موسومة صراحة بأنها مشتقة.',
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline,
                    color: theme.colorScheme.onSecondaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'المحفوظة بيدك أولًا. أما الموسومة «مشتقة من شرح» فهي '
                    'مأخوذة تلقائيًا من شرح سؤال أجبته صحيحًا، وليست محتوى ذهبيًا أصليًا.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (saved.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('محفوظة بيدي (${saved.length})',
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          for (final card in saved) ...[
            _GoldenCardTile(
              card: card,
              onTap: () => _openByKey(context, card.questionKey),
              trailing: IconButton(
                tooltip: 'حذف النقطة',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deleteGolden(context, ref, card),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
        if (derived.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('مشتقة من شروحات أجبتها صحيحة (${derived.length})',
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          for (final card in derived) ...[
            _GoldenCardTile(
              card: card,
              onTap: () => _openByKey(context, card.questionKey),
            ),
            const SizedBox(height: 10),
          ],
        ],
        if (derivedAsync.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  Future<void> _deleteGolden(
    BuildContext context,
    WidgetRef ref,
    GoldenCard card,
  ) async {
    final store = ref.read(userStoreProvider);
    await store.deleteGolden(card.questionKey);
    ref.invalidate(_savedGoldenProvider(branch));
    ref.invalidate(_derivedGoldenProvider(branch));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('حُذفت النقطة الذهبية.'),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () async {
            await store.saveGolden(card);
            ref.invalidate(_savedGoldenProvider(branch));
            ref.invalidate(_derivedGoldenProvider(branch));
          },
        ),
      ),
    );
  }
}

class _GoldenCardTile extends StatelessWidget {
  const _GoldenCardTile({required this.card, required this.onTap, this.trailing});

  final GoldenCard card;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.auto_awesome,
                      color: card.derived
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.tertiary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      card.title.isEmpty ? card.lessonName : card.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 8),
              Text(card.body, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    avatar: CircleAvatar(
                      backgroundColor: subjectColor(card.subjectName, brightness: Theme.of(context).brightness),
                      radius: 6,
                    ),
                    label: Text(card.subjectName),
                    visualDensity: VisualDensity.compact,
                  ),
                  Chip(
                    label: Text(card.lessonName),
                    visualDensity: VisualDensity.compact,
                  ),
                  Chip(
                    avatar: Icon(
                      card.derived
                          ? Icons.account_tree_outlined
                          : Icons.bookmark,
                      size: 16,
                    ),
                    label: Text(card.derived
                        ? 'مشتقة من شرح'
                        : 'محفوظة بيدي'),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- مشترك ----------

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.onTap,
    this.trailing,
    this.footer,
  });

  final QuestionItem question;
  final VoidCallback onTap;
  final Widget? trailing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: HtmlText(
                      html: question.titleHtml,
                      style: theme.textTheme.bodyLarge,
                      maxLines: 2,
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    avatar: CircleAvatar(
                      backgroundColor: subjectColor(question.subjectName, brightness: Theme.of(context).brightness),
                      radius: 6,
                    ),
                    label: Text(question.subjectName),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (question.path.isNotEmpty)
                    Chip(
                      avatar: const Icon(Icons.route_outlined, size: 16),
                      label: Text(question.path.join(' › ')),
                      visualDensity: VisualDensity.compact,
                    ),
                  if (question.examSessions.isNotEmpty)
                    Chip(
                      avatar: const Icon(Icons.school_outlined, size: 16),
                      label:
                          Text('دورة: ${question.examSessions.join('، ')}'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (footer != null) ...[
                const SizedBox(height: 12),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TabLoading extends StatelessWidget {
  const _TabLoading();

  @override
  Widget build(BuildContext context) =>
      const LoadingSkeleton(itemCount: 5);
}

class _TabEmpty extends StatelessWidget {
  const _TabEmpty({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: icon,
      title: title,
      message: message,
      actionLabel: 'ابدأ من الرئيسية',
      onAction: () => context.go('/home'),
    );
  }
}

class _TabError extends StatelessWidget {
  const _TabError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) =>
      ErrorState(message: message, onRetry: onRetry);
}
