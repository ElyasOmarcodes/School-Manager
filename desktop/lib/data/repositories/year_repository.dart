import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

/// د کال په پای کې د یوه شاګرد برخلیک.
enum YearOutcome {
  promoted('promoted', 'ارتقا'),
  repeated('repeated', 'تکرار'),
  graduated('graduated', 'فراغت'),
  left('left', 'تللی');

  final String key;
  final String _label;
  String get label => tr(_label);
  const YearOutcome(this.key, this._label);

  static YearOutcome? of(String? k) =>
      values.where((v) => v.key == k).firstOrNull;
}

/// یو درسي کال له خپلو شمېرو سره.
class YearRow {
  final AcademicYear year;
  final int sections;
  final int students;
  final int promoted;
  final int repeated;
  final int graduated;
  final int left;
  final int exams;

  const YearRow({
    required this.year,
    this.sections = 0,
    this.students = 0,
    this.promoted = 0,
    this.repeated = 0,
    this.graduated = 0,
    this.left = 0,
    this.exams = 0,
  });
}

/// د ارتقا د لیست یوه کرښه — یو شاګرد، د کال پایله يې، او وړاندیز.
class PromotionRow {
  final int studentId;
  final int enrollmentId;
  final String name;
  final String fatherName;
  final String admissionNo;
  final int sectionId;
  final String sectionLabel;
  final String sectionName;
  final int gradeId;
  final int level;

  /// د کال ټولې نمرې — تش = هېڅ ازموینه يې نه ده ورکړې.
  final double? percent;
  final int failedSubjects;

  /// د حاضرۍ سلنه — تش = حاضري نه ده اخیستل شوې.
  final double? attendance;

  final YearOutcome suggested;

  /// د وړاندیز دلیل — «۷۲٪، ټول مضامین پاس».
  final String reason;

  const PromotionRow({
    required this.studentId,
    required this.enrollmentId,
    required this.name,
    required this.fatherName,
    required this.admissionNo,
    required this.sectionId,
    required this.sectionLabel,
    required this.sectionName,
    required this.gradeId,
    required this.level,
    required this.suggested,
    required this.reason,
    this.percent,
    this.failedSubjects = 0,
    this.attendance,
  });
}

class RolloverResult {
  final int newYearId;
  final int sections;
  final Map<YearOutcome, int> counts;

  /// هغه شاګردان چې په نوي کال کې ټولګی ورته ونه موندل شو.
  final List<String> unplaced;
  final String? backupPath;

  const RolloverResult({
    required this.newYearId,
    required this.sections,
    required this.counts,
    required this.unplaced,
    this.backupPath,
  });
}

/// **درسي کال او د هغه بدلول.**
///
/// **دا ولې د پروګرام تر ټولو مهمه برخه ده؟** ځکه چې پرته له دې،
/// هرڅه په لومړي کال کې بندېږي: د لسم شاګردان به تل لسم وي. نړیوال
/// سیستمونه ورته «Rollover» وايي — یو ځل په کال کې، یو درنه پرېکړه،
/// چې باید **مخکې له کولو ولیدل شي** او **بیک‌اپ ولري**.
class YearRepository {
  final AppDatabase db;
  YearRepository(this.db);

  Future<AcademicYear?> current() =>
      (db.select(db.academicYears)
            ..where((y) => y.isCurrent.equals(true))
            ..limit(1))
          .getSingleOrNull();

  Future<List<YearRow>> years() async {
    final rows = await db
        .customSelect(
          '''
SELECT y.*,
  (SELECT COUNT(*) FROM sections s WHERE s.academic_year_id = y.id) AS c_sec,
  -- روان کال: یوازې هغه چې **اوس** درس وايي (وتلي نه) — نو دا شمېر
  -- له ډاشبورډ سره یو وي. تېر کال: ټول هغه چې پکې وو.
  (SELECT COUNT(DISTINCT e.student_id) FROM enrollments e
     WHERE e.academic_year_id = y.id
       AND (y.is_current = 0 OR e.is_active = 1)) AS c_stu,
  (SELECT COUNT(*) FROM enrollments e
     WHERE e.academic_year_id = y.id AND e.outcome = 'promoted') AS c_pro,
  (SELECT COUNT(*) FROM enrollments e
     WHERE e.academic_year_id = y.id AND e.outcome = 'repeated') AS c_rep,
  (SELECT COUNT(*) FROM enrollments e
     WHERE e.academic_year_id = y.id AND e.outcome = 'graduated') AS c_gra,
  (SELECT COUNT(*) FROM enrollments e
     WHERE e.academic_year_id = y.id AND e.outcome = 'left') AS c_left,
  (SELECT COUNT(*) FROM exams x
     WHERE x.academic_year_id = y.id AND x.deleted_at IS NULL) AS c_ex
FROM academic_years y
ORDER BY y.starts_on DESC
''',
          readsFrom: {db.academicYears, db.sections, db.enrollments, db.exams},
        )
        .get();
    return [
      for (final r in rows)
        YearRow(
          year: db.academicYears.map(r.data),
          sections: r.read<int>('c_sec'),
          students: r.read<int>('c_stu'),
          promoted: r.read<int>('c_pro'),
          repeated: r.read<int>('c_rep'),
          graduated: r.read<int>('c_gra'),
          left: r.read<int>('c_left'),
          exams: r.read<int>('c_ex'),
        ),
    ];
  }

  Future<void> updateYear({
    required int id,
    required String label,
    required DateTime startsOn,
    required DateTime endsOn,
    required Actor by,
  }) async {
    await (db.update(db.academicYears)..where((y) => y.id.equals(id))).write(
      AcademicYearsCompanion(
        label: Value(label.trim()),
        startsOn: Value(dateOnly(startsOn)),
        endsOn: Value(dateOnly(endsOn)),
      ),
    );
    await logAudit(
      db,
      action: 'update',
      entity: 'academic_years',
      entityId: id,
      by: by,
    );
  }

  /// **د ارتقا وړاندیز** — له نمرو څخه، نه له اټکله.
  ///
  /// قاعده ساده ده، چې مدیر يې په یوه جمله کې تشریح کولی شي:
  ///   • که ازموینې وې: [passPercent] او ډېر + لږ تر [maxFailed]
  ///     ناکام مضامین ← ارتقا، که نه ← تکرار.
  ///   • که هېڅ ازموینه نه وه: ارتقا — یوه نه‌اخیستل شوې ازموینه د
  ///     شاګرد ګناه نه ده.
  ///   • وروستۍ درجه: فراغت.
  /// مدیر هره یوه په لاس بدلولی شي.
  Future<List<PromotionRow>> promotionPlan({
    double passPercent = 40,
    int maxFailed = 2,
  }) async {
    final year = await current();
    if (year == null) return const [];

    final rows = await db
        .customSelect(
          '''
SELECT s.id AS sid, s.first_name || COALESCE(' ' || s.last_name, '') AS name,
       s.father_name AS father, s.admission_no AS adm, e.id AS eid,
       sec.id AS sec_id, sec.name AS sec_name, g.id AS gid, g.level AS level,
       $sectionLabelSql AS label,
       (SELECT COUNT(*) FROM attendances a WHERE a.student_id = s.id
          AND a.session_id = 0 AND a.status IN ('present','late')
          AND a.date >= ? AND a.date <= ?) AS att_ok,
       (SELECT COUNT(*) FROM attendances a WHERE a.student_id = s.id
          AND a.session_id = 0 AND a.status IN ('present','late','absent')
          AND a.date >= ? AND a.date <= ?) AS att_all
FROM enrollments e
JOIN students s ON s.id = e.student_id AND s.deleted_at IS NULL
JOIN sections sec ON sec.id = e.section_id
JOIN grades g ON g.id = sec.grade_id
WHERE e.is_active = 1 AND e.academic_year_id = ?
  AND s.status IN ('active', 'suspended')
ORDER BY g.level, sec.name, e.roll_no, s.first_name
''',
          variables: [
            Variable<DateTime>(year.startsOn),
            Variable<DateTime>(year.endsOn),
            Variable<DateTime>(year.startsOn),
            Variable<DateTime>(year.endsOn),
            Variable<int>(year.id),
          ],
          readsFrom: {
            db.enrollments,
            db.students,
            db.sections,
            db.grades,
            db.attendances,
          },
        )
        .get();

    final maxLevel = await _maxLevel();
    final marks = await _yearMarks(year.id);

    return [
      for (final r in rows)
        () {
          final sid = r.read<int>('sid');
          final level = r.read<int>('level');
          final m = marks[sid];
          final all = r.read<int>('att_all');
          final passed =
              m == null || (m.percent >= passPercent && m.failed <= maxFailed);
          final outcome = !passed
              ? YearOutcome.repeated
              : level >= maxLevel
              ? YearOutcome.graduated
              : YearOutcome.promoted;
          final reason = m == null
              ? tr('هېڅ ازموینه نه لري')
              : tr('{0}٪{1}', [
                  m.percent.toStringAsFixed(0),
                  m.failed == 0
                      ? tr(' — ټول مضامین پاس')
                      : tr(' — {0} مضمون ناکام', [m.failed]),
                ]);
          return PromotionRow(
            studentId: sid,
            enrollmentId: r.read<int>('eid'),
            name: r.read<String>('name'),
            fatherName: r.read<String>('father'),
            admissionNo: r.read<String>('adm'),
            sectionId: r.read<int>('sec_id'),
            sectionLabel: r.read<String>('label'),
            sectionName: r.read<String>('sec_name'),
            gradeId: r.read<int>('gid'),
            level: level,
            percent: m?.percent,
            failedSubjects: m?.failed ?? 0,
            attendance: all == 0 ? null : r.read<int>('att_ok') / all * 100,
            suggested: outcome,
            reason: reason,
          );
        }(),
    ];
  }

  Future<int> _maxLevel() async {
    final row = await db
        .customSelect(
          'SELECT MAX(level) AS m FROM grades',
          readsFrom: {db.grades},
        )
        .getSingle();
    return row.data['m'] as int? ?? 0;
  }

  /// د کال د ټولو ازموینو پایله — د هرې ازموینې د وزن له مخې.
  Future<Map<int, ({double percent, int failed})>> _yearMarks(
    int yearId,
  ) async {
    final exams =
        await (db.select(db.exams)
              ..where((e) => e.academicYearId.equals(yearId))
              ..where((e) => e.deletedAt.isNull()))
            .get();
    if (exams.isEmpty) return const {};

    // د هرې ازموینې × مضمون نمره — او د هرې ازموینې وزن. میاشتنۍ (وزن ۰)
    // په کال کې نه شمېرل کېږي — مګر دا چې بله هېڅ ازموینه نه وي.
    final counted = exams.any((e) => e.weightPercent > 0);
    final weight = {
      for (final e in exams)
        if (!counted || e.weightPercent > 0)
          e.id: counted ? e.weightPercent : 1,
    };
    final rows = await db
        .customSelect(
          '''
SELECT m.student_id AS sid, es.exam_id AS eid, es.subject_id AS sub,
       es.full_mark AS fm, es.pass_mark AS pm,
       COALESCE(m.obtained, 0) AS got
FROM marks m
JOIN exam_subjects es ON es.id = m.exam_subject_id
JOIN exams x ON x.id = es.exam_id
WHERE x.academic_year_id = ? AND x.deleted_at IS NULL
  AND x.id IN (${weight.keys.join(',')})
  AND (m.obtained IS NOT NULL OR m.is_absent = 1)
''',
          variables: [Variable<int>(yearId)],
          readsFrom: {db.marks, db.examSubjects, db.exams},
        )
        .get();

    // شاګرد → ازموینه → (ترلاسه، بشپړ)
    final perExam = <int, Map<int, List<double>>>{};
    // شاګرد → مضمون → (ترلاسه، بشپړ، د پاس حد)
    final perSubject = <int, Map<int, List<double>>>{};
    for (final r in rows) {
      final sid = r.read<int>('sid');
      final got = (r.data['got'] as num).toDouble();
      final fm = (r.data['fm'] as num).toDouble();
      final pm = (r.data['pm'] as num).toDouble();
      final e = perExam
          .putIfAbsent(sid, () => {})
          .putIfAbsent(r.read<int>('eid'), () => [0, 0]);
      e[0] += got;
      e[1] += fm;
      final sub = perSubject
          .putIfAbsent(sid, () => {})
          .putIfAbsent(r.read<int>('sub'), () => [0, 0, 0]);
      // هماغه حساب چې د پایلو پاڼه يې کوي: د ازموینې ونډه، نه خامه نمره.
      final k = counted && fm > 0 ? weight[r.read<int>('eid')]! / fm : 1.0;
      sub[0] += got * k;
      sub[1] += fm * k;
      sub[2] += pm * k;
    }

    return {
      for (final entry in perExam.entries)
        entry.key: () {
          var sum = 0.0, w = 0.0;
          for (final e in entry.value.entries) {
            if (e.value[1] == 0) continue;
            final wt = weight[e.key]!.toDouble();
            sum += e.value[0] / e.value[1] * 100 * wt;
            w += wt;
          }
          final failed = perSubject[entry.key]!.values
              .where((s) => s[0] + 1e-6 < s[2])
              .length;
          return (percent: w == 0 ? 0.0 : sum / w, failed: failed);
        }(),
    };
  }

  /// یوه بشپړه کاپي د ډیټابیس تر څنګ — مخکې له بدلولو.
  ///
  /// `VACUUM INTO` د پرانیستي ډیټابیس روغه کاپي اخلي، پرته له دې چې
  /// څوک پروګرام بند کړي.
  Future<String?> snapshot(String databasePath, String tag) async {
    final dir = Directory(p.join(p.dirname(databasePath), 'backups'));
    await dir.create(recursive: true);
    final safe = tag.replaceAll(RegExp(r'[^0-9A-Za-z؀-ۿ_-]'), '-');
    var file = File(p.join(dir.path, 'before-$safe.db'));
    for (var i = 2; await file.exists(); i++) {
      file = File(p.join(dir.path, 'before-$safe-$i.db'));
    }
    await db.customStatement('VACUUM INTO ?', [file.path]);
    return file.path;
  }

  /// **د کال بدلول** — ټول په یوه راکړه‌ورکړه کې: یا هرڅه، یا هېڅ.
  ///
  /// [decisions]: شاګرد ← برخلیک. [targets]: شاګرد ← د زوړ کال هغه
  /// بخش چې نوی معادل يې باید ورته ورکړل شي (اختیاري؛ که نه وي،
  /// په راتلونکې درجه کې هماغه نوم لرونکی جز ټاکل کېږي).
  Future<RolloverResult> rollover({
    required String newLabel,
    required DateTime startsOn,
    required DateTime endsOn,
    required Map<int, YearOutcome> decisions,
    required Actor by,
    String? databasePath,
    DateTime? at,
  }) async {
    final old = await current();
    if (old == null) throw StateError('هېڅ روان درسي کال نشته.');
    if (newLabel.trim().isEmpty) throw StateError('د نوي کال نوم ولیکئ.');
    if (!endsOn.isAfter(startsOn)) {
      throw StateError('د کال پای باید له پیله وروسته وي.');
    }

    String? backup;
    if (databasePath != null) {
      backup = await snapshot(databasePath, old.label);
    }

    final now = at ?? appNow();
    final plan = await promotionPlan();

    return db.transaction(() async {
      await (db.update(
        db.academicYears,
      )..where((y) => y.id.equals(old.id))).write(
        AcademicYearsCompanion(
          isCurrent: const Value(false),
          closedAt: Value(now),
        ),
      );
      final newYearId = await db
          .into(db.academicYears)
          .insert(
            AcademicYearsCompanion.insert(
              label: newLabel.trim(),
              startsOn: dateOnly(startsOn),
              endsOn: dateOnly(endsOn),
              isCurrent: const Value(true),
            ),
          );

      // ── بخشونه — هماغه جوړښت، نوی کال ────────────────────
      final oldSections = await (db.select(
        db.sections,
      )..where((s) => s.academicYearId.equals(old.id))).get();
      final gradeLevel = {
        for (final g in await db.select(db.grades).get()) g.id: g.level,
      };
      final moved = <int, int>{}; // زوړ بخش ← نوی
      final byLevel = <int, List<Section>>{};
      for (final s in oldSections) {
        final id = await db
            .into(db.sections)
            .insert(
              SectionsCompanion.insert(
                gradeId: s.gradeId,
                academicYearId: newYearId,
                name: s.name,
                capacity: Value(s.capacity),
                headTeacherId: Value(s.headTeacherId),
                room: Value(s.room),
              ),
            );
        moved[s.id] = id;
        byLevel
            .putIfAbsent(gradeLevel[s.gradeId] ?? 0, () => [])
            .add(s.copyWith(id: id));
        // **مهالویش او د حاضرۍ ناستې لېږدېږي، نه کاپي کېږي.** که کاپي
        // شوي وای، یو استاد به په زوړ او نوي کال کې «ټکر» درلود.
        await (db.update(db.timetableEntries)
              ..where((t) => t.sectionId.equals(s.id)))
            .write(TimetableEntriesCompanion(sectionId: Value(id)));
        await (db.update(db.attendanceSessions)
              ..where((t) => t.sectionId.equals(s.id)))
            .write(AttendanceSessionsCompanion(sectionId: Value(id)));
      }
      final levels = byLevel.keys.toList()..sort();

      // ── شاګردان ────────────────────────────────────────────
      final counts = {for (final o in YearOutcome.values) o: 0};
      final unplaced = <String>[];
      final roll = <int, int>{};

      // هغه شاګرد چې پرېکړه يې نه ده ورکړل شوې، وړاندیز يې پلي کېږي —
      // هېڅوک په زوړ کال کې «ژوندی» نه پاتې کېږي.
      for (final row in plan) {
        final outcome = decisions[row.studentId] ?? row.suggested;
        counts[outcome] = counts[outcome]! + 1;

        await (db.update(
          db.enrollments,
        )..where((e) => e.id.equals(row.enrollmentId))).write(
          EnrollmentsCompanion(
            isActive: const Value(false),
            leftOn: Value(now),
            outcome: Value(outcome.key),
          ),
        );

        if (outcome == YearOutcome.graduated || outcome == YearOutcome.left) {
          await _exit(
            row.studentId,
            status: outcome == YearOutcome.graduated ? 'graduated' : 'dropped',
            at: now,
          );
          continue;
        }

        int? target;
        if (outcome == YearOutcome.repeated) {
          target = moved[row.sectionId];
        } else {
          final next = levels.where((l) => l > row.level).firstOrNull;
          final options = next == null ? const <Section>[] : byLevel[next]!;
          target =
              (options.where((s) => s.name == row.sectionName).firstOrNull ??
                      options.firstOrNull)
                  ?.id;
        }
        if (target == null) {
          unplaced.add(row.name);
          continue;
        }
        final no = (roll[target] ?? 0) + 1;
        roll[target] = no;
        await db
            .into(db.enrollments)
            .insert(
              EnrollmentsCompanion.insert(
                studentId: row.studentId,
                sectionId: target,
                academicYearId: newYearId,
                rollNo: Value(no),
                enrolledOn: Value(now),
              ),
            );
      }

      // پاتې شوني — د ړنګ شویو شاګردانو نوم‌لیکنې.
      await (db.update(db.enrollments)
            ..where((e) => e.academicYearId.equals(old.id))
            ..where((e) => e.isActive.equals(true)))
          .write(
            EnrollmentsCompanion(
              isActive: const Value(false),
              leftOn: Value(now),
              outcome: const Value('left'),
            ),
          );

      await logAudit(
        db,
        action: 'rollover',
        entity: 'academic_years',
        entityId: newYearId,
        by: by,
        changes: {
          'from': old.label,
          'to': newLabel,
          for (final c in counts.entries) c.key.key: c.value,
        },
      );

      return RolloverResult(
        newYearId: newYearId,
        sections: moved.length,
        counts: counts,
        unplaced: unplaced,
        backupPath: backup,
      );
    });
  }

  /// **یو شاګرد له ښوونځي وځي** — او ټول پسې تړلي شیان ورسره تړل
  /// کېږي: نوم‌لیکنه، د لیلیې بستر. (امانت کتابونه نه — هغه باید په
  /// ریښتیا بېرته راشي، نو په «ځنډېدلي» کې پاتې کېږي.)
  Future<void> _exit(
    int studentId, {
    required String status,
    required DateTime at,
  }) async {
    await (db.update(db.students)..where((s) => s.id.equals(studentId))).write(
      StudentsCompanion(status: Value(status), updatedAt: Value(at)),
    );
    await (db.update(db.hostelStays)
          ..where((h) => h.studentId.equals(studentId))
          ..where((h) => h.toDate.isNull()))
        .write(HostelStaysCompanion(toDate: Value(dateOnly(at))));
  }

  /// **بېرته راغی.** که د روان کال نوم‌لیکنه يې د وتلو پر مهال تړل شوې
  /// وي، هماغه بېرته پرانیستل کېږي — نو سمدستي په خپل ټولګي کې دی.
  Future<void> _reopen(int studentId) async {
    final mine = db.select(db.enrollments)
      ..where((e) => e.studentId.equals(studentId));
    final all = await mine.get();
    if (all.any((e) => e.isActive)) return;
    final year = await current();
    final last = all
        .where((e) => e.academicYearId == year?.id && e.outcome != null)
        .lastOrNull;
    if (last == null) return;
    await (db.update(db.enrollments)..where((e) => e.id.equals(last.id))).write(
      const EnrollmentsCompanion(
        isActive: Value(true),
        leftOn: Value(null),
        outcome: Value(null),
      ),
    );
  }

  /// د یوه شاګرد وتل د کال په منځ کې — فارغ، لېږدېدلی، پرېښی.
  ///
  /// دا د پروفایل د «حالت» بدلول هم کاروي، نو هرڅه همغږي پاتې کېږي.
  Future<void> changeStatus({
    required int studentId,
    required String status,
    required Actor by,
    DateTime? at,
  }) async {
    final now = at ?? appNow();
    await db.transaction(() async {
      if (status == 'active' || status == 'suspended') {
        await (db.update(
          db.students,
        )..where((s) => s.id.equals(studentId))).write(
          StudentsCompanion(status: Value(status), updatedAt: Value(now)),
        );
        await _reopen(studentId);
      } else {
        await _exit(studentId, status: status, at: now);
        await (db.update(db.enrollments)
              ..where((e) => e.studentId.equals(studentId))
              ..where((e) => e.isActive.equals(true)))
            .write(
              EnrollmentsCompanion(
                isActive: const Value(false),
                leftOn: Value(now),
                outcome: Value(status == 'graduated' ? 'graduated' : 'left'),
              ),
            );
      }
      await logAudit(
        db,
        action: 'update',
        entity: 'students',
        entityId: studentId,
        by: by,
        changes: {'status': status},
      );
    });
  }

  /// د شاګرد د کلونو تاریخچه — «په کوم کال، کوم ټولګی، څه پایله».
  Future<List<({String year, String section, String? outcome, bool active})>>
  history(int studentId) async {
    final rows = await db
        .customSelect(
          '''
SELECT y.label AS year, $sectionLabelSql AS label, e.outcome AS outcome,
       e.is_active AS active
FROM enrollments e
JOIN academic_years y ON y.id = e.academic_year_id
JOIN sections sec ON sec.id = e.section_id
JOIN grades g ON g.id = sec.grade_id
WHERE e.student_id = ?
ORDER BY y.starts_on DESC, e.enrolled_on DESC
''',
          variables: [Variable<int>(studentId)],
          readsFrom: {db.enrollments, db.academicYears, db.sections, db.grades},
        )
        .get();
    return [
      for (final r in rows)
        (
          year: r.read<String>('year'),
          section: r.read<String>('label'),
          outcome: r.data['outcome'] as String?,
          active: r.read<int>('active') == 1,
        ),
    ];
  }
}
