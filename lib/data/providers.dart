import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import 'content_repository.dart';
import 'contracts.dart';
import 'user_store.dart';

/// مصدر محتوى الفروع من الأصول المضغوطة (فرع واحد نشط بالذاكرة).
final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => AssetContentRepository(),
);

/// مخزن حالة الطالب: SQLite على المنصات الأصلية، وذاكرة لمعاينة الويب.
final userStoreProvider = Provider<UserStore>((ref) => createUserStore());

/// بيانات فرع كاملة (شجرة المواد وأسئلتها ونصوصها)، تُحمَّل عند أول طلب.
final branchDataProvider = FutureProvider.family<BranchData, Branch>(
  (ref, branch) => ref.watch(contentRepositoryProvider).loadBranch(branch),
);

/// الفرع المختار حاليًا؛ يُستعاد من الإعدادات عند الإقلاع.
final selectedBranchProvider = StateProvider<Branch>(
  (ref) => Branch.scientific,
);

/// وضع المظهر؛ يُستعاد من الإعدادات عند الإقلاع.
final themeModeProvider = StateProvider<ThemeMode>(
  (ref) => ThemeMode.system,
);

/// معامل تكبير خط القراءة (1.0 هو الحجم الافتراضي).
final fontScaleProvider = StateProvider<double>((ref) => 1.0);

/// إحصاءات دراسة فرع؛ autoDispose حتى تُعاد قراءتها طازجة عند كل عرض.
final statsProvider = FutureProvider.autoDispose.family<StudyStats, Branch>(
  (ref, branch) => ref.watch(userStoreProvider).stats(branch),
);
