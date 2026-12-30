import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:taleb_pro/core/models.dart';
import 'package:taleb_pro/data/content_repository.dart';
import 'package:taleb_pro/data/user_store.dart';

/// JSON صغير بصيغة ملف الفرع كما يولّدها tool/build_data.py:
/// مادة واحدة بوحدة ودرسين، ودرس ثانٍ بمادة أخرى، ونص مرافق.
Map<String, dynamic> sampleBranchJson() => {
      'branch': 'scientific',
      'totalQuestions': 999, // رقم خاطئ عمدًا: المحسوب من الأسئلة هو المرجع
      'subjects': [
        {
          'id': 10,
          'name': 'الرياضيات',
          'type': 'SUBJECT',
          'count': 3,
          'children': [
            {
              'id': 11,
              'name': 'الجبر',
              'type': 'CATEGORY',
              'count': 3,
              'children': [
                {
                  'id': 12,
                  'name': 'المعادلات',
                  'type': 'QUESTIONS',
                  'count': 2,
                  'children': <dynamic>[],
                },
                {
                  'id': 13,
                  'name': 'المتباينات',
                  'type': 'QUESTIONS',
                  'count': 1,
                  'children': <dynamic>[],
                },
              ],
            },
          ],
        },
        {
          'id': 20,
          'name': 'اللغة الإنكليزية',
          'type': 'SUBJECT',
          'count': 1,
          'children': [
            {
              'id': 21,
              'name': 'Reading',
              'type': 'QUESTIONS',
              'count': 1,
              'children': <dynamic>[],
            },
          ],
        },
      ],
      'nodes': [
        {
          'categoryId': 12,
          'path': ['الرياضيات', 'الجبر', 'المعادلات'],
          'questions': [
            {
              'id': 100,
              'title': 'حل المعادلة س + 2 = 5',
              'exp': 'س = 3',
              'style': 'CHOOSE_CORRECT',
              'sessions': ['2025', '2024 الأولى'],
              'passageId': null,
              'answers': [
                {'id': 1, 'title': '2', 'correct': false},
                {'id': 2, 'title': '3', 'correct': true},
              ],
            },
            {
              'id': 101,
              'title': 'اشرح خطوات حل معادلة من الدرجة الأولى',
              'exp': 'ننقل المجاهيل لطرف والمعاليم لطرف ثم نقسم.',
              'style': 'REVEAL',
              'sessions': <dynamic>[],
              'passageId': null,
              'answers': [
                {'id': 3, 'title': 'إظهار الإجابة', 'correct': true},
              ],
            },
          ],
        },
        {
          'categoryId': 13,
          'path': ['الرياضيات', 'الجبر', 'المتباينات'],
          'questions': [
            {
              'id': 102,
              'title': 'أي مما يأتي غير صحيح؟',
              'exp': 'العدد 5 أكبر من 3.',
              'style': 'CHOOSE_INCORRECT',
              'sessions': <dynamic>[],
              'passageId': null,
              'answers': [
                {'id': 4, 'title': '5 أصغر من 3', 'correct': true},
                {'id': 5, 'title': '5 أكبر من 3', 'correct': false},
              ],
            },
          ],
        },
        {
          'categoryId': 21,
          'path': ['اللغة الإنكليزية', 'Reading'],
          'questions': [
            {
              'id': 200,
              'title': 'What is the main idea?',
              'exp': 'The passage is about school life.',
              'style': 'CHOOSE_CORRECT',
              'sessions': <dynamic>[],
              'passageId': 7,
              'answers': [
                {'id': 6, 'title': 'School life', 'correct': true},
                {'id': 7, 'title': 'Space travel', 'correct': false},
              ],
            },
          ],
        },
      ],
      'passages': [
        {
          'id': 7,
          'title': 'A School Day',
          'paragraphs': ['First paragraph.', 'Second paragraph.'],
          'glossary': {'school': 'مدرسة', 'day': 'يوم'},
        },
      ],
    };

BranchData sampleData() => parseBranchData(
      jsonEncode(sampleBranchJson()),
      branch: Branch.scientific,
      isDemo: true,
      assetBytes: 1234,
    );

void main() {
  group('Branch', () {
    test('fromId يعرف الفروع الثلاثة ويرجع للعلمي عند المجهول', () {
      expect(Branch.fromId('scientific'), Branch.scientific);
      expect(Branch.fromId('literary'), Branch.literary);
      expect(Branch.fromId('grade9'), Branch.grade9);
      expect(Branch.fromId('unknown'), Branch.scientific);
    });
  });

  group('CategoryNode', () {
    test('fromJson يبني الشجرة وfind يصل للعقد العميقة', () {
      final data = sampleData();
      final math = data.subjects.first;
      expect(math.name, 'الرياضيات');
      expect(math.questionsCount, 3);
      expect(math.isLeaf, isFalse);
      expect(math.find(12)?.name, 'المعادلات');
      expect(math.find(999), isNull);
      expect(data.findCategory(21)?.name, 'Reading');
      expect(data.findCategory(999), isNull);
    });
  });

  group('AnswerItem وQuestionItem', () {
    test('toJson/fromJson دورة كاملة بلا فقدان', () {
      const answer = AnswerItem(id: 5, titleHtml: '<b>3</b>', correct: true);
      final answerBack = AnswerItem.fromJson(answer.toJson());
      expect(answerBack.id, 5);
      expect(answerBack.titleHtml, '<b>3</b>');
      expect(answerBack.correct, isTrue);

      const question = QuestionItem(
        key: 'scientific:12:100',
        questionId: 100,
        branch: Branch.scientific,
        categoryId: 12,
        subjectName: 'الرياضيات',
        path: ['الرياضيات', 'الجبر', 'المعادلات'],
        titleHtml: 'حل المعادلة',
        explanationHtml: 'س = 3',
        style: QuestionStyle.chooseIncorrect,
        answers: [answer],
        examSessions: ['2025'],
        passageId: 7,
      );
      final back = QuestionItem.fromJson(question.toJson());
      expect(back.key, question.key);
      expect(back.questionId, 100);
      expect(back.branch, Branch.scientific);
      expect(back.categoryId, 12);
      expect(back.subjectName, 'الرياضيات');
      expect(back.path, question.path);
      expect(back.titleHtml, 'حل المعادلة');
      expect(back.explanationHtml, 'س = 3');
      expect(back.style, QuestionStyle.chooseIncorrect);
      expect(back.examSessions, ['2025']);
      expect(back.passageId, 7);
      expect(back.answers.single.correct, isTrue);
      expect(back.lessonName, 'المعادلات');
      expect(back.correctAnswer?.id, 5);
    });

    test('styleFromString يحوّل الأنماط المعروفة والمجهولة', () {
      expect(styleFromString('CHOOSE_CORRECT'), QuestionStyle.chooseCorrect);
      expect(
        styleFromString('CHOOSE_INCORRECT'),
        QuestionStyle.chooseIncorrect,
      );
      expect(styleFromString('REVEAL'), QuestionStyle.reveal);
      expect(styleFromString(null), QuestionStyle.unknown);
      expect(styleFromString('SOMETHING'), QuestionStyle.unknown);
    });
  });

  group('parseBranchData', () {
    test('يبني المواد والأسئلة والنصوص والمفاتيح بصيغة العقد', () {
      final data = sampleData();
      expect(data.branch, Branch.scientific);
      expect(data.isDemo, isTrue);
      expect(data.assetBytes, 1234);
      expect(data.subjects, hasLength(2));
      // العدد محسوب من الأسئلة المقروءة (4) لا من حقل الملف (999).
      expect(data.totalQuestions, 4);
      expect(data.allQuestions, hasLength(4));

      final first = data.questionsByCategory[12]!.first;
      expect(first.key, 'scientific:12:100');
      expect(first.subjectName, 'الرياضيات');
      expect(first.lessonName, 'المعادلات');
      expect(first.style, QuestionStyle.chooseCorrect);
      expect(first.examSessions, ['2025', '2024 الأولى']);
      expect(first.correctAnswer?.titleHtml, '3');
      expect(first.isReveal, isFalse);

      final reveal = data.questionsByCategory[12]![1];
      expect(reveal.style, QuestionStyle.reveal);
      expect(reveal.isReveal, isTrue);

      final passageQuestion = data.questionsByCategory[21]!.single;
      expect(passageQuestion.passageId, 7);
      final passage = data.passages[7]!;
      expect(passage.title, 'A School Day');
      expect(passage.paragraphs, hasLength(2));
      expect(passage.glossary['school'], 'مدرسة');
    });

    test('questionsUnder تجمع أسئلة الدرس والوحدة والمادة', () {
      final data = sampleData();
      final math = data.findCategory(10)!;
      final algebra = data.findCategory(11)!;
      final equations = data.findCategory(12)!;
      expect(data.questionsUnder(equations), hasLength(2));
      expect(data.questionsUnder(algebra), hasLength(3));
      expect(data.questionsUnder(math), hasLength(3));
      expect(
        data.questionsUnder(math).map((q) => q.questionId),
        containsAll(<int>[100, 101, 102]),
      );
    });

    test('JSON تالف أو فرع غير مطابق يرمي FormatException عربية', () {
      expect(
        () => parseBranchData(
          '{ليس json',
          branch: Branch.scientific,
          isDemo: true,
          assetBytes: 0,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => parseBranchData(
          jsonEncode(sampleBranchJson()),
          branch: Branch.literary,
          isDemo: true,
          assetBytes: 0,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => parseBranchData(
          '[1,2,3]',
          branch: Branch.scientific,
          isDemo: true,
          assetBytes: 0,
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('ExamAttempt وStudyStats', () {
    test('percent وaccuracy مع حماية القسمة على صفر', () {
      final attempt = ExamAttempt(
        branch: Branch.grade9,
        categoryId: 1,
        title: 'اختبار',
        total: 20,
        correct: 15,
        startedAt: DateTime(2026, 12, 30, 10),
        finishedAt: DateTime(2026, 12, 30, 10, 20),
        durationSeconds: 1200,
        answers: const {},
      );
      expect(attempt.percent, 0.75);

      const stats = StudyStats(
        answered: 10,
        correct: 7,
        wrong: 3,
        favorites: 2,
        notes: 1,
        exams: 4,
        bestExamPercent: 0.9,
      );
      expect(stats.accuracy, 0.7);

      const empty = StudyStats(
        answered: 0,
        correct: 0,
        wrong: 0,
        favorites: 0,
        notes: 0,
        exams: 0,
        bestExamPercent: 0,
      );
      expect(empty.accuracy, 0);
    });
  });

  group('MemoryUserStore (بديل الويب بنفس الواجهة)', () {
    test('تقدم ومفضلة وملاحظات وإحصاءات وعمليات معلّقة', () async {
      final store = MemoryUserStore();
      await store.init();
      final data = sampleData();
      final q1 = data.questionsByCategory[12]!.first;
      final q2 = data.questionsByCategory[13]!.single;

      await store.recordAnswer(q1, correct: false);
      await store.recordAnswer(q2, correct: true);
      // إعادة الإجابة الصحيحة تُخرج السؤال من «أخطائي».
      await store.recordAnswer(q1, correct: true);
      expect(await store.wrongQuestions(Branch.scientific), isEmpty);
      expect(await store.answeredKeys(Branch.scientific), {q1.key, q2.key});
      expect(
        await store.answeredCountInCategory(Branch.scientific, 12),
        1,
      );

      await store.toggleFavorite(q1);
      expect(await store.isFavorite(q1.key), isTrue);
      expect(
        (await store.favorites(Branch.scientific)).single.key,
        q1.key,
      );
      await store.toggleFavorite(q1);
      expect(await store.isFavorite(q1.key), isFalse);

      await store.saveNote(q2, '  أراجع هذه القاعدة  ');
      expect(await store.noteFor(q2.key), 'أراجع هذه القاعدة');
      final notes = await store.notes(Branch.scientific);
      expect(notes.single.$1.key, q2.key);
      expect(notes.single.$2, 'أراجع هذه القاعدة');
      await store.saveNote(q2, '   ');
      expect(await store.noteFor(q2.key), isNull);

      final attemptId = await store.saveAttempt(
        ExamAttempt(
          branch: Branch.scientific,
          categoryId: 12,
          title: 'امتحان المعادلات',
          total: 2,
          correct: 1,
          startedAt: DateTime(2026, 12, 30, 9),
          finishedAt: DateTime(2026, 12, 30, 9, 10),
          durationSeconds: 600,
          answers: {q1.key: 2},
        ),
      );
      expect((await store.attemptById(attemptId))?.correct, 1);
      expect(await store.attempts(Branch.scientific), hasLength(1));

      final stats = await store.stats(Branch.scientific);
      expect(stats.answered, 2);
      expect(stats.correct, 2);
      expect(stats.wrong, 0);
      expect(stats.exams, 1);
      expect(stats.bestExamPercent, 0.5);

      // 3 إجابات + تبديلا مفضلة + ملاحظتان + امتحان = 8 عمليات معلّقة.
      expect(await store.pendingOpsCount(), 8);
    });

    test('إعدادات وجلسة ونقاط ذهبية', () async {
      final store = MemoryUserStore();
      await store.init();
      expect(await store.getSetting('branch'), isNull);
      await store.setSetting('branch', 'literary');
      expect(await store.getSetting('branch'), 'literary');

      await store.setSession('exam', {'index': 3});
      expect((await store.getSession('exam'))?['index'], 3);
      await store.clearSession('exam');
      expect(await store.getSession('exam'), isNull);

      await store.saveGolden(
        GoldenCard(
          questionKey: 'scientific:12:100',
          branch: Branch.scientific,
          subjectName: 'الرياضيات',
          lessonName: 'المعادلات',
          title: 'قاعدة',
          body: 'انقل المجاهيل لطرف واحد.',
          createdAt: DateTime(2026, 12, 30),
        ),
      );
      final golden = await store.savedGolden(Branch.scientific);
      expect(golden.single.title, 'قاعدة');
      await store.deleteGolden('scientific:12:100');
      expect(await store.savedGolden(Branch.scientific), isEmpty);
    });
  });
}
