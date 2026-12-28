import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

/// د حفظ درې ورځنۍ برخې.
enum HifzKind {
  sabaq('sabaq', 'سبق', 'نوی درس — نن څه یاد شول'),
  sabqi('sabqi', 'سبقي', 'د تېرو څو ورځو تکرار'),
  manzil('manzil', 'منزل', 'د زړو پارو دوره');

  final String key;
  final String _label;
  String get label => tr(_label);
  final String _hint;
  String get hint => tr(_hint);
  const HifzKind(this.key, this._label, this._hint);

  static HifzKind of(String k) => values.firstWhere((v) => v.key == k);
}

/// د ورځې درجه — له غوره تر «نه دی ویلی».
enum HifzGrade {
  excellent('excellent', 'ممتاز', 5),
  good('good', 'ښه', 4),
  fair('fair', 'منځنی', 3),
  weak('weak', 'کمزوری', 2),
  missed('missed', 'نه دی ویلی', 0);

  final String key;
  final String _label;
  String get label => tr(_label);
  final int score;
  const HifzGrade(this.key, this._label, this.score);

  static HifzGrade of(String k) =>
      values.where((v) => v.key == k).firstOrNull ?? HifzGrade.good;
}

/// هره پاره په معیاري (مدني) مصحف کې شل مخه ده.
const int pagesPerPara = 20;

/// د حفظ د یوه شاګرد د ورځې کرښه.
class HifzBoardRow {
  final int studentId;
  final String name;
  final String fatherName;
  final String? photoPath;
  final String? className;
  final String? teacherName;
  final HifzProfile profile;

  /// نن څه ثبت شوي.
  final Map<HifzKind, HifzRecord> today;

  /// وروستی سبق مخکې له نن — چې د نوي سبق پیل وړاندیز شي.
  final HifzRecord? lastSabaq;

  const HifzBoardRow({
    required this.studentId,
    required this.name,
    required this.fatherName,
    required this.profile,
    required this.today,
    this.photoPath,
    this.className,
    this.teacherName,
    this.lastSabaq,
  });

  Set<int> get doneParas => parseParas(profile.doneParas);
  bool get complete => HifzKind.values.every(today.containsKey);

  /// راتلونکی سبق — د تېر سبق له پایه.
  ({int para, double page}) get nextStart {
    final l = lastSabaq;
    if (l == null || l.toPage == null) return (para: l?.para ?? 30, page: 1);
    final end = l.toPage!;
    if (end >= pagesPerPara) {
      // ډېرې مدرسې له ۳۰مې پارې پیل کوي او شاته راځي.
      final next = l.para == 1 ? 1 : (l.para > 26 ? l.para - 1 : l.para + 1);
      return (para: next.clamp(1, 30), page: 1);
    }
    return (para: l.para, page: end + (end == end.roundToDouble() ? 1 : 0.5));
  }
}

Set<int> parseParas(String csv) => {
  for (final x in csv.split(','))
    if (int.tryParse(x.trim()) case final n? when n >= 1 && n <= 30) n,
};

/// د حفظ د یوه شاګرد د ټول پرمختګ لنډیز.
class HifzProgress {
  final Set<int> done;
  final double pagesThisMonth;
  final double pagesTotal;
  final double averageScore;
  final int recordedDays;
  final int missedDays;

  const HifzProgress({
    this.done = const {},
    this.pagesThisMonth = 0,
    this.pagesTotal = 0,
    this.averageScore = 0,
    this.recordedDays = 0,
    this.missedDays = 0,
  });

  double get percent => done.length / 30 * 100;
}

class HifzRepository {
  final AppDatabase db;
  HifzRepository(this.db);

  /// شاګردان د حفظ برخې ته داخلوي. هغه چې لا داخل دي، پرېښودل کېږي.
  Future<int> enroll(
    List<int> studentIds, {
    int? teacherId,
    double targetPages = 1,
    required Actor by,
  }) async {
    var n = 0;
    await db.transaction(() async {
      for (final id in studentIds) {
        final had = await (db.select(
          db.hifzProfiles,
        )..where((h) => h.studentId.equals(id))).getSingleOrNull();
        if (had != null) continue;
        await db
            .into(db.hifzProfiles)
            .insert(
              HifzProfilesCompanion.insert(
                studentId: Value(id),
                teacherId: Value(teacherId),
                targetPages: Value(targetPages),
              ),
            );
        n++;
      }
      await logAudit(
        db,
        action: 'create',
        entity: 'hifz_profiles',
        by: by,
        changes: {'count': n},
      );
    });
    return n;
  }

  Future<void> removeFromHifz(int studentId, {required Actor by}) async {
    // ورځني ریکارډونه پاتې کېږي — که بېرته راشي، تاریخچه يې شته.
    await (db.delete(
      db.hifzProfiles,
    )..where((h) => h.studentId.equals(studentId))).go();
    await logAudit(
      db,
      action: 'delete',
      entity: 'hifz_profiles',
      entityId: studentId,
      by: by,
    );
  }

  Future<HifzProfile?> profile(int studentId) => (db.select(
    db.hifzProfiles,
  )..where((h) => h.studentId.equals(studentId))).getSingleOrNull();

  Future<void> updateProfile(
    int studentId, {
    int? teacherId,
    double? targetPages,
    String? note,
  }) =>
      (db.update(
        db.hifzProfiles,
      )..where((h) => h.studentId.equals(studentId))).write(
        HifzProfilesCompanion(
          teacherId: Value(teacherId),
          targetPages: targetPages == null
              ? const Value.absent()
              : Value(targetPages),
          note: Value(note),
        ),
      );

  /// یوه پاره «بشپړه» یا «نا‌بشپړه» نښه کوي. د ۳۰مې له بشپړېدو سره
  /// د حفظ د ختم نېټه هم لیکل کېږي.
  Future<Set<int>> togglePara(int studentId, int para, {DateTime? at}) async {
    final p = await profile(studentId);
    if (p == null) return const {};
    final set = parseParas(p.doneParas);
    set.contains(para) ? set.remove(para) : set.add(para);
    final sorted = set.toList()..sort();
    await (db.update(
      db.hifzProfiles,
    )..where((h) => h.studentId.equals(studentId))).write(
      HifzProfilesCompanion(
        doneParas: Value(sorted.join(',')),
        completedOn: Value(set.length == 30 ? dateOnly(at ?? appNow()) : null),
      ),
    );
    return set;
  }

  /// د یوې ورځې تخته — ټول د حفظ شاګردان، نن څه پاتې دي.
  Future<List<HifzBoardRow>> board(
    DateTime date, {
    int? teacherId,
    String query = '',
  }) async {
    final day = dateOnly(date);
    final rows = await db
        .customSelect(
          '''
SELECT h.*, s.id AS sid,
       s.first_name || COALESCE(' ' || s.last_name, '') AS name,
       s.father_name AS father, s.photo_path AS photo,
       t.full_name AS teacher,
       (SELECT $sectionLabelSql FROM enrollments e
          JOIN sections sec ON sec.id = e.section_id
          JOIN grades g ON g.id = sec.grade_id
          WHERE e.student_id = s.id AND e.is_active = 1 LIMIT 1) AS label
FROM hifz_profiles h
JOIN students s ON s.id = h.student_id
LEFT JOIN teachers t ON t.id = h.teacher_id
WHERE s.deleted_at IS NULL AND s.status = 'active'
  ${teacherId == null ? '' : 'AND h.teacher_id = ?'}
  ${query.trim().isEmpty ? '' : "AND hit(s.first_name || ' ' || COALESCE(s.last_name,'') || ' ' || s.father_name, ?)"}
ORDER BY s.first_name, s.last_name
''',
          variables: [
            if (teacherId != null) Variable<int>(teacherId),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {
            db.hifzProfiles,
            db.hifzRecords,
            db.students,
            db.teachers,
            db.enrollments,
          },
        )
        .get();
    if (rows.isEmpty) return const [];

    final today = <int, Map<HifzKind, HifzRecord>>{};
    for (final r in await (db.select(
      db.hifzRecords,
    )..where((r) => r.date.equals(day))).get()) {
      today.putIfAbsent(r.studentId, () => {})[HifzKind.of(r.kind)] = r;
    }

    // وروستی سبق مخکې له نن — د هر شاګرد یو.
    final last = <int, HifzRecord>{};
    final lastRows = await db
        .customSelect(
          '''
SELECT r.* FROM hifz_records r
JOIN (SELECT student_id, MAX(date) AS d FROM hifz_records
      WHERE kind = 'sabaq' AND grade <> 'missed' AND date < ?
      GROUP BY student_id) m
  ON m.student_id = r.student_id AND m.d = r.date
WHERE r.kind = 'sabaq'
''',
          variables: [Variable<DateTime>(day)],
          readsFrom: {db.hifzRecords},
        )
        .get();
    for (final r in lastRows) {
      final rec = db.hifzRecords.map(r.data);
      last[rec.studentId] = rec;
    }

    return [
      for (final r in rows)
        HifzBoardRow(
          studentId: r.read<int>('sid'),
          name: r.read<String>('name'),
          fatherName: r.read<String>('father'),
          photoPath: r.data['photo'] as String?,
          className: r.data['label'] as String?,
          teacherName: r.data['teacher'] as String?,
          profile: db.hifzProfiles.map(r.data),
          today: today[r.read<int>('sid')] ?? const {},
          lastSabaq: last[r.read<int>('sid')],
        ),
    ];
  }

  /// د ورځې یوه برخه ثبتوي (که شته وي، سموي).
  Future<void> save({
    required int studentId,
    required DateTime date,
    required HifzKind kind,
    required int para,
    double? fromPage,
    double? toPage,
    String? surah,
    int mistakes = 0,
    HifzGrade grade = HifzGrade.good,
    String? note,
    int? teacherId,
    required Actor by,
  }) async {
    assert(para >= 1 && para <= 30);
    final day = dateOnly(date);
    final row = HifzRecordsCompanion.insert(
      studentId: studentId,
      teacherId: Value(teacherId),
      date: day,
      kind: kind.key,
      para: para,
      fromPage: Value(fromPage),
      toPage: Value(toPage),
      surah: Value(surah),
      mistakes: Value(mistakes),
      grade: Value(grade.key),
      note: Value(note),
      recordedByUserId: Value(by.id == 0 ? null : by.id),
      recordedAt: Value(appNow()),
    );
    await db.transaction(() async {
      await db
          .into(db.hifzRecords)
          .insert(
            row,
            onConflict: DoUpdate(
              (_) => row,
              target: [
                db.hifzRecords.studentId,
                db.hifzRecords.date,
                db.hifzRecords.kind,
              ],
            ),
          );
      // **د پارې پای = پاره بشپړه.** که سبق د پارې تر وروستي مخ
      // ورسېږي، پاره پخپله نښه کېږي — استاد يې بېله نه لیکي.
      if (kind == HifzKind.sabaq &&
          grade != HifzGrade.missed &&
          (toPage ?? 0) >= pagesPerPara) {
        final p = await profile(studentId);
        if (p != null && !parseParas(p.doneParas).contains(para)) {
          await togglePara(studentId, para, at: day);
        }
      }
    });
  }

  Future<void> removeRecord(int id) =>
      (db.delete(db.hifzRecords)..where((r) => r.id.equals(id))).go();

  Future<List<HifzRecord>> history(int studentId, {int limit = 60}) =>
      (db.select(db.hifzRecords)
            ..where((r) => r.studentId.equals(studentId))
            ..orderBy([
              (r) => OrderingTerm.desc(r.date),
              (r) => OrderingTerm.asc(r.kind),
            ])
            ..limit(limit))
          .get();

  Future<HifzProgress> progress(int studentId, {DateTime? monthStart}) async {
    final p = await profile(studentId);
    final since = monthStart ?? DateTime(appNow().year, appNow().month);
    final row = await db
        .customSelect(
          '''
SELECT
  COALESCE(SUM(CASE WHEN kind='sabaq' AND grade<>'missed'
    THEN COALESCE(to_page - from_page + 1, 0) END), 0) AS total,
  COALESCE(SUM(CASE WHEN kind='sabaq' AND grade<>'missed' AND date >= ?
    THEN COALESCE(to_page - from_page + 1, 0) END), 0) AS month,
  AVG(CASE grade WHEN 'excellent' THEN 5.0 WHEN 'good' THEN 4.0
    WHEN 'fair' THEN 3.0 WHEN 'weak' THEN 2.0 ELSE 0.0 END) AS score,
  COUNT(DISTINCT date) AS days,
  COUNT(DISTINCT CASE WHEN grade='missed' THEN date END) AS missed
FROM hifz_records WHERE student_id = ?
''',
          variables: [Variable<DateTime>(since), Variable<int>(studentId)],
          readsFrom: {db.hifzRecords},
        )
        .getSingle();
    return HifzProgress(
      done: parseParas(p?.doneParas ?? ''),
      pagesTotal: (row.data['total'] as num).toDouble(),
      pagesThisMonth: (row.data['month'] as num).toDouble(),
      averageScore: (row.data['score'] as num?)?.toDouble() ?? 0,
      recordedDays: row.read<int>('days'),
      missedDays: row.read<int>('missed'),
    );
  }

  /// څو شاګردان د حفظ دي، او نن د څو سبق ثبت شوی.
  Future<({int total, int recorded})> todaySummary(DateTime date) async {
    final row = await db
        .customSelect(
          '''
SELECT COUNT(*) AS total,
  SUM(CASE WHEN EXISTS (SELECT 1 FROM hifz_records r
    WHERE r.student_id = h.student_id AND r.kind = 'sabaq' AND r.date = ?)
    THEN 1 ELSE 0 END) AS done
FROM hifz_profiles h
JOIN students s ON s.id = h.student_id
WHERE s.deleted_at IS NULL AND s.status = 'active'
''',
          variables: [Variable<DateTime>(dateOnly(date))],
          readsFrom: {db.hifzProfiles, db.hifzRecords, db.students},
        )
        .getSingle();
    return (
      total: row.read<int>('total'),
      recorded: row.data['done'] as int? ?? 0,
    );
  }
}
