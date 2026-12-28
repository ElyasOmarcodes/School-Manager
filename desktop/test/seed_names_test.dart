import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/l10n/tr.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/db/seed_names.dart';

import 'support/demo.dart';

/// **د ژبې بدلون د ادارې ډیټا نه ورانوي.** د پروګرام خپل نومونه ژباړل
/// کېږي، د کارن لیکلي هماغسې پاتې کېږي، او بېرته پښتو ته تګ هر څه کټ مټ
/// پر ځای کوي.
void main() {
  setUpAll(prepareDemo);
  tearDownAll(() {
    appLocale = AppLocale.ps;
    disposeDemo();
  });

  tearDown(() => appLocale = AppLocale.ps);

  const watched = [
    ('grades', 'name'),
    ('sections', 'name'),
    ('subjects', 'name'),
    ('subjects', 'book'),
    ('fee_types', 'name'),
    ('cash_categories', 'name'),
    ('attendance_sessions', 'name'),
    ('holidays', 'name'),
    ('time_slots', 'name'),
    ('exams', 'name'),
    ('message_templates', 'title'),
    ('message_templates', 'body'),
    ('staff_members', 'department'),
    ('student_logs', 'category'),
    ('inventory_items', 'unit'),
    ('library_books', 'category'),
  ];

  Future<Map<String, List<String?>>> snapshot(AppDatabase db) async => {
    for (final (t, c) in watched)
      '$t.$c': [
        for (final r in await db.customSelect('SELECT $c AS v FROM $t').get())
          r.readNullable<String>('v'),
      ],
  };

  test('پښتو ← انګلیسي ← عربي ← دري ← پښتو: هر نوم بېرته پر خپل ځای', () async {
    final db = openDemo();
    final before = await snapshot(db);
    for (final l in [AppLocale.en, AppLocale.ar, AppLocale.fa, AppLocale.ps]) {
      // لکه په پروګرام کې: لومړی د پردې ژبه بدلېږي، بیا ډیټابیس.
      appLocale = l;
      await SeedNames.sync(db, l);
    }
    final after = await snapshot(db);
    final lost = [
      for (final k in before.keys)
        for (final (i, v) in before[k]!.indexed)
          if (after[k]![i] != v) '$k: «$v» ← «${after[k]![i]}»',
    ];
    expect(lost.toSet(), isEmpty, reason: lost.toSet().join('\n'));
  });

  test('په انګلیسي کې درجې، فیسونه او ازموینې ژباړل شوې وي', () async {
    final db = openDemo();
    appLocale = AppLocale.en;
    await SeedNames.sync(db, AppLocale.en);
    final names = await snapshot(db);
    expect(names['grades.name'], contains('First level'));
    expect(names['exams.name'], contains('Mid-year exam 1405'));
    expect(names['fee_types.name'], contains('Monthly fee'));
    // د پیغام کینډۍ خپل ډکېدونکي ځایونه ساتي؛ «د رمضان مهالویش» د ادارې
    // خپله کینډۍ ده — هماغسې پاتې کېږي.
    final bodies = names['message_templates.body']!;
    expect(bodies.where((b) => b!.contains('{student}')), hasLength(5));
    expect(
      bodies.where((b) => RegExp('[\u0620-\u06ff]').hasMatch(b!)),
      hasLength(1),
    );
  });

  test('یوه کلیمه له خپل جدوله بهر نه ژباړل کېږي', () async {
    // «بسته» د ګدام واحد دی؛ په دري کې د «بند» ژباړه هم ده.
    final db = openDemo();
    for (final l in [AppLocale.fa, AppLocale.ps]) {
      await SeedNames.sync(db, l);
      final units = (await snapshot(db))['inventory_items.unit'];
      expect(units, contains('بسته'));
      expect(units, isNot(contains('بند')));
    }
  });

  test('د کارن خپل نوم هېڅکله نه لمسېږي', () async {
    final db = openDemo();
    await db.customStatement(
      "UPDATE fee_types SET name = 'د موټر فیس ۲۲' "
      'WHERE id = (SELECT MIN(id) FROM fee_types)',
    );
    await db.customStatement(
      "UPDATE exams SET name = 'د قاري صاحب ازموینه' "
      'WHERE id = (SELECT MIN(id) FROM exams)',
    );
    for (final l in [AppLocale.en, AppLocale.ar, AppLocale.ps]) {
      await SeedNames.sync(db, l);
      final names = await snapshot(db);
      expect(names['fee_types.name'], contains('د موټر فیس ۲۲'));
      expect(names['exams.name'], contains('د قاري صاحب ازموینه'));
    }
  });

  test('دوهم ځل هماغه ژبه هېڅ نه لیکي', () async {
    final db = openDemo();
    await SeedNames.sync(db, AppLocale.en);
    await db.customStatement("UPDATE grades SET name = 'Hazrat' WHERE id = 1");
    await SeedNames.sync(db, AppLocale.en);
    final n = await db
        .customSelect(
          'SELECT names_locale AS l, (SELECT name FROM grades WHERE id = 1) '
          'AS g FROM schools',
          variables: const <Variable>[],
        )
        .getSingle();
    expect(n.read<String>('l'), 'en');
    expect(n.read<String>('g'), 'Hazrat');
  });
}
