import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/utils/clock.dart';
import 'package:school_manager/core/utils/photo_store.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/actor.dart';
import 'package:school_manager/data/repositories/attendance_repository.dart';
import 'package:school_manager/data/repositories/audit_repository.dart';
import 'package:school_manager/data/repositories/dashboard_repository.dart';
import 'package:school_manager/data/repositories/exam_repository.dart';
import 'package:school_manager/data/repositories/fee_repository.dart';
import 'package:school_manager/data/repositories/health_repository.dart';
import 'package:school_manager/data/repositories/leave_repository.dart';
import 'package:school_manager/data/repositories/message_repository.dart';
import 'package:school_manager/data/repositories/report_repository.dart';
import 'package:school_manager/data/repositories/staff_repository.dart';
import 'package:school_manager/data/repositories/student_repository.dart';
import 'package:school_manager/data/repositories/teacher_repository.dart';
import 'package:school_manager/data/repositories/timetable_repository.dart';
import 'package:school_manager/data/repositories/year_repository.dart';

import 'support/demo.dart';

/// **د ډیټابیس همغږي — پر بشپړ ډیمو ډیټابیس.**
///
/// دلته یوه برخه نه، بلکې د برخو **تړاو** ازمویل کېږي: چې یو شی بدل
/// شي، نور ټول باید سم پاتې شي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareDemo);
  tearDownAll(disposeDemo);

  Future<int> count(AppDatabase db, String sql) async =>
      (await db.customSelect(sql).getSingle()).data.values.first as int;

  Future<Exam> examOf(ExamRepository r, String type) async =>
      (await r.list()).firstWhere((e) => e.exam.examType == type).exam;

  /// کلنۍ ازموینه، بې نمرو.
  Future<Exam> blankFinal(AppDatabase db, ExamRepository exams) async {
    final fin = await examOf(exams, 'final');
    await db.customStatement(
      'DELETE FROM marks WHERE exam_subject_id IN '
      '(SELECT id FROM exam_subjects WHERE exam_id = ${fin.id})',
    );
    return fin;
  }

  test('بې‌اجزا درجه هېڅ ځای بې‌ځایه «—» نه لري', () async {
    final db = openDemo();
    final whole = await count(
      db,
      "SELECT COUNT(*) FROM enrollments e JOIN sections s ON s.id = e.section_id "
      "WHERE e.is_active = 1 AND TRIM(s.name) = ''",
    );
    expect(whole, greaterThan(0), reason: 'ډیمو باید دا حالت ولري');
    final labels = <String>[
      for (final r in (await StudentRepository(
        db,
      ).list(filter: const StudentFilter(), limit: 500)).items)
        r.className,
    ];
    final teachers = TeacherRepository(db);
    for (final t in await db.select(db.teachers).get()) {
      final p = await teachers.profile(t.id);
      labels.addAll(p!.load.map((l) => l.classLabel));
      labels.addAll(p.homeroom.map((h) => h.label));
    }
    expect(labels, contains('درجه تاسعه'));
    expect(labels.where((l) => l.trim().endsWith('—')), isEmpty);
  });

  test('د فعالیت تاریخچه: بشپړ نوم، نه «admin»', () async {
    final db = openDemo();
    final admin = (await db.select(db.appUsers).get()).firstWhere(
      (u) => u.username == 'admin',
    );
    await db
        .into(db.auditLogs)
        .insert(
          AuditLogsCompanion.insert(
            userId: Value(admin.id),
            userName: const Value('admin'),
            action: 'create',
            entity: 'teachers',
            at: Value(DateTime(2099)),
          ),
        );
    final rows = await AuditRepository(db).list(limit: 1);
    expect(rows.single.who, admin.fullName);
    // لټون هم د بشپړ نوم له مخې کار کوي.
    final found = await AuditRepository(db).list(query: admin.fullName);
    expect(found, isNotEmpty);
  });

  group('د ازموینې څلور حالتونه', () {
    test('بې نمرو ازموینه: هېڅوک «ناکام» نه دی او درجه نه لري', () async {
      final db = openDemo();
      final exams = ExamRepository(db);
      final fin = await blankFinal(db, exams);
      final rows = await exams.results(examId: fin.id);
      expect(rows, isNotEmpty);
      expect(rows.every((r) => r.outcome == ExamOutcome.none), isTrue);
      expect(rows.every((r) => r.rank == 0), isTrue);
      expect(rows.any((r) => r.passedAll || r.failed.isNotEmpty), isFalse);
      final failed = await exams.results(
        examId: fin.id,
        filter: const ResultFilter(outcome: 'failed'),
      );
      expect(failed, isEmpty);
      final pending = await exams.results(
        examId: fin.id,
        filter: const ResultFilter(outcome: 'pending'),
      );
      expect(pending.length, rows.length);
    });

    test('یوه نمره = نیمګړې؛ سلنه یوازې د ثبت شوي مضمون', () async {
      final db = openDemo();
      final exams = ExamRepository(db);
      final fin = await blankFinal(db, exams);
      final first = (await exams.results(examId: fin.id)).first;
      final es = await db
          .customSelect(
            'SELECT es.id AS id FROM exam_subjects es '
            'JOIN enrollments en ON en.student_id = ? AND en.is_active = 1 '
            'JOIN sections sec ON sec.id = en.section_id '
            'AND sec.grade_id = es.grade_id WHERE es.exam_id = ? LIMIT 1',
            variables: [Variable<int>(first.student.id), Variable<int>(fin.id)],
          )
          .getSingle();
      Future<void> save(double? v) => exams.saveMarks(
        examSubjectId: es.read<int>('id'),
        byStudent: {first.student.id: (obtained: v, isAbsent: false)},
        byUserId: 1,
      );
      Future<ResultRow> mine() async => (await exams.results(
        examId: fin.id,
      )).firstWhere((r) => r.student.id == first.student.id);

      await save(48);
      var r = await mine();
      expect(r.outcome, ExamOutcome.partial);
      expect(r.percent, 80); // ۴۸ له ۶۰
      expect(r.percentOfAll, lessThan(80));
      expect(r.rank, 1);
      final story = await exams.studentResult(
        examId: fin.id,
        studentId: first.student.id,
      );
      expect(story!.outcome, ExamOutcome.partial);

      // پاکول — نمره له منځه ځي، صفر نه پاتې کېږي.
      await save(null);
      r = await mine();
      expect(r.outcome, ExamOutcome.none);
    });

    test('لټون درجه نه بدلوي', () async {
      final db = openDemo();
      final exams = ExamRepository(db);
      final mid = await examOf(exams, 'midterm');
      final grade = (await AcademicRepository(db).grades()).first;
      final all = await exams.results(
        examId: mid.id,
        filter: ResultFilter(gradeId: grade.id),
      );
      final low = all.lastWhere((r) => r.rank > 1);
      final found = await exams.results(
        examId: mid.id,
        filter: ResultFilter(gradeId: grade.id, query: low.student.admissionNo),
      );
      expect(found.single.rank, low.rank);

      final ids = [for (final e in await exams.list()) e.exam.id];
      final comb = (await exams.board(
        ids,
        filter: ResultFilter(gradeId: grade.id),
      )).rows;
      final last = comb.lastWhere((r) => r.rank > 0);
      final one = (await exams.board(
        ids,
        filter: ResultFilter(
          gradeId: grade.id,
          query: last.student.admissionNo,
        ),
      )).rows;
      expect(one.single.rank, last.rank);
    });
  });

  group('ټولګي او کتابونه ړنګول', () {
    test('شاګردان یا تاریخچه لري ← په ساده ژبه انکار، تېروتنه نه', () async {
      final db = openDemo();
      final academic = AcademicRepository(db);
      for (final g in await academic.gradesWithSections()) {
        for (final s in g.sections) {
          expect(await academic.deleteSection(s.sectionId), isNotNull);
        }
        expect(await academic.deleteGrade(g.grade.id), isNotNull);
      }
      expect(await count(db, 'SELECT COUNT(*) FROM grades'), greaterThan(5));
    });

    test('تش ټولګی له کتابونو او مهالویش سره پاک ړنګېږي', () async {
      final db = openDemo();
      final academic = AcademicRepository(db);
      final id = await academic.addGrade(name: 'ازمایښتي درجه');
      final sec = await academic.addSection(gradeId: id, name: '');
      final sub = await db
          .into(db.subjects)
          .insert(SubjectsCompanion.insert(name: 'فن', gradeId: Value(id)));
      final slot = (await db.select(db.timeSlots).get()).first;
      await db
          .into(db.timetableEntries)
          .insert(
            TimetableEntriesCompanion.insert(
              sectionId: sec,
              dayOfWeek: everyDay,
              slotId: slot.id,
              subjectId: sub,
            ),
          );
      expect(await academic.deleteGrade(id), isNull);
      expect(
        await count(db, 'SELECT COUNT(*) FROM subjects WHERE grade_id = $id'),
        0,
      );
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    });
  });

  test('د اونۍ رخصتي: ناستې ورسره بدلېږي، ډاشبورډ خبرېږي', () async {
    final db = openDemo();
    final academic = AcademicRepository(db);
    final before = (await db.select(db.attendanceSessions).get()).first.days;
    expect(before.contains('4'), isFalse);
    await academic.setWeekend({5});
    final after = (await db.select(db.attendanceSessions).get()).first.days;
    expect(after, '1,2,3,4,6,7');
    expect(weekendSet((await academic.school())!.weekendDays), {5});

    // د ډیمو «نن» یکشنبه ده — که يې رخصتي کړو، ډاشبورډ باید ووايي.
    await academic.setWeekend({7});
    final dash = await DashboardRepository(db).load(now: demoToday);
    expect(dash.isWeekend, isTrue);
  });

  test('د کارمند سمون: ساتل، پلټنه، او یو شان حالتونه', () async {
    final db = openDemo();
    final repo = StaffRepository(db);
    final one = (await repo.list()).items.first.staff;
    await repo.update(
      id: one.id,
      patch: const StaffMembersCompanion(
        jobTitle: Value('خزانه‌دار'),
        status: Value('on_leave'),
      ),
      byUserId: 1,
      byUserName: 'admin',
    );
    final away = await repo.list(filter: const StaffFilter(status: 'on_leave'));
    expect(away.items.map((r) => r.staff.id), contains(one.id));
    expect(
      await count(
        db,
        "SELECT COUNT(*) FROM audit_logs WHERE entity = 'staff_members' "
        "AND action = 'update' AND entity_id = ${one.id}",
      ),
      1,
    );
    // `leave` زوړ کلی دی — په هېڅ ځای کې نه دی پاتې.
    expect(
      await count(
        db,
        "SELECT (SELECT COUNT(*) FROM teachers WHERE status = 'leave') + "
        "(SELECT COUNT(*) FROM staff_members WHERE status = 'leave')",
      ),
      0,
    );
  });

  test('د عکسونو پوښۍ: استاد او شاګرد ګډ نه دي', () async {
    final dir = Directory.systemTemp.createTempSync('sm-photo');
    addTearDown(() => dir.deleteSync(recursive: true));
    final src = File('${dir.path}/x.png')..writeAsBytesSync([1, 2, 3]);
    final path = '${dir.path}/school.db';
    final a = await PhotoStore(path).saveFile('0001', src);
    final b = await PhotoStore(path, kind: 'teachers').saveFile('0001', src);
    expect(a, isNot(b));
    expect(PhotoStore(path, kind: 'staff').find('0001'), isNull);
    expect(await PhotoStore(path).saveLogo(src), contains('logo-'));
  });

  test('اجازې: نوم، درجه او لامل فلټرونه', () async {
    final db = openDemo();
    final repo = LeaveRepository(db);
    final all = await repo.list(status: null, limit: 500);
    final one = all.items.first;
    final named = await repo.list(
      status: null,
      query: one.student.admissionNo,
      limit: 500,
    );
    expect(named.items.every((r) => r.student.id == one.student.id), isTrue);
    expect(named.total, named.items.length);
    final sick = await repo.list(status: null, reason: 'sick', limit: 500);
    expect(sick.items.every((r) => r.request.reasonType == 'sick'), isTrue);
    final g = (await AcademicRepository(db).grades()).first;
    final inGrade = await repo.list(status: null, gradeId: g.id, limit: 500);
    expect(inGrade.items.every((r) => r.className!.startsWith(g.name)), isTrue);
    expect(inGrade.total, lessThan(all.total));
  });

  test('پیغام: نېټه او شمېر په ختیځو شمېرو', () {
    expect(
      renderTemplate('{student} — {date} — {count} — {nope}', {
        'student': 'احمد 2',
        'date': '1405/02/20',
        'count': '3',
      }),
      'احمد 2 — ۱۴۰۵/۰۲/۲۰ — ۳ — {nope}',
    );
    // د ښوونځي نوم پخپله له «د» پیلېږي — یو ځل بس دی.
    const own = {'school': 'د دارالعلوم نور مدرسه'};
    expect(
      renderTemplate('د {school} مدیریت', own),
      'د دارالعلوم نور مدرسه مدیریت',
    );
    expect(renderTemplate('په {school} کې', own), 'په دارالعلوم نور مدرسه کې');
    expect(
      renderTemplate('په {school} کې', {'school': 'نور لیسه'}),
      'په نور لیسه کې',
    );
  });

  test('ختیځ تلیفونونه موندل کېږي او په یوه کېکاږنه سمېږي', () async {
    final db = openDemo();
    final health = HealthRepository(db);
    bool found(HealthReport r) =>
        r.issues.any((i) => i.key == 'eastern_digits');
    expect(found(await health.check()), isFalse);
    await db.customStatement(
      "UPDATE guardians SET phone = '۰۷۰۰۱۲۳۴۵۶' WHERE id = 1",
    );
    expect(found(await health.check()), isTrue);
    await health.fix('eastern_digits', by: const Actor(1, 'admin'));
    expect(found(await health.check()), isFalse);
    final g = await (db.select(
      db.guardians,
    )..where((x) => x.id.equals(1))).getSingle();
    expect(g.phone, '0700123456');
  });

  test('د پروفایل ثبت د پلار دنده نه پاکوي', () async {
    final db = openDemo();
    final link = (await db.select(db.studentGuardians).get()).firstWhere(
      (x) => x.isPrimary,
    );
    await db.customStatement(
      "UPDATE guardians SET occupation = 'بزګر' WHERE id = ${link.guardianId}",
    );
    await StudentRepository(db).upsertPrimaryGuardian(
      studentId: link.studentId,
      fullName: 'نوی نوم',
      relation: 'father',
      phone: '0700000000',
    );
    final g = await (db.select(
      db.guardians,
    )..where((x) => x.id.equals(link.guardianId))).getSingle();
    expect(g.fullName, 'نوی نوم');
    expect(g.occupation, 'بزګر');
  });

  test('تعلیق شوی شاګرد په نوې حاضري کې نه راځي', () async {
    final db = openDemo();
    final att = AttendanceRepository(db);
    final row = await db
        .customSelect(
          "SELECT s.id AS id, e.section_id AS sec FROM students s "
          "JOIN enrollments e ON e.student_id = s.id AND e.is_active = 1 "
          "WHERE s.status = 'suspended' LIMIT 1",
        )
        .getSingle();
    final roster = await att.roster(
      sectionId: row.read<int>('sec'),
      date: demoToday.add(const Duration(days: 1)),
    );
    expect(roster, isNotEmpty);
    expect(roster.any((r) => r.student.id == row.read<int>('id')), isFalse);
  });

  test('تعلیق شوی شاګرد بې حاضرۍ د میاشتې راپور ته نه راځي', () async {
    final db = openDemo();
    final m = calendarMonth(demoToday);
    final table = await ReportRepository(db).attendance(month: demoToday);
    Future<Set<String>> adms(String where) async => {
      for (final r in await db.customSelect('''
SELECT s.admission_no AS adm FROM students s
JOIN enrollments e ON e.student_id = s.id AND e.is_active = 1
WHERE s.deleted_at IS NULL AND $where''').get())
        r.read<String>('adm'),
    };
    final marked = {
      for (final r
          in await db
              .customSelect(
                'SELECT DISTINCT s.admission_no AS adm FROM students s '
                'JOIN attendances a ON a.student_id = s.id AND a.$officialDay '
                'WHERE a.date >= ? AND a.date <= ?',
                variables: [Variable(m.from), Variable(m.to)],
              )
              .get())
        r.read<String>('adm'),
    };
    final shown = {for (final r in table.rows) r[1]};
    final active = await adms("s.status = 'active'");
    final suspended = await adms("s.status = 'suspended'");
    expect(suspended, isNotEmpty);
    // هر فعال شاګرد شته؛ تعلیق شوی یوازې که په دې میاشت کې حاضري ولري.
    expect(shown, {...active, ...suspended.intersection(marked)});
    expect(suspended.difference(marked), isNotEmpty);
  });

  // ═════════════════════════════════════════════════════════
  test('د کال بدلول: هره پاڼه له نوي کال سره همغږې، زوړ کال روغ', () async {
    final db = openDemo();
    final academic = AcademicRepository(db);
    final years = YearRepository(db);
    final exams = ExamRepository(db);
    final timetable = TimetableRepository(db);
    final students = StudentRepository(db);
    final teachers = TeacherRepository(db);
    final fees = FeeRepository(db);

    // ── مخکې ────────────────────────────────────────────────
    final mid = (await exams.list()).lastWhere(
      (e) => e.exam.examType == 'midterm',
    );
    final resBefore = await exams.results(examId: mid.exam.id);
    final repBefore = await ReportRepository(db).exam(examId: mid.exam.id);
    final gridBefore = await timetable.dailyGrid();
    final secBefore = await academic.sections();
    final teachBefore = await teachers.list(limit: 200);
    final debtBefore = await count(
      db,
      'SELECT COALESCE(SUM(amount), 0) FROM fee_payments',
    );
    final plan = await years.promotionPlan();
    final star = plan.firstWhere((p) => p.suggested == YearOutcome.promoted);
    final starBefore = await exams.studentResult(
      examId: mid.exam.id,
      studentId: star.studentId,
    );
    final earlier = await count(
      db,
      "SELECT COUNT(*) FROM enrollments WHERE outcome = 'graduated'",
    );
    final starDebt = await fees.balanceOf(star.studentId);

    final start = DateTime(2027, 3, 21);
    appClock = () => DateTime(2027, 3, 25, 9);
    addTearDown(() => appClock = () => demoToday);
    final r = await years.rollover(
      newLabel: '1406',
      startsOn: start,
      endsOn: DateTime(2028, 3, 19),
      decisions: const {},
      by: const Actor(1, 'admin'),
    );

    // ── ټولګي ───────────────────────────────────────────────
    final secAfter = await academic.sections();
    expect(secAfter.length, secBefore.length);
    expect(secAfter.map((s) => s.label), secBefore.map((s) => s.label));
    expect(
      secAfter.map((s) => s.sectionId).toSet(),
      isNot(contains(secBefore.first.sectionId)),
    );
    final stay =
        r.counts[YearOutcome.promoted]! + r.counts[YearOutcome.repeated]!;
    expect(
      secAfter.fold(0, (a, s) => a + s.enrolledCount),
      stay - r.unplaced.length,
    );
    final byGrade = await academic.gradesWithSections();
    expect(
      byGrade.fold(0, (a, g) => a + g.sections.length),
      secBefore.length,
      reason: 'د زاړه کال جزونه باید دوه ځله ونه ښکاري',
    );

    // ── مهالویش ─────────────────────────────────────────────
    final gridAfter = await timetable.dailyGrid();
    expect(gridAfter.rows.length, gridBefore.rows.length);
    expect(gridAfter.filled, gridBefore.filled);

    // ── استادان: مشري یو ځل ─────────────────────────────────
    final teachAfter = await teachers.list(limit: 200);
    expect(
      {for (final t in teachAfter.items) t.teacher.id: t.homeroomOf},
      {for (final t in teachBefore.items) t.teacher.id: t.homeroomOf},
    );

    // ── د تېر کال ازموینه روغه ──────────────────────────────
    final resAfter = await exams.results(examId: mid.exam.id);
    expect(resAfter.length, resBefore.length);
    expect(
      {for (final x in resAfter) x.student.id: x.rank},
      {for (final x in resBefore) x.student.id: x.rank},
    );
    final midAfter = (await exams.list()).firstWhere(
      (e) => e.exam.id == mid.exam.id,
    );
    expect(midAfter.markedCount, mid.markedCount);
    expect(midAfter.expectedCount, mid.expectedCount);
    final repAfter = await ReportRepository(db).exam(examId: mid.exam.id);
    expect(repAfter.rows.length, repBefore.rows.length);

    // ── یو شاګرد: نوی ټولګی، زړه پایله، هماغه پور ────────────
    final now = await students.list(
      filter: StudentFilter(query: star.admissionNo, status: 'active'),
    );
    expect(now.total, 1);
    expect(now.items.single.className, isNot(star.sectionLabel));
    final starAfter = await exams.studentResult(
      examId: mid.exam.id,
      studentId: star.studentId,
    );
    expect(starAfter!.rank, starBefore!.rank);
    expect(starAfter.outOf, starBefore.outOf);
    expect(await fees.balanceOf(star.studentId), starDebt);
    expect(
      await count(db, 'SELECT COALESCE(SUM(amount), 0) FROM fee_payments'),
      debtBefore,
    );

    // ── حاضري: نوي ټولګي ────────────────────────────────────
    final att = AttendanceRepository(db);
    final full = secAfter.firstWhere((s) => s.enrolledCount > 0);
    final roster = await att.roster(sectionId: full.sectionId, date: appNow());
    expect(roster, isNotEmpty);

    // ── ډاشبورډ او روغتیا ───────────────────────────────────
    final dash = await DashboardRepository(db).load(now: appNow());
    expect(
      dash.students,
      await count(
        db,
        "SELECT COUNT(*) FROM students WHERE status = 'active' "
        'AND deleted_at IS NULL',
      ),
    );
    final health = await HealthRepository(db).check();
    expect(
      health.issues.where((i) => i.severity == 'error').map((i) => i.title),
      isEmpty,
    );

    // ── د کال پرتله ─────────────────────────────────────────
    final rows = await years.years();
    final old = rows.firstWhere((y) => !y.year.isCurrent && y.exams > 0);
    expect(old.promoted, r.counts[YearOutcome.promoted]);
    // شپږ تنه د کال په منځ کې فارغ شوي وو — هغه هم د همدې کال دي.
    expect(old.graduated, r.counts[YearOutcome.graduated]! + earlier);

    // ── وتلی شاګرد بېرته ────────────────────────────────────
    final who = roster.first.student.id;
    await years.changeStatus(
      studentId: who,
      status: 'dropped',
      by: const Actor(1, 'admin'),
    );
    expect(
      (await att.roster(
        sectionId: full.sectionId,
        date: appNow(),
      )).any((x) => x.student.id == who),
      isFalse,
    );
    await years.changeStatus(
      studentId: who,
      status: 'active',
      by: const Actor(1, 'admin'),
    );
    expect(
      (await att.roster(
        sectionId: full.sectionId,
        date: appNow(),
      )).any((x) => x.student.id == who),
      isTrue,
    );
  });
}
