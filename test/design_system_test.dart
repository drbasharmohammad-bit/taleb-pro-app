import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taleb_pro/design_system/html_text.dart';
import 'package:taleb_pro/design_system/theme.dart';
import 'package:taleb_pro/design_system/widgets.dart';

Widget _host(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: child),
    ),
  );
}

String _richText(WidgetTester tester) {
  final richText = tester.widget<RichText>(find.byType(RichText).first);
  return richText.text.toPlainText();
}

void main() {
  group('plainText', () {
    test('ينزع الوسوم ويفك الكيانات ويضغط المسافات', () {
      expect(
        plainText('<p>السؤال &amp; الجواب</p><p>ثانٍ&nbsp;هنا</p>'),
        'السؤال & الجواب ثانٍ هنا',
      );
    });

    test('ينظّف LaTeX إلى رموز مقروءة', () {
      expect(plainText(r'احسب $\frac{a}{b}$'), 'احسب (a)/(b)');
      expect(plainText(r'$\sqrt{x} \times 2 \le 10$'), '√(x) × 2 ≤ 10');
      expect(plainText(r'$x^{2} + y_{1}$'), 'x² + y₁');
      expect(plainText(r'$\frac{\frac{1}{2}}{3}$'), '((1)/(2))/(3)');
    });

    test('يرمي script بمحتواه ويبقي النص', () {
      expect(
        plainText('<script>alert(1)</script>نص نظيف'),
        'نص نظيف',
      );
    });

    test('نص فارغ يبقى فارغًا', () {
      expect(plainText(''), '');
      expect(plainText('<p>  </p>'), '');
    });
  });

  group('HtmlText', () {
    testWidgets('يعرض نصًّا نظيفًا بلا وسوم ولا LaTeX خام', (tester) async {
      await tester.pumpWidget(
        _host(
          const HtmlText(
            html: '<p>قيمة <b>الكسر</b> هي \$\\frac{1}{2}\$ تقريبًا</p>',
          ),
        ),
      );
      final text = _richText(tester);
      expect(text, contains('الكسر'));
      expect(text, contains('(1)/(2)'));
      expect(text, isNot(contains('<')));
      expect(text, isNot(contains(r'\frac')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('عناصر li تصبح أسطرًا بنقاط', (tester) async {
      await tester.pumpWidget(
        _host(const HtmlText(html: '<ul><li>أول</li><li>ثانٍ</li></ul>')),
      );
      final text = _richText(tester);
      expect(text, contains('• أول'));
      expect(text, contains('• ثانٍ'));
    });

    testWidgets('اتجاه تلقائي: عربي RTL ولاتيني LTR', (tester) async {
      await tester.pumpWidget(
        _host(const HtmlText(html: '<p>مرحبا بالعالم</p>')),
      );
      var richText = tester.widget<RichText>(find.byType(RichText).first);
      expect(richText.textDirection, TextDirection.rtl);

      await tester.pumpWidget(
        _host(const HtmlText(html: '<p>Hello world</p>')),
      );
      richText = tester.widget<RichText>(find.byType(RichText).first);
      expect(richText.textDirection, TextDirection.ltr);
    });
  });

  group('المكونات', () {
    testWidgets('EmptyState يعرض العنوان والرسالة والإجراء', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _host(
          EmptyState(
            icon: Icons.inbox_outlined,
            title: 'لا أسئلة بعد',
            message: 'اختر مادة للبدء',
            actionLabel: 'تصفح المواد',
            onAction: () => tapped = true,
          ),
        ),
      );
      expect(find.text('لا أسئلة بعد'), findsOneWidget);
      expect(find.text('اختر مادة للبدء'), findsOneWidget);
      await tester.tap(find.text('تصفح المواد'));
      expect(tapped, isTrue);
    });

    testWidgets('ProButton ينادي onPressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(ProButton(label: 'ابدأ', onPressed: () => taps++)),
      );
      await tester.tap(find.text('ابدأ'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('ProButton محدّد الإطار وممتد يعمل أيضًا', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          ProButton(
            label: 'لاحقًا',
            filled: false,
            expanded: true,
            onPressed: () => taps++,
          ),
        ),
      );
      await tester.tap(find.text('لاحقًا'));
      expect(taps, 1);
    });

    testWidgets('ErrorState يعيد المحاولة', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        _host(
          ErrorState(message: 'انقطع الاتصال', onRetry: () => retried = true),
        ),
      );
      expect(find.text('انقطع الاتصال'), findsOneWidget);
      await tester.tap(find.text('إعادة المحاولة'));
      expect(retried, isTrue);
    });
  });

  group('الثيمان', () {
    testWidgets('الفاتح يبني بهوية عنابية على عاجي', (tester) async {
      await tester.pumpWidget(
        _host(const Text('طالب برو'), theme: AppTheme.light()),
      );
      expect(tester.takeException(), isNull);
      final context = tester.element(find.text('طالب برو'));
      final scheme = Theme.of(context).colorScheme;
      expect(scheme.brightness, Brightness.light);
      expect(scheme.primary, const Color(0xFF5E1224));
      expect(scheme.surface, const Color(0xFFFAF6F0));
      expect(Theme.of(context).textTheme.bodyLarge?.fontFamily, 'Tajawal');
    });

    testWidgets('الداكن يبني بسطح رمادي دافئ لا أسود نقي', (tester) async {
      await tester.pumpWidget(
        _host(const Text('طالب برو'), theme: AppTheme.dark()),
      );
      expect(tester.takeException(), isNull);
      final context = tester.element(find.text('طالب برو'));
      final scheme = Theme.of(context).colorScheme;
      expect(scheme.brightness, Brightness.dark);
      expect(scheme.surface, isNot(const Color(0xFF000000)));
    });

    test('subjectColor حتمي من الاسم ويختلف بين المواد', () {
      expect(subjectColor('رياضيات'), subjectColor('رياضيات'));
      expect(subjectColor('رياضيات'), isNot(subjectColor('فيزياء')));
      expect(
        subjectColor('رياضيات', brightness: Brightness.dark),
        isNot(subjectColor('رياضيات')),
      );
    });
  });
}
