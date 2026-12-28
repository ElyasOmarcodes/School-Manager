import 'package:drift/drift.dart';

import 'core_tables.dart';

// ═══════════════════════════════════════════════════════════
//  د تلیفونونو اړیکه — د هر کس یو «بکس»، تړلي پاکټونه پکې
//
//  کمپیوټر د هر سرپرست (یا مدیر) لپاره یو بکس جوړوي. هر بکس خپل کلي
//  لري. د ماشوم حاضري، نمرې، فیس… هره یوه تړلې «برخه» ده چې خپله نسخه
//  لري — تلیفون یوازې هغه اخلي چې له وروستي ځله وروسته بدلې شوې وي.
//  هماغه پاکټونه په Wi‑Fi کې کمپیوټر، او په انټرنټ کې پوست‌بکس ورکوي.
// ═══════════════════════════════════════════════════════════

/// د یوه کس بکس. تر څو چې سرپرست وي، همدا بکس يې دی — نوی تلیفون د
/// هماغه بکس کلي اخلي.
@DataClassName('LinkBox')
class LinkBoxes extends Table {
  TextColumn get id => text()();

  /// base64، ۳۲ بایټه. **یوازې په دې ډیټابیس او د هماغه کس په تلیفون
  /// کې** — پوست‌بکس ته هېڅکله نه ځي.
  TextColumn get key => text()();

  /// `parent` | `manager`
  TextColumn get role => text()();
  IntColumn get guardianId => integer().nullable().references(Guardians, #id)();
  IntColumn get userId => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// یوه تړلې برخه. `data == null` = دا برخه نور نشته (تلیفون يې دې هېره کړي).
@DataClassName('LinkPart')
class LinkParts extends Table {
  TextColumn get boxId => text()();

  /// `head`، `att:12`، `res:12`، `msg`…
  TextColumn get part => text()();
  IntColumn get v => integer()();

  /// د ناتړلي متن SHA‑256 — که هماغه وي، نه تړل کېږي او نه لېږل کېږي.
  TextColumn get hash => text()();
  TextColumn get data => text().nullable()();

  @override
  Set<Column> get primaryKey => {boxId, part};
}

/// یوه بلنه — ۱۶ شمېرې، چاپ شوې پاڼه، QR، یا د واټساپ لینک.
@DataClassName('LinkInvite')
class LinkInvites extends Table {
  /// له کوډه راوتلې پته — پوست‌بکس یوازې همدا پېژني.
  TextColumn get id => text()();
  TextColumn get boxId => text()();

  /// پخپله کوډ — چې هماغه پاڼه بیا چاپ شي؛ او له کوډه راوتلی کلي
  /// (base64) — چې د پتې له بدلېدو سره بلنه سمدلاسه بیا وتړل شي.
  TextColumn get code => text()();
  TextColumn get key => text()();
  TextColumn get data => text()();
  IntColumn get v => integer()();
  DateTimeColumn get expiresAt => dateTime()();
  IntColumn get maxUses => integer().withDefault(const Constant(4))();
  IntColumn get uses => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get createdByUserId => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// له تلیفونه راغلې غوښتنه. **هماغه غوښتنه څو ځله رسېدلی شي** (ځواب په
/// لار کې ورک شوی) — نو هره یوه یو ځل اجرا کېږي او ځواب يې ساتل کېږي.
@DataClassName('LinkCommand')
class LinkCommands extends Table {
  TextColumn get id => text()();
  TextColumn get boxId => text()();
  IntColumn get deviceId => integer().nullable()();
  TextColumn get kind => text()();

  /// تړلی ځواب.
  TextColumn get reply => text()();

  /// پوست‌بکس ته ویل شوی؟
  BoolColumn get told => boolean().withDefault(const Constant(false))();
  DateTimeColumn get at => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// د اړیکې څو شمېرې او نومونه — `v`، `cursor`، `relay`، `school`…
@DataClassName('LinkStateRow')
class LinkState extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// **څه بدل شول؟** — ډیټابیس يې پخپله لیکي (triggers)، نو هېڅ پاڼه نه شي
/// هېرولی چې تلیفون خبر کړي. `kind` د پاکټ نوم دی (`att`، `res`…)، `ref`
/// د شاګرد یا سرپرست شمېره.
@DataClassName('LinkDirtyRow')
class LinkDirty extends Table {
  TextColumn get kind => text()();
  IntColumn get ref => integer()();

  @override
  Set<Column> get primaryKey => {kind, ref};
}

/// د بدلون نیوونکي. `INSERT … WHERE NOT EXISTS` ځکه چې د `OR IGNORE`
/// حکم د بهرنۍ جملې له خوا بدلېږي.
List<String> get linkTriggers {
  final out = <String>[];
  void on(
    String table,
    String kind,
    String Function(String row) ref,
  ) {
    for (final (e, name, row) in [
      ('i', 'INSERT', 'NEW'),
      ('u', 'UPDATE', 'NEW'),
      ('d', 'DELETE', 'OLD'),
    ]) {
      final r = ref(row);
      out.add(
        'CREATE TRIGGER IF NOT EXISTS lk_${table}_$e '
        'AFTER $name ON $table WHEN $r IS NOT NULL BEGIN '
        "INSERT INTO link_dirty(kind, ref) SELECT '$kind', $r "
        "WHERE NOT EXISTS (SELECT 1 FROM link_dirty WHERE kind = '$kind' "
        'AND ref = $r); END',
      );
    }
  }

  // د یوه شاګرد یوه برخه — نوم يې هماغه د پاکټ نوم دی.
  for (final (table, part) in [
    ('attendances', 'att'),
    ('marks', 'res'),
    ('fee_invoices', 'fee'),
    ('leave_requests', 'leave'),
    ('hifz_records', 'hifz'),
    ('hifz_profiles', 'hifz'),
    ('enrollments', 'child'),
  ]) {
    on(table, part, (r) => '$r.student_id');
  }
  on('students', 'child', (r) => '$r.id');
  on(
    'fee_payments',
    'fee',
    (r) => '(SELECT student_id FROM fee_invoices WHERE id = $r.invoice_id)',
  );
  on('messages', 'msg', (r) => '$r.guardian_id');
  on('student_guardians', 'guard', (r) => '$r.guardian_id');
  on('guardians', 'guard', (r) => '$r.id');

  // یوازې د مدیر پاڼې.
  for (final t in [
    'app_notifications',
    'staff_attendances',
    'cash_entries',
    'app_users',
  ]) {
    on(t, 'boss', (_) => '0');
  }
  // د ټولو کورونو یوه برخه.
  for (final (table, part) in [
    ('exams', 'all-res'),
    ('exam_subjects', 'all-res'),
    ('time_slots', 'all-tt'),
    ('timetable_entries', 'all-tt'),
    ('teachers', 'all-tt'),
    ('subjects', 'all'),
    ('holidays', 'all-cal'),
    ('calendar_events', 'all-cal'),
    ('fee_types', 'all'),
    ('academic_years', 'all'),
    ('grades', 'all'),
    ('sections', 'all'),
    ('schools', 'all'),
  ]) {
    on(table, part, (_) => '0');
  }
  return out;
}
