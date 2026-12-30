/// مكونات واجهة «طالب برو» المشتركة.
///
/// كل الألوان من أدوار الثيم فقط (لا لون خام هنا)، والمسافات وأنصاف
/// الأقطار من [AppTokens]. البطاقات نظيفة بظل خفيف بلا إطارات ملونة.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

// ---------------------------------------------------------------------------
// بطاقة
// ---------------------------------------------------------------------------

/// بطاقة نظيفة بظل خفيف؛ قابلة للمس إن مرّرت [onTap].
class ProCard extends StatelessWidget {
  const ProCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppTokens.spaceLg),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(AppTokens.radiusLg);
    final content = Padding(padding: padding, child: child);
    return Material(
      color: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shadowColor: scheme.shadow.withOpacity(
        scheme.brightness == Brightness.dark ? 0.35 : 0.10,
      ),
      elevation: 1,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, borderRadius: radius, child: content),
    );
  }
}

// ---------------------------------------------------------------------------
// زر
// ---------------------------------------------------------------------------

/// زر أساسي: ممتلئ بالعنابي افتراضيًا، أو محدّد الإطار عند [filled] false.
class ProButton extends StatelessWidget {
  const ProButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.filled = true,
    this.expanded = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool filled;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final button = filled
        ? (icon == null
            ? FilledButton(onPressed: onPressed, child: Text(label))
            : FilledButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: 20),
                label: Text(label),
              ))
        : (icon == null
            ? OutlinedButton(onPressed: onPressed, child: Text(label))
            : OutlinedButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: 20),
                label: Text(label),
              ));
    if (!expanded) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

// ---------------------------------------------------------------------------
// ترويسة قسم
// ---------------------------------------------------------------------------

/// عنوان قسم مع وصف اختياري وإجراء جانبي («عرض الكل» مثلًا).
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: AppTokens.spaceXs),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// حالة فارغة / حالة خطأ
// ---------------------------------------------------------------------------

/// حالة فارغة ودودة: أيقونة في دائرة هادئة، عنوان، رسالة، إجراء اختياري.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 36, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: AppTokens.spaceLg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppTokens.spaceXl),
              ProButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// حالة خطأ مع زر إعادة محاولة.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cloud_off_outlined,
                size: 36,
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: AppTokens.spaceLg),
            Text(
              'تعذّر التحميل',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppTokens.spaceSm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppTokens.spaceXl),
              ProButton(
                label: 'إعادة المحاولة',
                icon: Icons.refresh,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// هيكل تحميل نابض
// ---------------------------------------------------------------------------

/// هياكل نابضة أثناء التحميل — بلا حزم خارجية، نبض لوني هادئ.
class LoadingSkeleton extends StatefulWidget {
  const LoadingSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  State<LoadingSkeleton> createState() => _LoadingSkeletonState();
}

class _LoadingSkeletonState extends State<LoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'جارٍ التحميل',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = reduceMotion ? 0.5 : _controller.value;
          final block = Color.lerp(
            scheme.surfaceContainer,
            scheme.surfaceContainerHighest,
            t,
          )!;
          return ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppTokens.pagePadding),
            itemCount: widget.itemCount,
            separatorBuilder: (_, __) =>
                const SizedBox(height: AppTokens.spaceMd),
            itemBuilder: (context, index) => _SkeletonCard(block: block),
          );
        },
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({required this.block});

  final Color block;

  Widget _bar(double widthFactor, double height) {
    return FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: block,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppTokens.spaceLg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: block,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          const SizedBox(width: AppTokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(0.62, 16),
                const SizedBox(height: AppTokens.spaceSm),
                _bar(0.38, 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// حقل بحث
// ---------------------------------------------------------------------------

/// حقل بحث بأيقونة وزر مسح يظهر عند وجود نص.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    this.controller,
    this.hint = 'ابحث…',
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  TextEditingController? _ownController;

  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());

  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        return TextField(
          controller: _controller,
          autofocus: widget.autofocus,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'مسح',
                    onPressed: () {
                      _controller.clear();
                      widget.onChanged?.call('');
                    },
                  ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// حلقة تقدّم
// ---------------------------------------------------------------------------

/// حلقة تقدّم بالنسبة (0..1) مع نص مركزي؛ بلا نص تُعرض النسبة المئوية.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 64,
    this.label,
  });

  /// نسبة الإنجاز من 0 إلى 1 (تُقصّ ضمن المجال).
  final double value;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clamped = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final text = label ?? '${(clamped * 100).round()}٪';
    return Semantics(
      label: 'التقدم $text',
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: clamped,
              strokeWidth: size * 0.09,
              color: scheme.primary,
              backgroundColor: scheme.surfaceContainerHighest,
              strokeCap: StrokeCap.round,
            ),
            Center(
              child: Text(
                text,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: size * 0.24,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// شارة إحصائية
// ---------------------------------------------------------------------------

/// شارة إحصائية صغيرة: أيقونة + قيمة بارزة + وصف.
class StatChip extends StatelessWidget {
  const StatChip({
    super.key,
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
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceSm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: AppTokens.spaceSm),
          Text(value, style: theme.textTheme.titleSmall),
          const SizedBox(width: AppTokens.spaceXs),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// أفاتار مادة
// ---------------------------------------------------------------------------

/// أفاتار مادة: أيقونة معروفة للمادة أو حرفها الأول، بلون مشتق من الاسم.
class SubjectAvatar extends StatelessWidget {
  const SubjectAvatar({
    super.key,
    required this.name,
    this.size = 52,
  });

  final String name;
  final double size;

  static const Map<String, IconData> _knownIcons = {
    'رياضيات': Icons.calculate_outlined,
    'فيزياء': Icons.science_outlined,
    'كيمياء': Icons.biotech_outlined,
    'أحياء': Icons.eco_outlined,
    'علوم': Icons.eco_outlined,
    'عربي': Icons.menu_book_outlined,
    'لغة عربية': Icons.menu_book_outlined,
    'إنجليزي': Icons.language_outlined,
    'انكليزي': Icons.language_outlined,
    'فرنسي': Icons.translate_outlined,
    'تاريخ': Icons.history_edu_outlined,
    'جغرافيا': Icons.public_outlined,
    'جغرافية': Icons.public_outlined,
    'فلسفة': Icons.psychology_outlined,
    'ديانة': Icons.mosque_outlined,
    'تربية دينية': Icons.mosque_outlined,
    'وطنية': Icons.flag_outlined,
    'معلوماتية': Icons.computer_outlined,
    'حاسوب': Icons.computer_outlined,
    'رسم': Icons.palette_outlined,
    'موسيقى': Icons.music_note_outlined,
    'رياضة': Icons.sports_soccer_outlined,
  };

  IconData? get _icon {
    final normalized = name.trim();
    for (final entry in _knownIcons.entries) {
      if (normalized.contains(entry.key)) return entry.value;
    }
    return null;
  }

  String get _letter {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '؟';
    return String.fromCharCode(trimmed.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = scheme.subjectColor(name);
    final icon = _icon;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.subjectContainer(name),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, size: size * 0.5, color: foreground)
          : Text(
              _letter,
              style: theme.textTheme.titleLarge?.copyWith(
                color: foreground,
                fontSize: size * 0.42,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// حركة دخول
// ---------------------------------------------------------------------------

/// دخول ناعم: تلاشي مع انزلاق صاعد خفيف، بتأخير اختياري للتتابع.
/// يحترم إعداد تقليل الحركة في النظام.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppTokens.durationSlow,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      return;
    }
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _timer ??= Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) {
        return Opacity(
          opacity: curved.value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - curved.value)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
