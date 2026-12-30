import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/models.dart';
import 'data/providers.dart';
import 'design_system/theme.dart';
import 'router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  // إقلاع خفيف: تهيئة القاعدة وقراءة الإعدادات فقط، المحتوى يُحمَّل عند الحاجة.
  final store = container.read(userStoreProvider);
  await store.init();
  final branchId = await store.getSetting('branch');
  if (branchId != null) {
    container.read(selectedBranchProvider.notifier).state = Branch.fromId(branchId);
  }
  final theme = await store.getSetting('theme_mode');
  container.read(themeModeProvider.notifier).state = switch (theme) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  final scale = double.tryParse(await store.getSetting('font_scale') ?? '');
  if (scale != null && scale >= 0.85 && scale <= 1.4) {
    container.read(fontScaleProvider.notifier).state = scale;
  }
  runApp(UncontrolledProviderScope(container: container, child: const TalebProApp()));
}

class TalebProApp extends ConsumerWidget {
  const TalebProApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final fontScale = ref.watch(fontScaleProvider);
    return MaterialApp.router(
      title: 'طالب برو',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: appRouter,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(fontScale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
