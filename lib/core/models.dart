/// نماذج المجال الأساسية — كودنا نحن، بلا أي اعتماد على واجهة أو قاعدة.
library;

enum Branch {
  scientific('scientific', 'بكالوريا علمي', 'الصف الثالث الثانوي — الفرع العلمي'),
  literary('literary', 'بكالوريا أدبي', 'الصف الثالث الثانوي — الفرع الأدبي'),
  grade9('grade9', 'الصف التاسع', 'شهادة التعليم الأساسي');

  const Branch(this.id, this.title, this.subtitle);
  final String id;
  final String title;
  final String subtitle;

  static Branch fromId(String id) =>
      Branch.values.firstWhere((b) => b.id == id, orElse: () => Branch.scientific);
}

class CategoryNode {
  const CategoryNode({
    required this.id,
    required this.name,
    required this.type,
    required this.questionsCount,
    this.children = const [],
  });

  final int id;
  final String name;

  /// SUBJECT | CATEGORY | QUESTIONS | GOLDEN
  final String type;
  final int questionsCount;
  final List<CategoryNode> children;

  bool get isLeaf => children.isEmpty;
  bool get hasQuestions => questionsCount > 0;

  factory CategoryNode.fromJson(Map<String, dynamic> j) => CategoryNode(
        id: (j['id'] as num).toInt(),
        name: j['name'] as String? ?? '',
        type: j['type'] as String? ?? 'CATEGORY',
        questionsCount: (j['count'] as num?)?.toInt() ?? 0,
        children: ((j['children'] as List?) ?? const [])
            .map((e) => CategoryNode.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );

  CategoryNode? find(int target) {
    if (id == target) return this;
    for (final c in children) {
      final hit = c.find(target);
      if (hit != null) return hit;
    }
    return null;
  }
}

class AnswerItem {
  const AnswerItem({required this.id, required this.titleHtml, required this.correct});
  final int id;
  final String titleHtml;
  final bool correct;

  factory AnswerItem.fromJson(Map<String, dynamic> j) => AnswerItem(
        id: (j['id'] as num).toInt(),
        titleHtml: j['title'] as String? ?? '',
        correct: j['correct'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {'id': id, 'title': titleHtml, 'correct': correct};
}

enum QuestionStyle { chooseCorrect, chooseIncorrect, reveal, unknown }

QuestionStyle styleFromString(String? s) => switch (s) {
      'CHOOSE_CORRECT' => QuestionStyle.chooseCorrect,
      'CHOOSE_INCORRECT' => QuestionStyle.chooseIncorrect,
      'REVEAL' => QuestionStyle.reveal,
      _ => QuestionStyle.unknown,
    };

class QuestionItem {
  const QuestionItem({
    required this.key,
    required this.questionId,
    required this.branch,
    required this.categoryId,
    required this.subjectName,
    required this.path,
    required this.titleHtml,
    required this.explanationHtml,
    required this.style,
    required this.answers,
    this.examSessions = const [],
    this.passageId,
  });

  /// مفتاح فريد للموضع: branch:categoryId:questionId
  final String key;
  final int questionId;
  final Branch branch;
  final int categoryId;
  final String subjectName;
  final List<String> path;
  final String titleHtml;
  final String explanationHtml;
  final QuestionStyle style;
  final List<AnswerItem> answers;
  final List<String> examSessions;
  final int? passageId;

  bool get isReveal => style == QuestionStyle.reveal || answers.length <= 1;
  AnswerItem? get correctAnswer {
    for (final a in answers) {
      if (a.correct) return a;
    }
    return null;
  }

  String get lessonName => path.isEmpty ? subjectName : path.last;

  Map<String, dynamic> toJson() => {
        'key': key,
        'questionId': questionId,
        'branch': branch.id,
        'categoryId': categoryId,
        'subjectName': subjectName,
        'path': path,
        'title': titleHtml,
        'exp': explanationHtml,
        'style': style.name,
        'sessions': examSessions,
        'passageId': passageId,
        'answers': answers.map((a) => a.toJson()).toList(),
      };

  factory QuestionItem.fromJson(Map<String, dynamic> j) => QuestionItem(
        key: j['key'] as String,
        questionId: (j['questionId'] as num).toInt(),
        branch: Branch.fromId(j['branch'] as String),
        categoryId: (j['categoryId'] as num).toInt(),
        subjectName: j['subjectName'] as String? ?? '',
        path: ((j['path'] as List?) ?? const []).map((e) => '$e').toList(),
        titleHtml: j['title'] as String? ?? '',
        explanationHtml: j['exp'] as String? ?? '',
        style: QuestionStyle.values.firstWhere(
          (s) => s.name == j['style'],
          orElse: () => QuestionStyle.unknown,
        ),
        examSessions: ((j['sessions'] as List?) ?? const []).map((e) => '$e').toList(),
        passageId: (j['passageId'] as num?)?.toInt(),
        answers: ((j['answers'] as List?) ?? const [])
            .map((e) => AnswerItem.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

class Passage {
  const Passage({required this.id, required this.title, required this.paragraphs, this.glossary = const {}});
  final int id;
  final String title;
  final List<String> paragraphs;
  final Map<String, String> glossary;
}

class BranchData {
  const BranchData({
    required this.branch,
    required this.subjects,
    required this.questionsByCategory,
    required this.passages,
    required this.totalQuestions,
    required this.isDemo,
    required this.assetBytes,
  });

  final Branch branch;
  final List<CategoryNode> subjects;

  /// categoryId -> أسئلة ذلك الدرس بترتيبها
  final Map<int, List<QuestionItem>> questionsByCategory;
  final Map<int, Passage> passages;
  final int totalQuestions;
  final bool isDemo;
  final int assetBytes;

  CategoryNode? findCategory(int id) {
    for (final s in subjects) {
      final hit = s.find(id);
      if (hit != null) return hit;
    }
    return null;
  }

  /// كل الأسئلة تحت عقدة (درسًا كانت أو وحدة أو مادة كاملة).
  List<QuestionItem> questionsUnder(CategoryNode node) {
    final out = <QuestionItem>[];
    void walk(CategoryNode n) {
      out.addAll(questionsByCategory[n.id] ?? const []);
      for (final c in n.children) {
        walk(c);
      }
    }

    walk(node);
    return out;
  }

  Iterable<QuestionItem> get allQuestions =>
      questionsByCategory.values.expand((e) => e);
}

class ExamAttempt {
  const ExamAttempt({
    this.id,
    required this.branch,
    required this.categoryId,
    required this.title,
    required this.total,
    required this.correct,
    required this.startedAt,
    required this.finishedAt,
    required this.durationSeconds,
    required this.answers,
  });

  final int? id;
  final Branch branch;
  final int categoryId;
  final String title;
  final int total;
  final int correct;
  final DateTime startedAt;
  final DateTime finishedAt;
  final int durationSeconds;

  /// questionKey -> answerId المختار (أو -1 بلا جواب)
  final Map<String, int> answers;

  double get percent => total == 0 ? 0 : correct / total;
}

class GoldenCard {
  const GoldenCard({
    required this.questionKey,
    required this.branch,
    required this.subjectName,
    required this.lessonName,
    required this.title,
    required this.body,
    required this.createdAt,
    this.derived = false,
  });

  final String questionKey;
  final Branch branch;
  final String subjectName;
  final String lessonName;
  final String title;
  final String body;
  final DateTime createdAt;

  /// مشتقة تلقائيًا من شرح سؤال، لا محفوظة بيد الطالب.
  final bool derived;
}

class StudyStats {
  const StudyStats({
    required this.answered,
    required this.correct,
    required this.wrong,
    required this.favorites,
    required this.notes,
    required this.exams,
    required this.bestExamPercent,
  });

  final int answered;
  final int correct;
  final int wrong;
  final int favorites;
  final int notes;
  final int exams;
  final double bestExamPercent;

  double get accuracy => answered == 0 ? 0 : correct / answered;
}
