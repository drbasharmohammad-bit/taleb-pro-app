import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models.dart';
import '../data/providers.dart';

// مفاتيح الإعدادات المحفوظة محليًا عبر userStore.setSetting.
const String kSettingBranch = 'branch'; // نفس مفتاح الإقلاع في main
const String kSettingThemeMode = 'theme_mode';
const String kSettingFontScale = 'font_scale';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  // القيم المحفوظة تُقرأ عند إقلاع التطبيق وتُهيّئ المزوّدات؛
  // هنا نعرضها ونحفظ أي تغيير جديد فورًا.

  Future<void> _persist(String key, String value) async {
    try {
      await ref.read(userStoreProvider).setSetting(key, value);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('طُبّق التغيير الآن لكن تعذّر حفظه لما بعد إعادة التشغيل.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final branch = ref.watch(selectedBranchProvider);
    final themeMode = ref.watch(themeModeProvider);
    final fontScale = ref.watch(fontScaleProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionTitle(
                    icon: Icons.school_outlined,
                    title: 'الفرع الدراسي',
                  ),
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < Branch.values.length; i++) ...[
                          RadioListTile<Branch>(
                            value: Branch.values[i],
                            groupValue: branch,
                            title: Text(Branch.values[i].title),
                            subtitle: Text(Branch.values[i].subtitle),
                            onChanged: (b) {
                              if (b == null) return;
                              ref
                                  .read(selectedBranchProvider.notifier)
                                  .state = b;
                              _persist(kSettingBranch, b.id);
                            },
                          ),
                          if (i < Branch.values.length - 1)
                            const Divider(height: 1, indent: 16, endIndent: 16),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'تبديل الفرع لا يحذف تقدمك؛ لكل فرع تقدمه ومفضلته وملاحظاته الخاصة.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle(
                    icon: Icons.brightness_6_outlined,
                    title: 'المظهر',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.system,
                            icon: Icon(Icons.brightness_auto_outlined),
                            label: Text('النظام'),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined),
                            label: Text('فاتح'),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined),
                            label: Text('داكن'),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (s) {
                          final mode = s.first;
                          ref.read(themeModeProvider.notifier).state = mode;
                          _persist(kSettingThemeMode, mode.name);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle(
                    icon: Icons.format_size,
                    title: 'حجم الخط',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Text('أ', style: TextStyle(fontSize: 14)),
                              Expanded(
                                child: Slider(
                                  value: fontScale.clamp(0.85, 1.4),
                                  min: 0.85,
                                  max: 1.4,
                                  divisions: 11,
                                  label: '${(fontScale * 100).round()}%',
                                  onChanged: (v) => ref
                                      .read(fontScaleProvider.notifier)
                                      .state = v,
                                  onChangeEnd: (v) =>
                                      _persist(kSettingFontScale, '$v'),
                                ),
                              ),
                              const Text('أ', style: TextStyle(fontSize: 24)),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 52,
                                child: Text(
                                  '${(fontScale * 100).round()}%',
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border:
                                  Border.all(color: scheme.outlineVariant),
                            ),
                            child: Text(
                              'معاينة: هكذا سيظهر نص السؤال والشرح بهذا الحجم.',
                              style: TextStyle(
                                fontSize: 16 * fontScale,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                              onPressed: () {
                                ref.read(fontScaleProvider.notifier).state =
                                    1.0;
                                _persist(kSettingFontScale, '1.0');
                              },
                              icon: const Icon(Icons.restart_alt),
                              label: const Text('الحجم الافتراضي'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle(
                    icon: Icons.apps_outlined,
                    title: 'أقسام سريعة',
                  ),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.local_library_outlined),
                          title: const Text('مكتبتي'),
                          subtitle: const Text(
                              'المفضلة وأخطائي وملاحظاتي والنقاط الذهبية'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.push('/library'),
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(Icons.bar_chart_outlined),
                          title: const Text('إحصاءاتي'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.push('/stats'),
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(Icons.history),
                          title: const Text('سجل المحاولات'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.push('/attempts'),
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(Icons.offline_bolt_outlined),
                          title: const Text('التنزيلات والأوفلاين'),
                          subtitle: const Text(
                              'حالة المحتوى المحلي والعمليات المعلّقة'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.push('/downloads'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle(
                    icon: Icons.storage_outlined,
                    title: 'بياناتي',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تقدمك محفوظ محليًا على هذا الجهاز. '
                            'إعادة تعيين التقدم بالكامل غير متاحة في هذا الإصدار '
                            'حفاظًا على بياناتك من الحذف الجماعي بالخطأ؛ '
                            'يمكنك حذف المفضلة والملاحظات والنقاط الذهبية فرديًا من مكتبتي.',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => context.push('/library'),
                            icon: const Icon(Icons.local_library_outlined),
                            label: const Text('إدارة بياناتي في المكتبة'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle(
                    icon: Icons.info_outline,
                    title: 'حول التطبيق',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: scheme.primary,
                                child: Icon(Icons.school,
                                    color: scheme.onPrimary),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('طالب برو',
                                        style: theme.textTheme.titleLarge),
                                    Text(
                                      'أسئلة التاسع والبكالوريا — أوفلاين أولًا',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Chip(
                                label: Text('الإصدار 1.0.0'),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'حدود هذا الإصدار بصراحة:',
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          const _LimitRow(
                            icon: Icons.record_voice_over_outlined,
                            text:
                                'النطق الصوتي ونطق النصوص غير متاحين بعد؛ يأتيان في مرحلة تالية.',
                          ),
                          const _LimitRow(
                            icon: Icons.workspace_premium_outlined,
                            text:
                                'لا اشتراك مدفوع ولا تفعيل في هذا الإصدار؛ المحتوى المتاح يعمل كما هو.',
                          ),
                          const _LimitRow(
                            icon: Icons.notifications_off_outlined,
                            text:
                                'لا إشعارات تذكير بعد؛ لن يصلك أي تنبيه من التطبيق حاليًا.',
                          ),
                          const _LimitRow(
                            icon: Icons.cloud_off_outlined,
                            text:
                                'لا حساب ولا مزامنة سحابية بعد؛ تقدمك على هذا الجهاز فقط، '
                                'والعمليات المعلّقة جاهزة لمزامنة مستقبلية.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(title, style: theme.textTheme.titleLarge),
        ],
      ),
    );
  }
}

class _LimitRow extends StatelessWidget {
  const _LimitRow({required this.icon, required this.text});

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
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
