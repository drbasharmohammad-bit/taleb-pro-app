import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';
import '../design_system/widgets.dart';

/// شاشة الترحيب واختيار الصف/الفرع لأول مرة (وتُستخدم أيضًا لتغييره).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  Branch _selected = Branch.scientific;
  bool _saving = false;
  bool _loadedExisting = false;

  static const _order = [Branch.grade9, Branch.scientific, Branch.literary];

  IconData _iconFor(Branch branch) => switch (branch) {
        Branch.grade9 => Icons.school_outlined,
        Branch.scientific => Icons.science_outlined,
        Branch.literary => Icons.menu_book_outlined,
      };

  String _blurbFor(Branch branch) => switch (branch) {
        Branch.grade9 => 'أسئلة شهادة التعليم الأساسي بكل موادها، درسًا درسًا.',
        Branch.scientific => 'رياضيات وفيزياء وكيمياء وعلوم… بنك أسئلة كامل للفرع العلمي.',
        Branch.literary => 'عربي وفلسفة وتاريخ وجغرافيا… بنك أسئلة كامل للفرع الأدبي.',
      };

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  /// إن كان الطالب اختار فرعًا من قبل نبدأ منه بدل الافتراضي.
  Future<void> _loadExisting() async {
    try {
      final saved = await ref.read(userStoreProvider).getSetting('branch');
      if (!mounted || saved == null) return;
      setState(() {
        _selected = Branch.fromId(saved);
        _loadedExisting = true;
      });
    } catch (_) {
      // اختيار افتراضي يكفي؛ الحفظ عند المتابعة هو المهم.
    }
  }

  Future<void> _continue() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final store = ref.read(userStoreProvider);
      await store.setSetting('branch', _selected.id);
      await store.setSetting('onboarded', '1');
      ref.read(selectedBranchProvider.notifier).state = _selected;
      if (!mounted) return;
      context.go('/home');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر حفظ اختيارك، حاول مرة أخرى.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
              children: [
                FadeSlideIn(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          Icons.auto_stories_outlined,
                          size: 38,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'أهلًا بك في طالب برو',
                        style: theme.textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'بنك أسئلة التاسع والبكالوريا بفرعيها، يعمل دون اتصال، '
                        'مع شرح لكل سؤال وتتبّع لتقدّمك وأخطائك.',
                        style: theme.textTheme.bodyLarge
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        _loadedExisting ? 'فرعك الحالي — بدّله إن شئت' : 'اختر صفّك لنبدأ',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                for (final branch in _order) ...[
                  FadeSlideIn(child: _branchCard(context, branch)),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 12),
                ProButton(
                  label: _saving ? 'جارٍ الحفظ…' : 'ابدأ الدراسة',
                  icon: Icons.play_arrow,
                  onPressed: _saving ? null : _continue,
                ),
                const SizedBox(height: 12),
                Text(
                  'يمكنك تبديل الفرع في أي وقت من الشاشة الرئيسية، '
                  'وتقدّمك في كل فرع يبقى محفوظًا على جهازك.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _branchCard(BuildContext context, Branch branch) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = branch == _selected;

    return ProCard(
      padding: EdgeInsets.zero,
      onTap: _saving ? null : () => setState(() => _selected = branch),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
          color: selected ? scheme.primaryContainer.withValues(alpha: 0.35) : null,
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: selected ? scheme.primary : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                _iconFor(branch),
                size: 30,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    branch.title,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    branch.subtitle,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _blurbFor(branch),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? scheme.primary : scheme.outline,
              size: 28,
            ),
          ],
        ),
      ),
    );
  }
}
