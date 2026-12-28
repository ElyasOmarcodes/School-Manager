import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/utils/numerals.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/paper_repository.dart';
import 'package:school_manager/features/exams/paper_editor.dart';

import 'support/demo.dart';
import 'support/printer.dart';

/// **استاد یوه پاڼه جوړوي** — له لومړۍ کېکاږنې تر چاپ پورې، او هر ځل
/// ډیټابیس ګورو چې څه رښتیا ثبت شول.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareDemo);
  tearDownAll(disposeDemo);

  void flow(
    String name,
    Future<void> Function(WidgetTester t, AppDatabase db) run,
  ) => testWidgets(name, (t) async {
    final db = await openRoute(t, '/exams/papers');
    await run(t, db);
    await t.pumpWidget(const SizedBox());
    await t.rest(2);
  });

  Future<List<PaperRow>> papers(WidgetTester t, AppDatabase db) async =>
      (await t.runAsync(() => PaperRepository(db).list()))!;

  /// تر ټولو نوې پاڼه.
  Future<PaperRow> newest(WidgetTester t, AppDatabase db) async =>
      (await papers(t, db)).reduce((a, b) => a.paper.id > b.paper.id ? a : b);

  Future<void> start(WidgetTester t) async {
    await t.hit(find.text('نوې پاڼه'));
    await t.rest(3);
  }

  /// د خلاصې پوښتنې د متن خانه.
  Future<void> write(WidgetTester t, String s) async {
    final f = find.byWidgetPredicate(
      (w) => w is TextField && w.key is ObjectKey,
    );
    expect(f, findsOneWidget, reason: 'یوازې یوه پوښتنه خلاصه وي');
    await t.enterText(f, s);
    await t.rest(1);
  }

  flow('یوازې پرانیستل تشه پاڼه نه جوړوي', (t, db) async {
    final before = (await papers(t, db)).length;
    await start(t);
    await t.hit(find.byIcon(Icons.arrow_back_rounded));
    expect(find.byType(PaperEditor), findsNothing);
    expect((await papers(t, db)).length, before);
  });

  flow('لومړی ډول؛ بیا یوازې د هماغه ډول انتخابونه', (t, db) async {
    await start(t);
    const essay = 'ځواب چېرته لیکل کېږي؟';
    const choice = 'په یوه کرښه کې';
    const blank = 'پر هغه کلمه کېکاږئ چې باید خالي وي';
    const tf = 'شاګرد خپل ځواب چېرته لیکي؟';
    void only(String? x) {
      for (final s in [essay, choice, blank, tf]) {
        expect(
          find.text(s),
          s == x ? findsOneWidget : findsNothing,
          reason: '$s / $x',
        );
      }
    }

    only(null);
    for (final (type, x) in [
      (QuestionType.essay, essay),
      (QuestionType.choice, choice),
      (QuestionType.blank, blank),
      (QuestionType.truefalse, tf),
    ]) {
      await t.hit(find.text(type.label).last);
      only(x);
    }
  });

  flow('هر څلور ډولونه: لیکل، ټاکل، پخپله ثبت', (t, db) async {
    await start(t);

    // تشریحي — تلواله بې کرښو.
    await t.hit(find.text('تشریحي').last);
    await write(t, 'کلمه تعریف کړئ.');
    await t.rest(8);
    var p = await newest(t, db);
    expect(p.questions.single.lines, 0);
    expect(p.doc.needsSheet, isTrue);

    // خپله شمېره: ۳۵ کرښې.
    await t.hit(find.text('بله شمېره'));
    await t.enterText(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is TextBox && w.suffix == 'کرښې'),
        matching: find.byType(TextField),
      ),
      '۳۵',
    );
    await t.rest(1);

    // خانه خالي.
    await t.hit(find.text('خانه خالي').last);
    await write(t, 'الحمد لله رب العالمین');
    await t.hit(find.text('لله'));
    expect(find.text('الحمد ________ رب العالمین'), findsOneWidget);

    // مخکې یوه کلمه زیاته شي — پټه کلمه پر خپل ځای ده.
    await write(t, 'ټول الحمد لله رب العالمین');
    expect(find.text('ټول الحمد ________ رب العالمین'), findsOneWidget);

    // صحیح / غلط، په خانه کې.
    await t.hit(find.text('صحیح / غلط').last);
    await write(t, 'فاعل تل مرفوع وي.');
    await t.hit(find.byKey(const ValueKey('tf-box')));
    await t.hit(find.text('صحیح').last);

    await t.rest(8);
    p = await newest(t, db);
    expect(p.questions.map((q) => q.type), [
      QuestionType.essay,
      QuestionType.blank,
      QuestionType.truefalse,
    ]);
    expect(p.questions[0].lines, 35);
    expect(p.questions[1].blanks, [2]);
    expect(p.questions[1].printed, 'ټول الحمد ________ رب العالمین');
    expect(p.questions[2].style, MarkStyle.box);
    expect(p.questions[2].answer, 1);
    expect(find.text('ثبت شوه'), findsOneWidget);

    // بله صحیح/غلط هماغه بڼه اخلي — بیا تنظیم نه غواړي.
    await t.hit(find.text('بله «صحیح / غلط»'));
    await write(t, 'مبتدا منصوب وي.');
    await t.hit(find.byIcon(Icons.arrow_back_rounded));
    p = await newest(t, db);
    expect(p.questions.last.text, 'مبتدا منصوب وي.');
    expect(p.questions.last.style, MarkStyle.box);
    expect(p.questions.last.answer, isNull);
  });

  flow('څلور ځوابه: سم ځواب، لرې کول، بل ځواب', (t, db) async {
    await start(t);
    await t.hit(find.text('څلور ځوابه').last);
    await write(t, 'کوم یو فعل دی؟');
    Finder option(String x) => find.descendant(
      of: find.byWidgetPredicate((w) => w is TextBox && w.hint == 'ځواب $x'),
      matching: find.byType(TextField),
    );
    for (final (x, v) in const [
      ('الف', 'زید'),
      ('ب', 'في'),
      ('ج', 'ضرب'),
      ('د', 'المسجد'),
    ]) {
      await t.enterText(option(x), v);
    }
    await t.hit(find.text('ج'));
    // «ب» لرې شي ← سم ځواب لا هم «ضرب» دی.
    await t.hit(find.byTooltip('دا ځواب لرې کړه').at(1));
    await t.rest(8);
    var q = (await newest(t, db)).questions.single;
    expect(q.options, ['زید', 'ضرب', 'المسجد']);
    expect(q.answerText, 'ضرب');

    await t.hit(find.text('بل ځواب'));
    await t.enterText(option('د'), 'هل');
    await t.rest(8);
    q = (await newest(t, db)).questions.single;
    expect(q.options, hasLength(4));
  });

  flow('ټولګی + ازموینه ← بشپړه نمره پخپله؛ «برابرې يې کړه»', (t, db) async {
    await t.hit(find.textContaining('د نحوې'));
    await t.rest(3);
    expect(find.text('۴۰ له ۴۰ نمرو'), findsOneWidget);

    // ازموینه «کلنۍ» شي ← ۶۰.
    await t.hit(find.text('څلورنیم‌میاشتنۍ ازموینه ۱۴۰۵').first);
    await t.hit(find.text('کلنۍ ازموینه ۱۴۰۵').last);
    await t.rest(4);
    expect(find.text('۴۰ له ۶۰ نمرو'), findsOneWidget);
    await t.hit(find.text('برابرې يې کړه'));
    expect(find.text('۶۰ له ۶۰ نمرو'), findsOneWidget);
    await t.rest(8);
    final row = (await papers(
      t,
      db,
    )).firstWhere((r) => r.paper.title.contains('نحوې'));
    expect(row.balanced, isTrue);
    expect(row.paper.status, 'ready');
    // تناسب پاتې دی: ۲ ← ۳، ۸ ← ۱۲.
    expect(row.questions.first.marks, 3);
    expect(row.questions.last.marks, 12);
  });

  flow('ځای بدلول، ړنګول او بېرته راوړل', (t, db) async {
    await t.hit(find.textContaining('د نحوې'));
    await t.rest(3);
    await t.hit(find.text('مبتدا تل منصوب وي.'));
    await t.hit(find.byTooltip('پورته يې یوسه'));
    await t.hit(find.byTooltip('ړنګه يې کړه'));
    expect(find.text('مبتدا تل منصوب وي.'), findsNothing);
    await t.hit(find.text('بېرته يې راوړه'));
    await t.rest(8);
    final row = (await papers(
      t,
      db,
    )).firstWhere((r) => r.paper.title.contains('نحوې'));
    expect(row.questions, hasLength(10));
    expect(row.questions.first.text, 'مبتدا تل منصوب وي.');
    expect(row.balanced, isTrue);
    await t.rest(40); // د پیغام ټایمر
  });

  flow('د ډول بدلول متن نه ورکوي', (t, db) async {
    await start(t);
    await t.hit(find.text('تشریحي').last);
    await write(t, 'فاعل تل مرفوع وي.');
    await t.hit(find.byTooltip('ډول بدلول — متن پاتې کېږي'));
    await t.hit(find.text('صحیح / غلط').last);
    await t.rest(8);
    final q = (await newest(t, db)).questions.single;
    expect(q.type, QuestionType.truefalse);
    expect(q.text, 'فاعل تل مرفوع وي.');
  });

  flow('نیمګړې پوښتنه نه چاپېږي — کارن ورته بیول کېږي', (t, db) async {
    await start(t);
    await t.hit(find.text('خانه خالي').last);
    await write(t, 'بشپړه جمله بې خالي ځایه');
    await t.hit(find.text('کتنه او چاپ'));
    expect(find.text('چاپ يې کړه'), findsNothing);
    expect(find.textContaining('پوښتنه ۱: هغه کلمه وټاکئ'), findsOneWidget);
    await t.rest(30);
  });

  flow('چاپ: ځوابیه ورقه پخپله ټاکل شوې، شمېر يې پاتې کېږي', (t, db) async {
    final printer = FakePrinter.install();
    await t.hit(find.text('چاپ').at(1));
    await t.hit(find.byTooltip('ډېر')); // ۲ پاڼې
    final go = find.descendant(
      of: find.byType(AppDialog),
      matching: find.byType(FilledButton),
    );
    for (var i = 0; i < 1500; i++) {
      if (find.text('چاپ يې کړه').evaluate().isNotEmpty &&
          t.widget<FilledButton>(go).onPressed != null) {
        break;
      }
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
    // هماغومره پاڼې ښکاري چې چاپېږي: سوالیه + ۲ ځوابیه ورقې.
    expect(find.textContaining(' / ${Numerals.toEastern('3')}'), findsWidgets);
    await t.hit(go);
    for (var i = 0; i < 500 && printer.last == null; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    await t.rest(4);
    expect(printer.last, isNotNull);
    expect(go, findsNothing, reason: 'کړکۍ وتړل شوه');
    final row = (await papers(
      t,
      db,
    )).firstWhere((r) => r.paper.title.contains('نحوې'));
    expect(row.doc.options.sheets, 2);
    expect(row.questions, hasLength(10));
  });
}
