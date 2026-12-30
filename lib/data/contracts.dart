import '../core/models.dart';

/// مصدر المحتوى المحلي: يقرأ أصول البيانات المضغوطة مرة واحدة لكل فرع
/// ويحتفظ بها بالذاكرة بسقف واضح (فرع واحد نشط + إخلاء عند تبديل الفرع).
abstract class ContentRepository {
  Future<BranchData> loadBranch(Branch branch);
  Future<bool> hasRealData(Branch branch);
}

/// مخزن حالة الطالب المحلي (SQLite): مصدر الحقيقة الوحيد لتقدمه.
/// كل كتابة تُسجَّل أيضًا كعملية معلّقة جاهزة لمزامنة مستقبلية.
abstract class UserStore {
  Future<void> init();

  // الإعدادات والجلسة
  Future<String?> getSetting(String key);
  Future<void> setSetting(String key, String value);
  Future<Map<String, dynamic>?> getSession(String key);
  Future<void> setSession(String key, Map<String, dynamic> value);
  Future<void> clearSession(String key);

  // التقدم وأخطائي
  Future<void> recordAnswer(QuestionItem q, {required bool correct});
  Future<Set<String>> answeredKeys(Branch branch);
  Future<List<QuestionItem>> wrongQuestions(Branch branch);
  Future<int> answeredCountInCategory(Branch branch, int categoryId);

  // المفضلة والملاحظات
  Future<bool> isFavorite(String questionKey);
  Future<void> toggleFavorite(QuestionItem q);
  Future<List<QuestionItem>> favorites(Branch branch);
  Future<String?> noteFor(String questionKey);
  Future<void> saveNote(QuestionItem q, String note);
  Future<List<(QuestionItem, String)>> notes(Branch branch);

  // النقاط الذهبية المحفوظة بيد الطالب
  Future<void> saveGolden(GoldenCard card);
  Future<void> deleteGolden(String questionKey);
  Future<List<GoldenCard>> savedGolden(Branch branch);

  // الامتحانات
  Future<int> saveAttempt(ExamAttempt attempt);
  Future<List<ExamAttempt>> attempts(Branch branch, {int limit = 50});
  Future<ExamAttempt?> attemptById(int id);

  // إحصاءات وعمليات معلّقة
  Future<StudyStats> stats(Branch branch);
  Future<int> pendingOpsCount();
}
