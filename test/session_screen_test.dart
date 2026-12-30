import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taleb_pro/core/models.dart';
import 'package:taleb_pro/data/providers.dart';
import 'package:taleb_pro/data/user_store.dart';
import 'package:taleb_pro/features/session_screen.dart';

BranchData sampleData() {
  const question = QuestionItem(
    key: 'scientific:20:1',
    questionId: 1,
    branch: Branch.scientific,
    categoryId: 20,
    subjectName: 'الرياضيات',
    path: ['الرياضيات', 'الجبر'],
    titleHtml: 'ما قيمة 2 + 3؟',
    explanationHtml: 'لأن 2 + 3 = 5.',
    style: QuestionStyle.chooseCorrect,
    answers: [
      AnswerItem(id: 1, titleHtml: '5', correct: true),
      AnswerItem(id: 2, titleHtml: '6', correct: false),
    ],
  );
  return const BranchData(
    branch: Branch.scientific,
    subjects: [
      CategoryNode(
        id: 10,
        name: 'الرياضيات',
        type: 'SUBJECT',
        questionsCount: 1,
        children: [
          CategoryNode(
            id: 20,
            name: 'الجبر',
            type: 'QUESTIONS',
            questionsCount: 1,
          ),
        ],
      ),
    ],
    questionsByCategory: {
      20: [question],
    },
    passages: {},
    totalQuestions: 1,
    isDemo: true,
    assetBytes: 0,
  );
}

void main() {
  testWidgets('جلسة الدراسة تعرض السؤال وخياراته وشرحه بعد الإجابة',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userStoreProvider.overrideWithValue(MemoryUserStore()),
          branchDataProvider(Branch.scientific)
              .overrideWith((ref) async => sampleData()),
        ],
        child: const MaterialApp(
          home: SessionScreen(branchId: 'scientific', categoryId: 20),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('سؤال 1 من 1'), findsOneWidget);
    expect(find.textContaining('ما قيمة'), findsWidgets);

    await tester.tap(find.text('5').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('لأن 2 + 3'), findsWidgets);
  });
}
