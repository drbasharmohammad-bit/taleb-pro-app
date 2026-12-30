/// نظام تصميم «طالب برو» — هوية خاصة بنا: عنابي + ذهبي عتيق + عاجي.
///
/// القاعدة: لا ألوان خام خارج هذا الملف؛ الشاشات تستعمل أدوار
/// `Theme.of(context).colorScheme` و[AppTokens] فقط.
/// كل زوج (لون / لون فوقه) مضبوط ليجتاز تباين WCAG AA للنص العادي،
/// والوضع الداكن رمادي دافئ لا أسود نقي.
library;

import 'package:flutter/material.dart';

/// رموز التصميم: مسافات وأنصاف أقطار ومدد حركة موحّدة.
abstract final class AppTokens {
  // مسافات (سلم 4)
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 24;
  static const double spaceXxl = 32;

  /// حشوة الصفحة الأفقية الافتراضية.
  static const double pagePadding = 16;

  // أنصاف أقطار
  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 18;
  static const double radiusXl = 24;
  static const double radiusPill = 999;

  // مدد حركة
  static const Duration durationFast = Duration(milliseconds: 150);
  static const Duration durationNormal = Duration(milliseconds: 250);
  static const Duration durationSlow = Duration(milliseconds: 400);

  /// أدنى ارتفاع لهدف لمس مريح.
  static const double minTouchTarget = 48;
}

/// ألوان الهوية الخام — للاستعمال داخل هذا الملف فقط.
abstract final class _Brand {
  static const Color maroon = Color(0xFF5E1224);
  static const Color antiqueGold = Color(0xFFC2A059);
  static const Color ivory = Color(0xFFFAF6F0);
}

abstract final class AppTheme {
  static const String fontFamily = 'Tajawal';

  static ThemeData light() => _build(_lightScheme);
  static ThemeData dark() => _build(_darkScheme);

  // عنابي الهوية نفسه لونًا أساسيًا؛ الذهبي بصورته الخام لا يجتاز AA
  // نصًّا على العاجي، فالثانوي ذهبي مُعمَّق للقراءة والثالثي هو الذهبي
  // الخام للحشوات واللمسات (نصّه فوقه داكن).
  static const ColorScheme _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: _Brand.maroon,
    onPrimary: Color(0xFFFFF9F2),
    primaryContainer: Color(0xFFF3DEE3),
    onPrimaryContainer: Color(0xFF3D0A17),
    secondary: Color(0xFF7A5C28),
    onSecondary: Color(0xFFFFF9F2),
    secondaryContainer: Color(0xFFF0E3C8),
    onSecondaryContainer: Color(0xFF3A2A0C),
    tertiary: _Brand.antiqueGold,
    onTertiary: Color(0xFF2A1D05),
    tertiaryContainer: Color(0xFFF3E7CE),
    onTertiaryContainer: Color(0xFF3A2A0C),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF9DEDC),
    onErrorContainer: Color(0xFF410E0B),
    surface: _Brand.ivory,
    onSurface: Color(0xFF2B1A1E),
    onSurfaceVariant: Color(0xFF5C4A4F),
    surfaceContainerLowest: Color(0xFFFFFDF9),
    surfaceContainerLow: Color(0xFFF5EFE6),
    surfaceContainer: Color(0xFFEFE7DA),
    surfaceContainerHigh: Color(0xFFE8DCCB),
    surfaceContainerHighest: Color(0xFFE0D2BC),
    outline: Color(0xFF8A767C),
    outlineVariant: Color(0xFFD8C9C4),
    inverseSurface: Color(0xFF3A2A2E),
    onInverseSurface: Color(0xFFF7EDE8),
    inversePrimary: Color(0xFFE3A6B5),
    shadow: Color(0xFF2B1218),
    scrim: Color(0xFF000000),
  );

  // الداكن: رمادي دافئ مائل للعنابي، والعنابي يُفتَّح ليقرأ على السطح،
  // وحاويته تبقى عنابي الهوية نفسه.
  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFE3A6B5),
    onPrimary: Color(0xFF3D0A17),
    primaryContainer: Color(0xFF7A1E33),
    onPrimaryContainer: Color(0xFFF6DCE2),
    secondary: Color(0xFFD9BC7F),
    onSecondary: Color(0xFF33270C),
    secondaryContainer: Color(0xFF4A3A18),
    onSecondaryContainer: Color(0xFFF0DDB2),
    tertiary: _Brand.antiqueGold,
    onTertiary: Color(0xFF2A1D05),
    tertiaryContainer: Color(0xFF54401C),
    onTertiaryContainer: Color(0xFFEFDCB4),
    error: Color(0xFFF2B8B5),
    onError: Color(0xFF601410),
    errorContainer: Color(0xFF8C1D18),
    onErrorContainer: Color(0xFFF9DEDC),
    surface: Color(0xFF221D1E),
    onSurface: Color(0xFFEDE3DC),
    onSurfaceVariant: Color(0xFFCBB8B4),
    surfaceContainerLowest: Color(0xFF171314),
    surfaceContainerLow: Color(0xFF2A2425),
    surfaceContainer: Color(0xFF2F282A),
    surfaceContainerHigh: Color(0xFF3A3234),
    surfaceContainerHighest: Color(0xFF453C3E),
    outline: Color(0xFF9A858A),
    outlineVariant: Color(0xFF4A3E42),
    inverseSurface: Color(0xFFEDE3DC),
    onInverseSurface: Color(0xFF332A2C),
    inversePrimary: _Brand.maroon,
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
  );

  static ThemeData _build(ColorScheme scheme) {
    final textTheme = _textTheme(scheme);
    final isDark = scheme.brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      dividerColor: scheme.outlineVariant,
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _FadeSlidePageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: _FadeSlidePageTransitionsBuilder(),
          TargetPlatform.linux: _FadeSlidePageTransitionsBuilder(),
          TargetPlatform.fuchsia: _FadeSlidePageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        shadowColor: scheme.shadow.withOpacity(0.12),
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: scheme.onSurface, size: 24),
        actionsIconTheme: IconThemeData(color: scheme.onSurface, size: 24),
      ),
      cardTheme: CardTheme(
        color: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shadowColor: scheme.shadow.withOpacity(isDark ? 0.35 : 0.10),
        elevation: 1,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: scheme.onSurface.withOpacity(0.12),
          disabledForegroundColor: scheme.onSurface.withOpacity(0.38),
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.surfaceContainerLowest,
          foregroundColor: scheme.primary,
          surfaceTintColor: Colors.transparent,
          shadowColor: scheme.shadow.withOpacity(0.12),
          elevation: 1,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          disabledForegroundColor: scheme.onSurface.withOpacity(0.38),
          side: BorderSide(color: scheme.outline),
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          disabledForegroundColor: scheme.onSurface.withOpacity(0.38),
          minimumSize: const Size(48, AppTokens.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          textStyle: textTheme.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          minimumSize: const Size(
            AppTokens.minTouchTarget,
            AppTokens.minTouchTarget,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        hintStyle: textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        floatingLabelStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w700,
        ),
        helperStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        errorStyle: textTheme.bodySmall?.copyWith(color: scheme.error),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceLg,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          borderSide: BorderSide(
            color: scheme.onSurface.withOpacity(0.12),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        selectedColor: scheme.primaryContainer,
        disabledColor: scheme.onSurface.withOpacity(0.08),
        checkmarkColor: scheme.onPrimaryContainer,
        labelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        ),
        showCheckmark: true,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceLg,
          vertical: AppTokens.spaceXs,
        ),
        titleTextStyle: textTheme.titleMedium,
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        iconColor: scheme.onSurfaceVariant,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
            size: 24,
          );
        }),
      ),
      tabBarTheme: TabBarTheme(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        dividerColor: scheme.outlineVariant,
        labelStyle: textTheme.titleSmall,
        unselectedLabelStyle: textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: scheme.surfaceContainerLow,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppTokens.radiusXl),
          ),
        ),
        showDragHandle: true,
        dragHandleColor: scheme.outline,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        actionTextColor: scheme.inversePrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: scheme.surfaceContainerHighest,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.onPrimary;
          return scheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return scheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return scheme.outline;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(scheme.onPrimary),
        side: BorderSide(color: scheme.outline, width: 1.6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return scheme.onSurfaceVariant;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withOpacity(0.12),
        valueIndicatorColor: scheme.inverseSurface,
        valueIndicatorTextStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        textStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onInverseSurface,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        textStyle: textTheme.bodyLarge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        ),
      ),
    );
  }

  /// خط Tajawal بأحجام مدروسة لقراءة عربية طويلة: ارتفاع سطر سخي
  /// (العربية تحتاج أكثر من اللاتينية) وأوزان من المضمّن فقط
  /// (400/500/700/800).
  static TextTheme _textTheme(ColorScheme scheme) {
    TextStyle style(double size, FontWeight weight, double height) {
      return TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: scheme.onSurface,
      );
    }

    return TextTheme(
      displayLarge: style(34, FontWeight.w800, 1.35),
      displayMedium: style(30, FontWeight.w800, 1.35),
      displaySmall: style(26, FontWeight.w800, 1.4),
      headlineLarge: style(28, FontWeight.w800, 1.4),
      headlineMedium: style(24, FontWeight.w700, 1.4),
      headlineSmall: style(20, FontWeight.w700, 1.45),
      titleLarge: style(19, FontWeight.w700, 1.45),
      titleMedium: style(16.5, FontWeight.w700, 1.5),
      titleSmall: style(15, FontWeight.w700, 1.5),
      bodyLarge: style(16.5, FontWeight.w400, 1.6),
      bodyMedium: style(14.5, FontWeight.w400, 1.6),
      bodySmall: style(12.5, FontWeight.w400, 1.55),
      labelLarge: style(14.5, FontWeight.w700, 1.4),
      labelMedium: style(12.5, FontWeight.w500, 1.4),
      labelSmall: style(11.5, FontWeight.w500, 1.4),
    );
  }
}

/// انتقال صفحة ناعم: تلاشي مع انزلاق صاعد خفيف.
class _FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.025),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// ألوان المواد
// ---------------------------------------------------------------------------

/// زوج ألوان مادة: لون أمامي يقرأ على حاويته (AA) في الوضعين.
class _SubjectTone {
  const _SubjectTone(
    this.lightForeground,
    this.lightContainer,
    this.darkForeground,
    this.darkContainer,
  );

  final Color lightForeground;
  final Color lightContainer;
  final Color darkForeground;
  final Color darkContainer;
}

/// تدرجات هادئة متناسقة مع العنابي/الذهبي/العاجي — لا صارخة ولا صفراء.
const List<_SubjectTone> _subjectTones = [
  _SubjectTone(Color(0xFF7A1E33), Color(0xFFF5DFE4), Color(0xFFF0BCC8), Color(0xFF4A1420)),
  _SubjectTone(Color(0xFF14635D), Color(0xFFD9ECE9), Color(0xFF9AD3CC), Color(0xFF123B38)),
  _SubjectTone(Color(0xFF3D4E8A), Color(0xFFE0E4F2), Color(0xFFB4C0E8), Color(0xFF232C4E)),
  _SubjectTone(Color(0xFF55601F), Color(0xFFE8EBD6), Color(0xFFC6D194), Color(0xFF323A14)),
  _SubjectTone(Color(0xFF6B3A6E), Color(0xFFEEDFF0), Color(0xFFD9B4DC), Color(0xFF3E2140)),
  _SubjectTone(Color(0xFF96431F), Color(0xFFF6E3D8), Color(0xFFEDB794), Color(0xFF4A2412)),
  _SubjectTone(Color(0xFF2F5D7C), Color(0xFFDCE9F1), Color(0xFFA8CBE3), Color(0xFF1B3648)),
  _SubjectTone(Color(0xFF3E6B4F), Color(0xFFDEEBE1), Color(0xFFA9CFB5), Color(0xFF213E2C)),
  _SubjectTone(Color(0xFF8A4458), Color(0xFFF3E0E6), Color(0xFFE3B3C1), Color(0xFF47232E)),
  _SubjectTone(Color(0xFF75551F), Color(0xFFF0E6CF), Color(0xFFE0C68C), Color(0xFF42300F)),
];

/// تجزئة ثابتة عبر التشغيلات (String.hashCode غير مضمون الثبات).
int _stableHash(String seed) {
  var hash = 0x811c9dc5;
  for (final unit in seed.trim().codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  // خلط أخير حتى تتوزع أسماء المواد المتقاربة على درجات مختلفة.
  hash ^= hash >> 13;
  hash = (hash * 0x5bd1e995) & 0x7fffffff;
  hash ^= hash >> 15;
  return hash;
}

_SubjectTone _toneFor(String seed) =>
    _subjectTones[_stableHash(seed) % _subjectTones.length];

/// لون مادة مشتق حتميًا من اسمها (أو أي بذرة نصية).
///
/// من الشاشات يُفضَّل امتداد [SubjectColors] على ColorScheme لأنه
/// يراعي سطوع الثيم الحالي تلقائيًا؛ هذه الدالة للسياقات بلا ثيم.
Color subjectColor(String seed, {Brightness brightness = Brightness.light}) {
  final tone = _toneFor(seed);
  return brightness == Brightness.dark
      ? tone.darkForeground
      : tone.lightForeground;
}

/// خلفية حاوية لون المادة (للبطاقات والأفاتارات).
Color subjectContainer(
  String seed, {
  Brightness brightness = Brightness.light,
}) {
  final tone = _toneFor(seed);
  return brightness == Brightness.dark
      ? tone.darkContainer
      : tone.lightContainer;
}

/// امتداد ألوان المواد على ColorScheme — الاستعمال المفضل في الشاشات:
/// `Theme.of(context).colorScheme.subjectColor(subjectName)`.
extension SubjectColors on ColorScheme {
  /// لون المادة الأمامي (يقرأ على [subjectContainer] بتباين AA).
  Color subjectColor(String seed) =>
      subjectColorOf(seed, brightness: brightness);

  /// خلفية حاوية المادة.
  Color subjectContainer(String seed) =>
      subjectContainerOf(seed, brightness: brightness);
}

/// مرادفان صريحان حتى لا يلتبس اسم الامتداد بالدالة العليا.
Color subjectColorOf(String seed, {required Brightness brightness}) =>
    subjectColor(seed, brightness: brightness);

Color subjectContainerOf(String seed, {required Brightness brightness}) =>
    subjectContainer(seed, brightness: brightness);
