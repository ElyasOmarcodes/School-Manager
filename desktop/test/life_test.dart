import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/exam_repository.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/actor.dart';
import 'package:school_manager/data/repositories/cash_repository.dart';
import 'package:school_manager/data/repositories/certificate_repository.dart';
import 'package:school_manager/data/repositories/dashboard_repository.dart';
import 'package:school_manager/data/repositories/event_repository.dart';
import 'package:school_manager/data/repositories/fee_repository.dart';
import 'package:school_manager/data/repositories/health_repository.dart';
import 'package:school_manager/data/repositories/hifz_repository.dart';
import 'package:school_manager/data/repositories/hostel_repository.dart';
import 'package:school_manager/data/repositories/inventory_repository.dart';
import 'package:school_manager/data/repositories/library_repository.dart';
import 'package:school_manager/data/repositories/log_repository.dart';
import 'package:school_manager/data/repositories/paper_repository.dart';
import 'package:school_manager/data/repositories/payroll_repository.dart';
import 'package:school_manager/data/repositories/people_search.dart';
import 'package:school_manager/data/repositories/student_repository.dart';
import 'package:school_manager/data/repositories/substitution_repository.dart';
import 'package:school_manager/data/repositories/teacher_repository.dart';
import 'package:school_manager/data/repositories/timetable_repository.dart';
import 'package:school_manager/data/repositories/year_repository.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

/// **د نسخې ۱۲ ټولې ذخیرې — قاعدې، څنډې، او همغږي.**
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late AcademicRepository academic;
  late StudentRepository students;
  const by = Actor(1, 'مدیر');

  // یکشنبه، ۱۰ مۍ ۲۰۲۶ = ۲۰ ثور ۱۴۰۵ — یوه درسي ورځ.
  final today = DateTime(2026, 5, 10);

  setUp(() async {
    activeCalendarSystem = CalendarSystem.jalali;
    db = AppDatabase.memory();
    academic = AcademicRepository(db);
    students = StudentRepository(db);
    await db.into(db.schools).insert(SchoolsCompanion.insert(name: 'نور'));
    await academic.seedDefaults(
      yearLabel: '1405',
      startsOn: DateTime(2026, 3, 21),
      endsOn: DateTime(2027, 3, 20),
      fromLevel: 10,
      toLevel: 12,
      sectionNames: const ['الف', 'ب'],
    );
  });
  tearDown(() async {
    activeCalendarSystem = null;
    await db.close();
  });

  Future<List<SectionOption>> secs() => academic.sections();
  var no = 0;
  Future<int> admit(
    String name, {
    int section = 0,
    String residency = 'day',
    String? phone,
  }) async {
    final s = (await secs())[section];
    return students.admit(
      student: StudentsCompanion.insert(
        admissionNo: '1405-${(++no).toString().padLeft(4, '0')}',
        firstName: name,
        fatherName: 'محمود',
        gender: 'male',
        phone: Value(phone),
        residency: Value(residency),
        admittedOn: Value(DateTime(2026, 3, 25)),
      ),
      guardians: [
        GuardiansCompanion.insert(
          fullName: 'محمود',
          relation: 'father',
          phone: const Value('0700000000'),
        ),
      ],
      sectionId: s.sectionId,
      academicYearId: (await academic.currentYear())!.id,
      rollNo: await academic.nextRollNo(s.sectionId),
      byUserId: 1,
      byUserName: 'مدیر',
    );
  }

  Future<int> teacher(String name, {String spec = 'ریاضي'}) async {
    final repo = TeacherRepository(db);
    return repo.add(
      teacher: TeachersCompanion.insert(
        employeeNo: await repo.nextEmployeeNo(),
        fullName: name,
        gender: 'male',
        specialization: Value(spec),
        monthlySalary: const Value(10000),
      ),
      byUserId: 1,
      byUserName: 'مدیر',
    );
  }

  Future<Student> stu(int id) async => (await students.byId(id))!;

  // ═══════════════════════════════════════════════════════
  group('د دورې کلیز', () {
    test('دوره له ټاکل شوي کلیزه، او کال يې کلیز پېژني', () {
      expect(periodOf(today), '1405-02');
      expect(periodOf(today, CalendarSystem.gregorian), '2026-05');
      expect(periodOf(today, CalendarSystem.hijri), '1447-11');
      expect(periodLabel('1405-08', AppLocale.ps), 'عقرب ۱۴۰۵');
      expect(periodLabel('2026-05', AppLocale.ps), 'می ۲۰۲۶');
      expect(periodLabel('1447-09', AppLocale.ps), 'رمضان ۱۴۴۷');
      expect(periodLabel('1405-t1', AppLocale.ps), '۱۴۰۵-t۱');
    });
    test('د دورې حدود او خوځښت', () {
      final r = periodRange('1405-02')!;
      expect(r.from, DateTime(2026, 4, 21));
      expect(r.to, DateTime(2026, 5, 21));
      expect(shiftPeriod('1405-12', 1), '1406-01');
      expect(shiftPeriod('1405-01', -1), '1404-12');
      expect(periodRange('1405-t1'), isNull);
      expect(periodRange('1405-13'), isNull);
    });
  });

  // ═══════════════════════════════════════════════════════
  group('د کال بدلول', () {
    test('وړاندیز: د نمرو له مخې ارتقا/تکرار، وروستۍ درجه فراغت', () async {
      final good = await admit('احمد');
      final bad = await admit('بلال');
      final last = await admit('کریم', section: 4);
      final none = await admit('زلمی', section: 2);

      final year = (await academic.currentYear())!;
      final exam = await db
          .into(db.exams)
          .insert(
            ExamsCompanion.insert(
              name: 'کلنۍ',
              academicYearId: year.id,
              startsOn: today,
              endsOn: today,
            ),
          );
      final gid = (await secs()).first.gradeId;
      final subs = <int>[];
      for (final n in ['ریاضي', 'فزیک', 'کیمیا']) {
        final sid = await db
            .into(db.subjects)
            .insert(SubjectsCompanion.insert(name: n, gradeId: Value(gid)));
        subs.add(
          await db
              .into(db.examSubjects)
              .insert(
                ExamSubjectsCompanion.insert(
                  examId: exam,
                  gradeId: gid,
                  subjectId: sid,
                ),
              ),
        );
      }
      Future<void> mark(int s, List<double?> m) async {
        for (var i = 0; i < 3; i++) {
          await db
              .into(db.marks)
              .insert(
                MarksCompanion.insert(
                  examSubjectId: subs[i],
                  studentId: s,
                  obtained: Value(m[i]),
                  isAbsent: Value(m[i] == null),
                ),
              );
        }
      }

      await mark(good, [90, 80, 70]);
      await mark(bad, [20, null, 10]);

      final plan = {
        for (final r in await YearRepository(db).promotionPlan())
          r.studentId: r,
      };
      expect(plan[good]!.suggested, YearOutcome.promoted);
      expect(plan[good]!.percent, closeTo(80, 0.01));
      expect(plan[bad]!.suggested, YearOutcome.repeated);
      expect(plan[bad]!.failedSubjects, 3);
      expect(plan[last]!.suggested, YearOutcome.graduated);
      expect(plan[none]!.suggested, YearOutcome.promoted);
      expect(plan[none]!.reason, contains('ازموینه نه لري'));
    });

    test('بشپړ بدلون: ټولګي، شاګردان، مهالویش، لیلیه — ټول همغږي', () async {
      final years = YearRepository(db);
      final up = await admit('احمد', section: 1); // ۱۰ — ب
      final stay = await admit('بلال');
      final grad = await admit('کریم', section: 4);
      final gone = await admit('ناصر', section: 2);
      final hostel = HostelRepository(db);
      final room = await hostel.saveRoom(name: 'یوه', by: by);
      await hostel.assign(studentId: grad, roomId: room, by: by);

      final t = await teacher('استاد');
      final sub = await db
          .into(db.subjects)
          .insert(SubjectsCompanion.insert(name: 'ریاضي'));
      await TimetableRepository(db).seedDefaultSlots();
      final slot = (await TimetableRepository(
        db,
      ).slots()).firstWhere((s) => !s.isBreak);
      await TimetableRepository(db).setEntry(
        sectionId: (await secs()).first.sectionId,
        dayOfWeek: 6,
        slotId: slot.id,
        subjectId: sub,
        teacherId: t,
      );

      final res = await years.rollover(
        newLabel: '1406',
        startsOn: DateTime(2027, 3, 21),
        endsOn: DateTime(2028, 3, 19),
        decisions: {
          up: YearOutcome.promoted,
          stay: YearOutcome.repeated,
          gone: YearOutcome.left,
        },
        by: by,
        at: DateTime(2027, 3, 21),
      );
      // grad پرېکړه نه لرله — وړاندیز (فراغت) پلي شو.
      expect(res.counts[YearOutcome.graduated], 1);
      expect(res.counts[YearOutcome.promoted], 1);
      expect(res.sections, 6);
      expect(res.unplaced, isEmpty);

      final now = await academic.currentYear();
      expect(now!.label, '1406');
      final p1 = (await students.profile(up))!;
      expect(p1.gradeName, 'یوولسم');
      expect(p1.sectionName, 'ب', reason: 'هماغه جز په راتلونکې درجه کې');
      expect((await students.profile(stay))!.gradeName, 'لسم');
      expect((await students.profile(grad))!.sectionId, isNull);
      expect((await stu(grad)).status, 'graduated');
      expect((await stu(gone)).status, 'dropped');
      expect((await hostel.rooms()).single.occupants, isEmpty);

      // مهالویش لېږدېدلی — نه کاپي؛ نو ټکر نشته.
      expect(await TimetableRepository(db).conflicts(), isEmpty);
      final entry = await db.select(db.timetableEntries).getSingle();
      expect((await secs()).map((s) => s.sectionId), contains(entry.sectionId));

      final hist = await years.history(up);
      expect(hist.first.year, '1406');
      expect(hist.last.outcome, 'promoted');
      final rows = await years.years();
      expect(rows.first.year.isCurrent, isTrue);
      expect(rows.last.year.closedAt, isNotNull);
      expect(rows.last.promoted, 1);

      // د بدلون وروسته ډیټابیس روغ دی.
      final h = await HealthRepository(db).check();
      expect(h.issues.where((i) => i.severity == 'error'), isEmpty);
    });

    test('ناسم کال رد کېږي او هېڅ نه بدلېږي', () async {
      final years = YearRepository(db);
      await expectLater(
        years.rollover(
          newLabel: '1406',
          startsOn: DateTime(2027, 3, 21),
          endsOn: DateTime(2027, 3, 1),
          decisions: const {},
          by: by,
        ),
        throwsStateError,
      );
      expect((await academic.currentYear())!.label, '1405');
      expect(await db.select(db.academicYears).get(), hasLength(1));
    });

    test('د شاګرد وتل نوم‌لیکنه او بستر تړي', () async {
      final s = await admit('احمد', residency: 'boarding');
      final hostel = HostelRepository(db);
      final room = await hostel.saveRoom(name: 'یوه', by: by);
      await hostel.assign(studentId: s, roomId: room, by: by);
      await YearRepository(
        db,
      ).changeStatus(studentId: s, status: 'transferred', by: by);
      expect((await students.profile(s))!.sectionId, isNull);
      expect((await hostel.rooms()).single.occupants, isEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════
  group('حفظ', () {
    test('سبق ثبت، سمون، راتلونکی پیل، او د پارې پخپله بشپړېدل', () async {
      final h = HifzRepository(db);
      final s = await admit('حافظ');
      expect(await h.enroll([s], by: by), 1);
      expect(await h.enroll([s], by: by), 0, reason: 'دوه ځله نه');

      var row = (await h.board(today)).single;
      expect(row.nextStart, (para: 30, page: 1.0));
      expect(row.complete, isFalse);

      final y = today.subtract(const Duration(days: 1));
      await h.save(
        studentId: s,
        date: y,
        kind: HifzKind.sabaq,
        para: 30,
        fromPage: 1,
        toPage: 3,
        by: by,
      );
      row = (await h.board(today)).single;
      expect(row.lastSabaq!.toPage, 3);
      expect(row.nextStart, (para: 30, page: 4.0));

      // د همدې ورځې سمون نوې کرښه نه جوړوي.
      await h.save(
        studentId: s,
        date: y,
        kind: HifzKind.sabaq,
        para: 30,
        fromPage: 1,
        toPage: 20,
        mistakes: 2,
        grade: HifzGrade.excellent,
        by: by,
      );
      expect(await h.history(s), hasLength(1));
      expect(parseParas((await h.profile(s))!.doneParas), {30});
      row = (await h.board(today)).single;
      expect(row.nextStart, (para: 29, page: 1.0), reason: 'له ۳۰ شاته ځي');

      final p = await h.progress(s, monthStart: DateTime(2026, 4, 21));
      expect(p.pagesTotal, 20);
      expect(p.pagesThisMonth, 20);
      expect(p.averageScore, 5);
      expect(p.percent, closeTo(100 / 30, 0.01));

      expect(await h.todaySummary(today), (total: 1, recorded: 0));
      expect(await h.todaySummary(y), (total: 1, recorded: 1));
    });

    test('دېرش پارې = ختم', () async {
      final h = HifzRepository(db);
      final s = await admit('حافظ');
      await h.enroll([s], by: by);
      for (var i = 1; i <= 30; i++) {
        await h.togglePara(s, i, at: today);
      }
      expect((await h.profile(s))!.completedOn, today);
      await h.togglePara(s, 5);
      expect((await h.profile(s))!.completedOn, isNull);
    });

    test('له حفظه لرې کول — ورځنی تاریخچه نه ورکېږي', () async {
      final h = HifzRepository(db);
      final s = await admit('حافظ');
      await h.enroll([s], by: by);
      await db
          .into(db.hifzRecords)
          .insert(
            HifzRecordsCompanion.insert(
              studentId: s,
              date: today,
              kind: 'sabaq',
              para: 1,
              fromPage: const Value(1),
              toPage: const Value(2),
            ),
          );
      await h.removeFromHifz(s, by: by);
      expect(await h.profile(s), isNull);
      expect(await db.select(db.hifzRecords).get(), hasLength(1));
    });
  });

  // ═══════════════════════════════════════════════════════
  group('سلوک او یادښتونه', () {
    test('خلاصې سرغړونې، تعقیب، فلټر او پټول', () async {
      final logs = LogRepository(db);
      final a = await admit('احمد');
      await logs.add(
        studentId: a,
        kind: LogKind.praise,
        detail: 'مرسته يې وکړه',
        date: today,
        by: by,
      );
      final v = await logs.add(
        studentId: a,
        kind: LogKind.violation,
        level: 3,
        detail: 'جنګ',
        category: 'جنګ جګړه',
        date: today,
        by: by,
      );
      await logs.add(
        studentId: a,
        kind: LogKind.violation,
        level: 1,
        detail: 'ناوخته',
        date: today,
        by: by,
      );
      expect(await logs.openCount(), 1, reason: 'وړه سرغړونه تعقیب نه غواړي');
      expect((await logs.list(onlyOpen: true)).single.log.id, v);
      expect((await logs.list(query: 'جنګ')).single.kind, LogKind.violation);
      expect((await logs.list(kind: LogKind.praise)), hasLength(1));
      await logs.setResolved(v, true);
      expect(await logs.openCount(), 0);
      await logs.remove(v, by: by);
      expect((await logs.counts())[LogKind.violation], 1);
      expect((await logs.list()).first.className, 'لسم — الف');
    });
  });

  // ═══════════════════════════════════════════════════════
  group('صندوق', () {
    test('فیس + معاش + لاسي کرښې: هره پیسه یو ځل', () async {
      final cash = CashRepository(db);
      await cash.seedCategories();
      await cash.seedCategories();
      final cats = await cash.categories();
      expect(cats.where((c) => c.direction == 'in'), hasLength(4));
      expect(cats.map((c) => c.name).toSet().length, cats.length);
      final donation = cats.firstWhere((c) => c.name.contains('مرسته'));
      final power = cats.firstWhere((c) => c.name.contains('برېښنا'));

      final id = await cash.add(
        isIn: true,
        categoryId: donation.id,
        amount: 5000,
        date: today,
        party: 'حاجي صاحب',
        fund: 'zakat',
        by: by,
      );
      await cash.add(
        isIn: false,
        categoryId: power.id,
        amount: 700,
        date: today,
        by: by,
      );
      expect(
        () => cash.add(
          isIn: true,
          categoryId: donation.id,
          amount: 0,
          date: today,
          by: by,
        ),
        throwsStateError,
      );

      // یو فیس.
      final s = await admit('احمد');
      final fees = FeeRepository(db);
      await fees.seedDefaultTypes();
      await fees.generate(
        feeTypeId: (await fees.types()).first.id,
        period: '1405-02',
        dueDate: today,
        academicYearId: (await academic.currentYear())!.id,
      );
      final inv = (await fees.list()).items.single.invoice;
      await fees.pay(
        invoiceId: inv.id,
        amount: 300,
        now: today.add(const Duration(hours: 17)),
      );

      // یو معاش.
      await teacher('استاد');
      final pay = PayrollRepository(db);
      final run = await pay.createRun(period: '1405-02', byUserId: 1);
      await pay.markPaid(run, at: today);

      final sum = await cash.summary(from: today, to: today);
      expect(sum.income, 5300);
      expect(sum.expense, 10700);
      expect(sum.incomeBy['فیس'], 300);
      expect(sum.expenseBy['معاشات'], 10000);
      expect(await cash.balance(asOf: today), 5300 - 10700);
      expect(await cash.balance(asOf: today, fund: 'zakat'), 5000);

      final rows = await cash.ledger(from: today, to: today);
      expect(rows, hasLength(4));
      expect(rows.where((r) => r.editable), hasLength(2));
      expect(
        (await cash.ledger(
          from: today,
          to: today,
          query: 'احمد',
        )).single.source,
        'fee',
      );
      expect((await cash.byId(id))!.voucherNo, 'V-000001');

      // پټول يې له حسابه وباسي، خو نمبر بیا نه کارېږي.
      await cash.remove(id, by: by);
      expect((await cash.summary(from: today, to: today)).income, 300);
      final next = await cash.add(
        isIn: true,
        categoryId: donation.id,
        amount: 1,
        date: today,
        by: by,
      );
      expect((await cash.byId(next))!.voucherNo, 'V-000003');
      expect(
        (await cash.ledger(
          from: today.subtract(const Duration(days: 9)),
          to: today.subtract(const Duration(days: 1)),
        )),
        isEmpty,
      );
      expect((await students.byId(s))!.firstName, 'احمد');
    });
  });

  // ═══════════════════════════════════════════════════════
  test('صندوق: نوی ډول د لیست په پای کې او یوازې په خپل لوري کې', () async {
    final c = CashRepository(db);
    await c.seedCategories();
    final id = await c.addCategory('  د مسجد مرسته ', 'in');
    final incomes = await c.categories(direction: 'in');
    expect(incomes.last.id, id);
    expect(incomes.last.name, 'د مسجد مرسته');
    expect(
      (await c.categories(direction: 'out')).any((x) => x.id == id),
      isFalse,
    );
  });

  group('کتابتون', () {
    test('امانت، شتون، ځنډ، ورکېدل، او د ړنګولو مخنیوی', () async {
      final lib = LibraryRepository(db);
      final a = await admit('احمد');
      final b = await admit('بلال');
      final t = await teacher('استاد');
      final book = await lib.saveBook(title: 'قدوري', copies: 2, by: by);

      Future<String?> lend(int who, [String kind = 'student']) => lib.lend(
        bookId: book,
        borrowerKind: kind,
        borrowerId: who,
        loanedOn: today,
        dueOn: today.add(const Duration(days: 14)),
        by: by,
      );
      expect(await lend(a), isNull);
      expect(await lend(a), contains('لا دا کتاب'));
      expect(await lend(t, 'teacher'), isNull);
      expect(await lend(b), contains('ټولې نسخې'));
      expect((await lib.books()).single.available, 0);
      expect(await lib.books(onlyAvailable: true), isEmpty);
      expect(await lib.removeBook(book, by: by), contains('امانت'));

      final later = today.add(const Duration(days: 20));
      expect(await lib.loans(lateOnly: true, today: today), isEmpty);
      final late = await lib.loans(lateOnly: true, today: later);
      expect(late, hasLength(2));
      expect(late.first.daysLate(later), 6);
      expect(late.map((l) => l.borrower), containsAll(['احمد', 'استاد']));
      expect(
        (await lib.loans(
          borrowerKind: 'student',
          borrowerId: a,
        )).single.borrowerDetail,
        'لسم — الف',
      );

      await lib.giveBack(late.first.loan.id, state: 'lost', by: by);
      final row = (await lib.books()).single;
      expect(row.book.copies, 1);
      expect(row.available, 0);
      expect((await lib.stats(later)).late, 1);
      expect(
        await lib.lend(
          bookId: book,
          borrowerKind: 'student',
          borrowerId: b,
          loanedOn: today,
          dueOn: today.subtract(const Duration(days: 1)),
          by: by,
        ),
        isNotNull,
      );
    });
  });

  // ═══════════════════════════════════════════════════════
  group('لیلیه', () {
    test('ځای پر ځای، لېږد، ډکه خونه، او نهاري ← لیلیه', () async {
      final h = HostelRepository(db);
      final r1 = await h.saveRoom(name: 'یوه', capacity: 1, by: by);
      final r2 = await h.saveRoom(name: 'دوه', capacity: 2, by: by);
      final a = await admit('احمد', residency: 'boarding');
      final b = await admit('بلال');
      expect((await h.unplaced()).single.id, a);

      expect(await h.assign(studentId: a, roomId: r1, by: by), isNull);
      expect(await h.assign(studentId: b, roomId: r1, by: by), contains('ډکه'));
      expect(
        await h.assign(studentId: b, roomId: r2, bedNo: 2, by: by),
        isNull,
      );
      expect((await stu(b)).residency, 'boarding', reason: 'همغږي');
      expect(
        await h.assign(studentId: a, roomId: r2, bedNo: 2, by: by),
        contains('نیول شوی'),
      );
      expect(await h.assign(studentId: a, roomId: r2, by: by), isNull);
      final rooms = {for (final r in await h.rooms()) r.room.id: r};
      expect(rooms[r1]!.occupants, isEmpty);
      expect(rooms[r2]!.occupants, hasLength(2));
      expect(rooms[r2]!.occupants.first.bedNo, 1);
      expect(await h.history(a), hasLength(2));
      expect(await h.removeRoom(r2, by: by), contains('شاګردان'));
      expect(await h.removeRoom(r1, by: by), isNull);
      await h.vacate(a, by: by);
      expect((await stu(a)).residency, 'day');
    });
  });

  // ═══════════════════════════════════════════════════════
  group('اسناد', () {
    test('د سند متن له ریښتیني ډیټا، نمبر پرله‌پسې، باطلول', () async {
      final c = CertificateRepository(db);
      final a = await admit('احمد');
      final f = (await c.facts(a))!;
      expect(f.className, 'لسم — الف');
      final body = CertificateRepository.draftBody(
        CertificateKind.enrolment,
        f,
        schoolName: 'نور لیسه',
      );
      expect(body, contains('احمد د محمود زوی'));
      expect(body, contains('لسم — الف'));
      expect(body, contains('۱۴۰۵'));
      expect(body, isNot(contains('2026')));
      for (final k in CertificateKind.values) {
        final b = CertificateRepository.draftBody(k, f, schoolName: 'نور');
        expect(b, isNot(contains('null')), reason: k.key);
        expect(RegExp(r'[0-9]').hasMatch(b), isFalse, reason: k.key);
      }

      final one = await c.issue(
        studentId: a,
        kind: CertificateKind.enrolment,
        body: body,
        at: today,
        by: by,
      );
      final two = await c.issue(
        studentId: a,
        kind: CertificateKind.transfer,
        body: 'x',
        at: today,
        by: by,
      );
      expect(one.serialNo, 'C-1405-0001');
      expect(two.serialNo, 'C-1405-0002');
      await c.voidCertificate(two.id, by: by);
      expect(
        (await c.list(kind: CertificateKind.transfer)).single.isVoid,
        isTrue,
      );
      expect((await c.list(query: '۰۰۰۱')).single.cert.id, one.id);
    });
  });

  // ═══════════════════════════════════════════════════════
  group('سوالیه پاڼې', () {
    test('ساتل، لوستل، کاپي، او د نمرو برابري', () async {
      final p = PaperRepository(db);
      const qs = [
        PaperQuestion(text: 'د لمانځه شرطونه ولیکئ', marks: 60, lines: 5),
        PaperQuestion(
          type: QuestionType.choice,
          text: 'اودس څو فرضه لري؟',
          marks: 40,
          options: ['۳', '۴', '۵', '۶'],
        ),
      ];
      final id = await p.save(title: 'فقه', questions: qs, by: by);
      var row = (await p.list()).single;
      expect(row.questions[1].options, hasLength(4));
      expect(row.balanced, isTrue);
      await p.save(id: id, title: 'فقه', fullMark: 50, questions: qs, by: by);
      row = (await p.list()).single;
      expect(row.balanced, isFalse);
      await p.duplicate(id, by: by);
      expect(await p.list(query: 'کاپي'), hasLength(1));
      await p.remove(id, by: by);
      expect(await p.list(), hasLength(1));
      expect(PaperQuestion.decode('{خراب'), isEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════
  group('عوضي استاد', () {
    test('وړاندیز: وزګار، حاضر، هماغه مضمون لومړی؛ پخپله ډکول', () async {
      final tt = TimetableRepository(db);
      await tt.seedDefaultSlots();
      final slots = (await tt.slots()).where((s) => !s.isBreak).toList();
      final math = await db
          .into(db.subjects)
          .insert(SubjectsCompanion.insert(name: 'ریاضي'));
      final phy = await db
          .into(db.subjects)
          .insert(SubjectsCompanion.insert(name: 'فزیک'));
      final gone = await teacher('غیرحاضر');
      final busy = await teacher('بوخت');
      final same = await teacher('هم‌مضمون');
      final other = await teacher('بل', spec: 'تاریخ');
      final s = await secs();
      // یکشنبه (weekday ۷): غیرحاضر دوه درسونه لري.
      await tt.setEntry(
        sectionId: s[0].sectionId,
        dayOfWeek: 7,
        slotId: slots[0].id,
        subjectId: math,
        teacherId: gone,
      );
      await tt.setEntry(
        sectionId: s[0].sectionId,
        dayOfWeek: 7,
        slotId: slots[1].id,
        subjectId: math,
        teacherId: gone,
      );
      await tt.setEntry(
        sectionId: s[1].sectionId,
        dayOfWeek: 7,
        slotId: slots[0].id,
        subjectId: phy,
        teacherId: busy,
      );
      // د دوشنبې درس نه شمېرل کېږي.
      await tt.setEntry(
        sectionId: s[1].sectionId,
        dayOfWeek: 1,
        slotId: slots[0].id,
        subjectId: math,
        teacherId: gone,
      );

      final subs = SubstitutionRepository(db);
      expect(await subs.dayPlan(today), isEmpty, reason: 'هېڅوک غیرحاضر نه دی');

      await db
          .into(db.staffAttendances)
          .insert(
            StaffAttendancesCompanion.insert(
              personKind: 'teacher',
              personId: gone,
              date: today,
              status: 'absent',
            ),
          );
      var plan = (await subs.dayPlan(today)).single;
      expect(plan.lessons, hasLength(2));
      final first = plan.lessons.first.candidates
          .map((c) => c.teacherId)
          .toList();
      expect(first, isNot(contains(busy)), reason: 'په همدې ساعت بوخت دی');
      expect(first, isNot(contains(gone)));
      expect(first.first, same);
      expect(first.last, other);
      expect(await subs.uncoveredCount(today), 2);

      expect(await subs.autoAssign(today, by: by), 2);
      plan = (await subs.dayPlan(today)).single;
      expect(plan.uncovered, 0);
      expect(plan.lessons.every((l) => l.substituteName != null), isTrue);
      await subs.clear(today, plan.lessons.first.entryId);
      expect(await subs.uncoveredCount(today), 1);

      // د مهالویش خانه پاکول باید ونه ماتېږي (FK).
      await tt.clearEntry(
        sectionId: s[0].sectionId,
        dayOfWeek: 7,
        slotId: slots[1].id,
      );
      expect(await db.select(db.substitutions).get(), isEmpty);
    });
  });

  // ═══════════════════════════════════════════════════════
  group('ګدام', () {
    test('شمېر له خوځښتونو، کم شوی خبر، شمېرنه', () async {
      final inv = InventoryRepository(db);
      final id = await inv.save(
        name: 'تباشیر',
        unit: 'بکس',
        minQuantity: 5,
        openingQuantity: 10,
        by: by,
      );
      Future<String?> mv(int q, String r) =>
          inv.move(itemId: id, quantity: q, reason: r, date: today, by: by);
      expect(await mv(4, 'use'), isNull);
      expect((await inv.items()).single.quantity, 6);
      expect((await inv.items()).single.isLow, isFalse);
      expect(await mv(20, 'use'), contains('یوازې ۶'));
      expect(await mv(0, 'purchase'), isNotNull);
      expect(await mv(2, 'damage'), isNull);
      expect((await inv.items()).single.isLow, isTrue);
      expect(await mv(30, 'count'), isNull);
      expect((await inv.items()).single.quantity, 30);
      expect((await inv.moves(id)).map((m) => m.quantity), contains(26));
    });
  });

  // ═══════════════════════════════════════════════════════
  group('پېښې او لټون', () {
    test('پېښې د مودې له مخې', () async {
      final e = EventRepository(db);
      final id = await e.save(title: 'د والدینو غونډه', date: today, by: by);
      await e.save(
        title: 'تېره',
        date: today.subtract(const Duration(days: 3)),
        by: by,
      );
      expect((await e.upcoming(today)).single.title, 'د والدینو غونډه');
      await e.save(id: id, title: 'بدله شوه', date: today, by: by);
      expect((await e.between(today, today)).single.title, 'بدله شوه');
      await e.remove(id, by: by);
      expect(await e.upcoming(today), isEmpty);
    });

    test('یو لټون: شاګرد، استاد؛ ختیځې شمېرې؛ د پلار نوم', () async {
      await admit('احمد ولي', phone: '0799111222');
      await teacher('استاد احمد');
      final s = PeopleSearch(db);
      expect((await s.find('احمد')).map((h) => h.kind), ['student', 'teacher']);
      expect((await s.find('۰۷۹۹')).single.name, 'احمد ولي');
      expect((await s.find('محمود')).single.detail, contains('ولد محمود'));
      expect(await s.find('احمد', kinds: {'staff'}), isEmpty);
      expect((await s.find('')).length, 2, reason: 'تش لټون = لومړي کسان');
    });
  });

  // ═══════════════════════════════════════════════════════
  group('د ډیټابیس روغتیا', () {
    test('مات تړاوونه مومي او په یوه تڼۍ يې سموي', () async {
      final a = await admit('احمد');
      final b = await admit('بلال');
      final h = HealthRepository(db);
      expect(
        (await h.check()).issues.where((i) => i.severity == 'error'),
        isEmpty,
      );

      final s = (await secs())[1];
      final year = (await academic.currentYear())!.id;
      await db
          .into(db.enrollments)
          .insert(
            EnrollmentsCompanion.insert(
              studentId: a,
              sectionId: s.sectionId,
              academicYearId: year,
            ),
          );
      await (db.update(db.students)..where((x) => x.id.equals(b))).write(
        const StudentsCompanion(
          status: Value('graduated'),
          qrSecret: Value(null),
        ),
      );
      final fees = FeeRepository(db);
      await fees.seedDefaultTypes();
      await fees.generate(
        feeTypeId: (await fees.types()).first.id,
        period: '1405-02',
        dueDate: today,
        academicYearId: year,
      );
      await db.customStatement("UPDATE fee_invoices SET status = 'paid'");

      var r = await h.check();
      final keys = r.issues.map((i) => i.key).toSet();
      expect(
        keys,
        containsAll(['multi_enrol', 'ghost_enrol', 'invoice_status', 'no_qr']),
      );
      expect(r.healthy, isFalse);
      expect(r.rows, greaterThan(10));
      for (final i in r.issues.where((i) => i.fixable)) {
        await h.fix(i.key, by: by);
      }
      r = await h.check();
      expect(r.issues.where((i) => i.fixable), isEmpty);
      expect(
        (await students.profile(a))!.sectionId,
        s.sectionId,
        reason: 'وروستی پاتې شو',
      );
      expect((await fees.list()).items.first.invoice.status, 'unpaid');
      final audit = await (db.select(
        db.auditLogs,
      )..where((x) => x.action.equals('repair'))).get();
      expect(audit.length, greaterThanOrEqualTo(4));
    });
  });

  // ═══════════════════════════════════════════════════════
  group('ډاشبورډ', () {
    test('نوی ښوونځی: د پیل ګامونه', () async {
      final d = await DashboardRepository(db).load(now: today);
      expect(d.students, 0);
      expect(d.setup.firstWhere((s) => s.key == 'classes').done, isTrue);
      expect(d.setupLeft, d.setup.length - 1);
      expect(d.tasks, isEmpty, reason: 'تش ښوونځي ته کار نه ښیو');
      expect(d.week, hasLength(6));
      // پنجشنبه او جمعه نه راځي.
      expect(
        d.week.every((b) => b.date.weekday != 4 && b.date.weekday != 5),
        isTrue,
      );
    });

    test('کارونه، فیس او اونۍ له ریښتینې ډیټا', () async {
      final a = await admit('احمد');
      final b = await admit('بلال');
      final repo = DashboardRepository(db);
      var d = await repo.load(now: today);
      expect(d.tasks.first.key, 'attendance');
      expect(d.tasks.map((t) => t.key), contains('backup'));

      Future<void> att(int s, DateTime day, String st) => db
          .into(db.attendances)
          .insert(
            AttendancesCompanion.insert(studentId: s, date: day, status: st),
          );
      for (final off in [0, 1, 7]) {
        await att(b, DateTime(2026, 5, 10 - off), 'absent');
      }
      await att(a, today, 'present');

      final fees = FeeRepository(db);
      await fees.seedDefaultTypes();
      await fees.generate(
        feeTypeId: (await fees.types()).first.id,
        period: '1405-02',
        dueDate: DateTime(2026, 5, 1),
        academicYearId: (await academic.currentYear())!.id,
      );
      final inv = (await fees.list()).items.first.invoice;
      await fees.pay(invoiceId: inv.id, amount: 500, now: today);
      await LogRepository(db).add(
        studentId: a,
        kind: LogKind.violation,
        level: 2,
        detail: 'x',
        date: today,
        by: by,
      );

      d = await repo.load(now: today, lastBackup: today);
      final keys = d.tasks.map((t) => t.key).toList();
      expect(keys, isNot(contains('attendance')));
      expect(keys, isNot(contains('backup')));
      expect(keys, containsAll(['notify', 'fees', 'behaviour']));
      expect(d.feesThisMonth, 500);
      expect(d.feePercent, 50);
      expect(d.presentPercent, 50);
      expect(d.chronic.single.name, 'بلال');
      expect(d.chronic.single.monthly, 3);
      expect(d.week.last.taken, isTrue);
      expect(d.balance, 500);

      // بنده برخه کار نه ښیي.
      d = await repo.load(
        now: today,
        lastBackup: today,
        disabled: {'behaviour'},
      );
      expect(d.tasks.map((t) => t.key), isNot(contains('behaviour')));
    });

    test('د رخصتۍ په ورځ «حاضري واخلئ» نه وايي', () async {
      await admit('احمد');
      await db
          .into(db.holidays)
          .insert(
            HolidaysCompanion.insert(
              name: 'اختر',
              fromDate: today,
              toDate: today,
            ),
          );
      final d = await DashboardRepository(
        db,
      ).load(now: today, lastBackup: today);
      expect(d.holiday, 'اختر');
      expect(d.tasks, isEmpty);
      expect(d.upcoming.single.kind, 'holiday');
    });
  });

  // ═══════════════════════════════════════════════════════
  group('لېږد ۱۱ → ۱۳', () {
    test('زوړ ډیټابیس پرانیستل کېږي، ډیټا روغه پاتې کېږي', () async {
      final dir = Directory.systemTemp.createTempSync('mig');
      final file = '${dir.path}/old.db';
      final fresh = AppDatabase.atPath(file);
      await fresh
          .into(fresh.schools)
          .insert(SchoolsCompanion.insert(name: 'زوړ'));
      await AcademicRepository(fresh).seedDefaults(
        yearLabel: '1405',
        startsOn: DateTime(2026, 3, 21),
        endsOn: DateTime(2027, 3, 20),
        fromLevel: 1,
        toLevel: 1,
      );
      // زاړه پروګرام هرې ازموینې ته وزن ۱۰۰ ورکاوه.
      final yearId = (await fresh.select(fresh.academicYears).getSingle()).id;
      for (final (type, weight) in const [
        ('midterm', 100),
        ('final', 100),
        ('monthly', 100),
        ('midterm', 25), // مدیر پخپله ټاکلی و — نه لمسېږي
      ]) {
        await ExamRepository(fresh).create(
          name: '$type-$weight',
          examType: type,
          academicYearId: yearId,
          weightPercent: weight,
          startsOn: DateTime(2026, 5, 1),
          endsOn: DateTime(2026, 5, 3),
        );
      }
      await fresh.close();

      // بېرته نسخې ۱۱ ته: نوي جدولونه او ستنې لرې کوو.
      final r = raw.sqlite3.open(file);
      r.execute('PRAGMA foreign_keys = OFF');
      for (final t in [
        'substitutions',
        'inventory_moves',
        'inventory_items',
        'calendar_events',
        'question_papers',
        'certificates',
        'hostel_stays',
        'hostel_rooms',
        'library_loans',
        'library_books',
        'cash_entries',
        'cash_categories',
        'student_logs',
        'hifz_records',
        'hifz_profiles',
      ]) {
        r.execute('DROP TABLE $t');
      }
      r.execute('ALTER TABLE schools DROP COLUMN disabled_modules');
      r.execute('ALTER TABLE schools DROP COLUMN exam_scheme_json');
      r.execute('ALTER TABLE schools DROP COLUMN names_locale');
      for (final c in ['recovery_hash', 'recovery_salt', 'recovery_set_at']) {
        r.execute('ALTER TABLE schools DROP COLUMN $c');
      }
      // نسخه ۱۷: د تلیفونونو نوې اړیکه.
      final triggers = r.select(
        "SELECT name FROM sqlite_master WHERE type = 'trigger'",
      );
      for (final t in triggers) {
        r.execute('DROP TRIGGER "${t['name']}"');
      }
      for (final t in [
        'link_boxes',
        'link_parts',
        'link_invites',
        'link_commands',
        'link_state',
        'link_dirty',
      ]) {
        r.execute('DROP TABLE $t');
      }
      for (final c in ['box_id', 'invite_id', 'link_v']) {
        r.execute('ALTER TABLE devices DROP COLUMN $c');
      }
      r.execute('CREATE TABLE pairing_codes (id INTEGER PRIMARY KEY)');
      r.execute(
        'INSERT INTO devices (name, role, token_hash) '
        "VALUES ('زوړ تلیفون', 'parent', 'x')",
      );
      r.execute('ALTER TABLE academic_years DROP COLUMN closed_at');
      r.execute('ALTER TABLE enrollments DROP COLUMN outcome');
      // هغه زیانمن index چې نسخه ۱۴ يې لرې کوي.
      r.execute(
        'CREATE INDEX ix_att_session ON attendances (session_id, date)',
      );
      r.execute('PRAGMA user_version = 11');
      r.dispose();

      final up = AppDatabase.atPath(file);
      expect((await up.select(up.schools).getSingle()).name, 'زوړ');
      expect(await up.select(up.sections).get(), isNotEmpty);
      await CashRepository(up).seedCategories();
      expect(await up.select(up.cashCategories).get(), isNotEmpty);
      expect((await HealthRepository(up).check()).fileOk, isTrue);
      // د پخواني اپ تلیفون نور نه شي راتلای؛ نوې بلنه غواړي.
      expect((await up.select(up.devices).getSingle()).revokedAt, isNotNull);
      final names = {
        for (final x
            in await up.customSelect('SELECT name FROM sqlite_master').get())
          x.read<String>('name'),
      };
      expect(names, isNot(contains('pairing_codes')));
      expect(
        names,
        containsAll([for (final x in triggers) x['name'] as String]),
      );
      final v = await up
          .customSelect('PRAGMA user_version', variables: const <Variable>[])
          .getSingle();
      expect(v.data.values.first, AppDatabase.version);
      expect(
        await up
            .customSelect(
              "SELECT name FROM sqlite_master WHERE name = 'ix_att_session'",
            )
            .get(),
        isEmpty,
      );
      // د کال په ۱۰۰ کې ونډه: څلورنیم‌میاشتنۍ ۴۰، کلنۍ ۶۰، میاشتنۍ نه.
      expect(
        {
          for (final e in await up.select(up.exams).get())
            e.name: e.weightPercent,
        },
        {
          'midterm-100': 40,
          'final-100': 60,
          'monthly-100': 0,
          'midterm-25': 25,
        },
      );
      expect((await ExamRepository(up).scheme()).yearTotal, 100);
      // بیک‌اپ کاپي.
      final snap = await YearRepository(up).snapshot(file, '1405');
      expect(DatabaseFile.isValidSqlite(snap!), isTrue);
      final again = await YearRepository(up).snapshot(file, '1405');
      expect(again, isNot(snap));
      await up.close();
      dir.deleteSync(recursive: true);
    });
  });
}
