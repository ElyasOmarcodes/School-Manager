import 'package:drift/drift.dart' show Variable;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/utils/numerals.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/exam_repository.dart';
import 'package:school_manager/features/exams/exam_filters.dart';
import 'package:school_manager/features/exams/exam_marks_view.dart';

import 'support/demo.dart';

/// **د ازموینو بشپړ کار، لکه چې مدیر يې کوي** — کېکاږنه، لیکل، بېرته تګ
/// — او هر ځل ډیټابیس ګورو چې رښتیا ثبت شول.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareDemo);
  tearDownAll(disposeDemo);

  const mid = 'څلورنیم‌میاشتنۍ';
  const cls = 'ابتدائیه — ب';

  Future<void> into(WidgetTester t, List<String> path) async {
    await t.rest(4);
    for (final x in path) {
      await t.hit(find.text(x));
    }
  }

  void flow(
    String name,
    String route,
    Future<void> Function(WidgetTester t, AppDatabase db) run,
  ) => testWidgets(name, (t) async {
    final db = await openRoute(t, route);
    await run(t, db);
    await t.pumpWidget(const SizedBox());
    await t.rest(2);
  });

  Future<T> sql<T>(
    WidgetTester t,
    AppDatabase db,
    String q, [
    List<int> args = const [],
  ]) async =>
      (await t.runAsync(
            () async =>
                (await db
                        .customSelect(
                          q,
                          variables: [for (final a in args) Variable(a)],
                        )
                        .get())
                    .map((r) => r.data.values.first)
                    .firstOrNull,
          ))
          as T;

  Finder field(int student) => find.byKey(ValueKey('mark-$student'));

  /// د پاڼې لومړی شاګرد چې نمره يې لیکل کېږي.
  List<int> ids(WidgetTester t) => [
    for (final e in t.widgetList<TextField>(find.byType(TextField)))
      if (e.key case final ValueKey<String> k when k.value.startsWith('mark-'))
        int.parse(k.value.substring(5)),
  ];

  const markOf =
      'SELECT m.obtained FROM marks m '
      'JOIN exam_subjects es ON es.id = m.exam_subject_id '
      'JOIN exams x ON x.id = es.exam_id '
      "WHERE m.student_id = ? AND x.exam_type = 'midterm' "
      'ORDER BY es.sort_order, es.id LIMIT 1';

  flow('نمره پخپله ثبتېږي؛ Enter راتلونکي ته ځي', '/exams', (t, db) async {
    await into(t, [mid, cls, 'وګوره']);
    final [a, b, ...] = ids(t);
    await t.enterText(field(a), '۳۷');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.rest(1);
    expect(
      t.widget<TextField>(field(b)).focusNode!.hasFocus,
      isTrue,
      reason: 'Enter باید راتلونکي شاګرد ته ولاړ شي',
    );
    await t.rest(8);
    expect(await sql<Object?>(t, db, markOf, [a]), 37.0);
    expect(find.text('۹۳٪'), findsWidgets); // ۳۷ له ۴۰
  });

  flow('تر بشپړې نمرې پورته: سره، نه ثبتېږي، وتل بندوي', '/exams', (
    t,
    db,
  ) async {
    await into(t, [mid, cls, 'وګوره']);
    final a = ids(t).first;
    final before = await sql<Object?>(t, db, markOf, [a]);
    await t.enterText(field(a), '95');
    await t.rest(8);
    expect(find.text('تر ۴۰ پورې'), findsOneWidget);
    expect(find.text('۱ ناسمه نمره'), findsOneWidget);
    expect(await sql<Object?>(t, db, markOf, [a]), before);

    // بېرته نه ځي، تر څو چې سمه نه شي.
    await t.hit(find.byIcon(Icons.arrow_back_rounded));
    expect(find.byType(ExamMarksView), findsOneWidget);
    expect(find.textContaining('یوه نمره سمه نه ده'), findsOneWidget);

    await t.enterText(field(a), '25');
    await t.rest(1);
    await t.hit(find.byIcon(Icons.arrow_back_rounded));
    expect(find.byType(ExamMarksView), findsNothing);
    expect(await sql<Object?>(t, db, markOf, [a]), 25.0);
    await t.rest(30); // د پیغام ټایمر
  });

  flow('سمدلاسه بلې پاڼې ته تګ لیکل شوې نمره نه ورکوي', '/exams', (
    t,
    db,
  ) async {
    await into(t, [mid, cls, 'وګوره']);
    final a = ids(t).first;
    await t.enterText(field(a), '19');
    await t.pump(const Duration(milliseconds: 50));
    // د ثبت تر ځنډ مخکې سایډبار کېکاږل شو.
    await t.hit(find.text('مضامین').first);
    await t.rest(4);
    expect(await sql<Object?>(t, db, markOf, [a]), 19.0);
  });

  flow('غیرحاضر: نمره پاکېږي او ناکام شمېرل کېږي', '/exams', (t, db) async {
    await into(t, [mid, cls, 'وګوره']);
    final a = ids(t).first;
    await t.hit(find.widgetWithText(TextButton, 'غیرحاضر'));
    await t.rest(6);
    expect(await sql<Object?>(t, db, markOf, [a]), isNull);
    expect(field(a), findsNothing);
    await t.hit(find.widgetWithText(TextButton, 'حاضر و'));
    expect(field(a), findsOneWidget);
    await t.rest(6);
  });

  flow('پر «ناکام» کېکاږنه یوازې ناکام ښیي، او شمېر سم دی', '/exams', (
    t,
    db,
  ) async {
    await into(t, [mid]);
    final board = await t.runAsync(() async {
      final r = ExamRepository(db);
      final id = (await r.list())
          .firstWhere((e) => e.exam.examType == 'midterm')
          .exam
          .id;
      return r.board([id]);
    });
    final n = board!.stats.failed;
    expect(n, greaterThan(0));
    await t.hit(find.text('ناکام'));
    expect(find.textContaining('ناکام ('), findsWidgets);
    expect(find.text('ممتاز'), findsOneWidget); // یوازې پورتنی کارت
    expect(find.text('${Numerals.toEastern('$n')} شاګردان'), findsOneWidget);
  });

  flow('د نمرې فلټر: ۳۰ او پورته — په یوه مضمون کې', '/exams', (t, db) async {
    await into(t, [mid, cls, 'وګوره', 'پرمختللي فلټرونه']);
    expect(find.text('۱۸ شاګردان'), findsOneWidget);
    await t.hit(
      find.descendant(
        of: find.byType(MarkTestField),
        matching: find.text('هره نمره'),
      ),
    );
    await t.hit(find.textContaining('پورته').last);
    await t.enterText(
      find.descendant(
        of: find.byType(MarkTestField),
        matching: find.byType(TextField),
      ),
      '۳۰',
    );
    await t.rest(6);
    expect(find.text('۱۸ شاګردان'), findsNothing);
    final shown = ids(t);
    expect(shown, isNotEmpty);
    for (final id in shown) {
      final v = await sql<Object?>(t, db, markOf, [id]);
      expect(v as double, greaterThanOrEqualTo(30));
    }
  });

  flow('نوې میاشتنۍ ازموینه: ډول، بیا «جوړه کړه»', '/exams/new', (t, db) async {
    await t.rest();
    await t.hit(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('میاشتنۍ'),
      ),
    );
    expect(find.text('د ثور ۱۴۰۵ میاشتنۍ ازموینه'), findsOneWidget);
    await t.hit(find.text('جوړه کړه'));
    await t.rest(6);
    // نېغ په نېغه خپلې ازموینې ته.
    expect(find.byType(AppDialog), findsNothing);
    expect(find.text('د ثور ۱۴۰۵ میاشتنۍ ازموینه'), findsOneWidget);
    final row = await sql<Object?>(
      t,
      db,
      "SELECT es.full_mark || '/' || es.pass_mark || '/' || x.weight_percent "
      'FROM exam_subjects es JOIN exams x ON x.id = es.exam_id '
      'ORDER BY es.id DESC LIMIT 1',
    );
    expect(row, '20/8/0');
  });

  flow('د سمون کړکۍ بشپړه او د بریا نمره نه بېرته کوي', '/exams', (
    t,
    db,
  ) async {
    await into(t, [mid]);
    await t.hit(find.byType(RowMenu));
    await t.hit(find.text('سمون'));
    expect(find.widgetWithText(TextField, '۴۰'), findsOneWidget);
    expect(find.widgetWithText(TextField, '۱۶'), findsOneWidget);
    await t.hit(find.text('ثبت'));
    await t.rest(6);
    final row = await sql<Object?>(
      t,
      db,
      "SELECT MIN(es.full_mark) || '/' || MAX(es.full_mark) || '/' || "
      'MAX(es.pass_mark) FROM exam_subjects es '
      "JOIN exams x ON x.id = es.exam_id WHERE x.exam_type = 'midterm'",
    );
    expect(row, '40/40/16');
  });

  flow('طرحه: ۵۰ + ۵۰، پخپله ثبت، خبرداری که ۱۰۰ نه وي', '/exams/settings', (
    t,
    db,
  ) async {
    await t.rest();
    expect(find.textContaining('= ۱۰۰'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, '۴۰').first, '50');
    await t.rest();
    expect(find.textContaining('معمولاً باید ۱۰۰ وي'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, '۶۰').first, '۵۰');
    await t.rest();
    expect(find.textContaining('معمولاً باید ۱۰۰ وي'), findsNothing);
    final s = await t.runAsync(() => ExamRepository(db).scheme());
    expect([for (final k in s!.counted) k.fullMark], [50, 50]);
    // هغه ازموینه چې نمرې لري، پر خپل ځای ده.
    expect(
      await sql<Object?>(
        t,
        db,
        'SELECT MAX(es.full_mark) FROM exam_subjects es '
        "JOIN exams x ON x.id = es.exam_id WHERE x.exam_type = 'midterm'",
      ),
      40,
    );
  });

  flow('پایلې: یوازې یوه ازموینه، بیا دواړه', '/exams/results', (t, db) async {
    await t.rest();
    expect(find.text('۴۰ + ۶۰ = ۱۰۰'), findsOneWidget);
    await t.hit(find.widgetWithText(FilterChip, 'کلنۍ ازموینه ۱۴۰۵'));
    expect(find.text('یوازې دا ازموینه'), findsOneWidget);
    // وروستۍ نښه نه لرې کېږي — تش جدول معنا نه لري.
    await t.hit(
      find.widgetWithText(FilterChip, 'څلورنیم‌میاشتنۍ ازموینه ۱۴۰۵'),
    );
    expect(find.text('یوازې دا ازموینه'), findsOneWidget);
    await t.hit(find.widgetWithText(FilterChip, 'کلنۍ ازموینه ۱۴۰۵'));
    expect(find.text('۴۰ + ۶۰ = ۱۰۰'), findsOneWidget);
  });
}
