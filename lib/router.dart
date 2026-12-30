import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/attempts_screen.dart';
import 'features/downloads_screen.dart';
import 'features/exam_screen.dart';
import 'features/home_screen.dart';
import 'features/library_screen.dart';
import 'features/onboarding_screen.dart';
import 'features/search_screen.dart';
import 'features/session_screen.dart';
import 'features/settings_screen.dart';
import 'features/stats_screen.dart';
import 'features/subjects_screen.dart';
import 'features/tree_screen.dart';

final _shellKey = GlobalKey<NavigatorState>();

/// راوتر واحد بمسارات مسماة وروابط عميقة، ورصيف تنقل سفلي للأقسام الرئيسية.
final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (_, __) => const OnboardingScreen()),
    ShellRoute(
      navigatorKey: _shellKey,
      builder: (context, state, child) => _ShellScaffold(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/subjects', builder: (_, __) => const SubjectsScreen()),
        GoRoute(path: '/search', builder: (_, __) => const SearchScreen()),
        GoRoute(path: '/library', builder: (_, __) => const LibraryScreen()),
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      ],
    ),
    GoRoute(
      path: '/tree/:branch/:categoryId',
      builder: (_, state) => TreeScreen(
        branchId: state.pathParameters['branch']!,
        categoryId: int.parse(state.pathParameters['categoryId']!),
      ),
    ),
    GoRoute(
      path: '/session/:branch/:categoryId/:mode',
      builder: (_, state) => SessionScreen(
        branchId: state.pathParameters['branch']!,
        categoryId: int.parse(state.pathParameters['categoryId']!),
        mode: state.pathParameters['mode'] ?? 'study',
      ),
    ),
    GoRoute(
      path: '/question/:branch/:categoryId/:questionId',
      builder: (_, state) => QuestionDetailScreen(
        branchId: state.pathParameters['branch']!,
        categoryId: int.parse(state.pathParameters['categoryId']!),
        questionId: int.parse(state.pathParameters['questionId']!),
      ),
    ),
    GoRoute(
      path: '/exam/:branch/:categoryId',
      builder: (_, state) => ExamScreen(
        branchId: state.pathParameters['branch']!,
        categoryId: int.parse(state.pathParameters['categoryId']!),
      ),
    ),
    GoRoute(
      path: '/exam-result/:attemptId',
      builder: (_, state) =>
          ExamResultScreen(attemptId: int.parse(state.pathParameters['attemptId']!)),
    ),
    GoRoute(path: '/golden', builder: (_, __) => const LibraryScreen(initialTab: 3)),
    GoRoute(path: '/stats', builder: (_, __) => const StatsScreen()),
    GoRoute(path: '/downloads', builder: (_, __) => const DownloadsScreen()),
    GoRoute(path: '/attempts', builder: (_, __) => const AttemptsScreen()),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('طالب برو')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.explore_off_outlined, size: 56),
            const SizedBox(height: 16),
            const Text('هذه الصفحة غير موجودة', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => context.go('/home'), child: const Text('إلى الرئيسية')),
          ],
        ),
      ),
    ),
  ),
);

class _ShellScaffold extends StatelessWidget {
  const _ShellScaffold({required this.location, required this.child});
  final String location;
  final Widget child;

  static const _tabs = [
    ('/home', Icons.home_outlined, Icons.home, 'الرئيسية'),
    ('/subjects', Icons.menu_book_outlined, Icons.menu_book, 'المواد'),
    ('/search', Icons.search_outlined, Icons.search, 'بحث'),
    ('/library', Icons.bookmark_border, Icons.bookmark, 'مكتبتي'),
    ('/settings', Icons.settings_outlined, Icons.settings, 'الإعدادات'),
  ];

  @override
  Widget build(BuildContext context) {
    final index = _tabs.indexWhere((t) => location.startsWith(t.$1));
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 0 ? 0 : index,
        onDestinationSelected: (i) => context.go(_tabs[i].$1),
        destinations: [
          for (final t in _tabs)
            NavigationDestination(
              icon: Icon(t.$2),
              selectedIcon: Icon(t.$3),
              label: t.$4,
            ),
        ],
      ),
    );
  }
}
