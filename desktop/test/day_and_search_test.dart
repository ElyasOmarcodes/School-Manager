import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/theme/app_theme.dart';
import 'package:school_manager/core/utils/text_search.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/attendance_repository.dart';
import 'package:school_manager/data/repositories/attendance_session_repository.dart';
import 'package:school_manager/data/repositories/card_repository.dart';
import 'package:school_manager/data/repositories/notification_repository.dart';
import 'package:school_manager/data/repositories/payroll_repository.dart';
import 'package:school_manager/data/repositories/people_search.dart';
import 'package:school_manager/data/repositories/report_repository.dart';
import 'package:school_manager/data/repositories/staff_attendance_repository.dart';
import 'package:school_manager/data/repositories/student_repository.dart';
import 'package:school_manager/data/repositories/teacher_repository.dart';
import 'package:school_manager/features/attendance/attendance_page.dart';
import 'package:school_manager/features/attendance/manual_roster.dart';
import 'package:school_manager/features/auth/auth_service.dart';

import 'support/shoot.dart';

/// **یوه ورځ یو ځل شمېرل کېږي، او یو نوم په هر لیک موندل کېږي.**
void main() {
  late AppDatabase db;
  late AttendanceRepository att;
  late StudentRepository students;
  final today = DateTime(2026, 5, 12);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
  });
  setUp(() async {
    db = AppDatabase.memory();
    att = AttendanceRepository(db);
    students = StudentRepository(db);
    await db.into(db.schools).insert(SchoolsCompanion.insert(name: 'ازموینه'));
    await AcademicRepository(db).seedDefaults(
      yearLabel: '1405',
      startsOn: DateTime(2026),
      endsOn: DateTime(2026, 12, 31),
      fromLevel: 1,
      toLevel: 2,
      sectionNames: const ['الف'],
    );
    await AttendanceSessionRepository(db).seedDefault();
  });
  tearDown(() => db.close());

  Future<int> student(
    String no,
    String name,
    String last,
    String father,
  ) async {
    final sec = (await db.select(db.sections).get()).first;
    final year = (await db.select(db.academicYears).get()).first;
    return students.admit(
      student: StudentsCompanion.insert(
        admissionNo: no,
        firstName: name,
        lastName: Value(last),
        fatherName: father,
        gender: 'male',
      ),
      guardians: const [],
      sectionId: sec.id,
      academicYearId: year.id,
      byUserId: 1,
      byUserName: 'admin',
    );
  }

  Future<void> mark(int id, DateTime date, String status, int session) => db
      .into(db.attendances)
      .insert(
        AttendancesCompanion.insert(
          studentId: id,
          date: date,
          status: status,
          sessionId: Value(session),
        ),
      );

  group('یوه ورځ — یو ځل', () {
    test('په دوو ناستو کې غیرحاضر شاګرد یو ځل راځي', () async {
      final a = await student('1405-0001', 'احمد', 'نوري', 'محمود');
      final b = await student('1405-0002', 'کریم', 'کاکړ', 'رحیم');
      // احمد په دواړو کې غیرحاضر؛ کریم سهار حاضر و، ماسپښین نه.
      for (final sid in [0, 7]) {
        await mark(a, today, 'absent', sid);
      }
      await mark(b, today, 'present', 0);
      await mark(b, today, 'absent', 7);

      final list = await att.absentees(today);
      expect(list.map((r) => r.student.id), [a]);
      expect(list.single.monthlyAbsences, 1);
      expect(await att.monthlyBreakdown(studentId: b, month: today), {
        'present': 1,
      });

      final notes = NotificationRepository(db);
      await notes.syncAbsenceDigest(date: today);
      final n = (await db.select(db.appNotifications).get()).single;
      expect(n.title, startsWith('1 '));

      final report = await ReportRepository(
        db,
      ).attendance(month: today, from: today, to: today);
      expect(report.rows, isNotEmpty);
      expect(report.rows.expand((r) => r), isNot(contains('2')));

      // خبرتیا لېږل شوې = یوازې رسمي ورځ نښه کېږي.
      expect(await att.markNotified(date: today, studentIds: [a]), 1);
      expect(await att.absentees(today, onlyUnnotified: true), isEmpty);
    });

    test('استاد په خپله ناسته کې — راپور، معاش او عوضي يې ویني', () async {
      final teachers = TeacherRepository(db);
      final id = await teachers.add(
        teacher: TeachersCompanion.insert(
          employeeNo: await teachers.nextEmployeeNo(),
          fullName: 'مولوي صادق',
          gender: 'male',
        ),
        byUserId: 1,
        byUserName: 'admin',
      );
      final staff = StaffAttendanceRepository(db);
      // د استادانو ناسته بېله ده (۵)، نو رسمي صفر کرښه نشته.
      Future<void> at(DateTime d, String st, int sid) => staff.mark(
        personKind: 'teacher',
        personId: id,
        date: d,
        status: st,
        sessionId: sid,
        now: d,
      );
      await at(today, 'absent', 5);
      await at(today, 'absent', 6);
      await at(DateTime(2026, 5, 11), 'present', 5);
      // دواړه شته: رسمي (صفر) غالب دی.
      await at(DateTime(2026, 5, 10), 'present', 0);
      await at(DateTime(2026, 5, 10), 'absent', 5);

      final profile = await teachers.profile(
        id,
        from: DateTime(2026, 5),
        to: DateTime(2026, 5, 31),
      );
      expect(profile!.attendance, {10: 'present', 11: 'present', 12: 'absent'});

      expect(await PayrollRepository(db).absencesIn('1405-02'), {
        ('teacher', id): 1,
      });
      final p = await db
          .customSelect(
            'SELECT status, COUNT(*) AS c FROM $staffDaySql GROUP BY status',
          )
          .get();
      expect(
        {for (final r in p) r.read<String>('status'): r.read<int>('c')},
        {'absent': 1, 'present': 2},
      );
    });
  });

  group('لټون', () {
    test('کلیمې، ترتیب، ي/ی، ګ/گ، شمېرې، تش', () {
      const t = 'احمد نوري محمود 1405-0001';
      expect(textHit(t, 'احمد نوري'), isTrue);
      expect(textHit(t, 'نوری احمد'), isTrue, reason: 'بل ترتیب، فارسي ی');
      expect(textHit(t, '۱۴۰۵-۰۰۰۱'), isTrue);
      expect(textHit(t, 'احمد محم'), isTrue, reason: 'نوم + د پلار نوم');
      expect(textHit(t, 'احمد کریم'), isFalse);
      expect(textHit(t, '   '), isTrue);
      expect(textHit('ګل آغا', 'گل اغا'), isTrue);
      expect(textHit('عبد\u200cالكريم', 'عبدالکریم'), isTrue);
      expect(textHit('خبرې', 'خبري'), isTrue);
      expect(textHit('Karim', 'KAR'), isTrue);
    });

    test('د شاګردانو، کارتونو، حاضرۍ او Ctrl+K لټون یو شان دی', () async {
      await student('1405-0001', 'احمد', 'نوري', 'محمود');
      await student('1405-0002', 'احمد', 'کاکړ', 'رحیم');
      for (final q in ['احمد نوری', 'نوري احمد', 'احمد محمود', '۱۴۰۵-۰۰۰۱']) {
        final page = await students.list(filter: StudentFilter(query: q));
        expect(page.items.map((r) => r.student.lastName), ['نوري'], reason: q);
        expect(
          await AttendanceSessionRepository(db).roster(
            date: today,
            filter: RosterFilter(query: q),
          ),
          hasLength(1),
          reason: q,
        );
        expect(await PeopleSearch(db).find(q), hasLength(1), reason: q);
        expect(
          await CardRepository(
            db,
          ).holders(audience: 'student', now: today, query: q),
          hasLength(1),
          reason: q,
        );
      }
      // خطرناکې نښې د SQL نه دي، او هر څوک نه راوړي.
      for (final q in ["'", '%', '_', '"; DROP']) {
        final page = await students.list(filter: StudentFilter(query: q));
        expect(page.items, isEmpty, reason: q);
      }
    });
  });

  testWidgets('د حاضرۍ کارت کېکاږل لیست فلټروي، بیا کېکاږل يې پاکوي', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final a = await student('1405-0001', 'احمد', 'نوري', 'محمود');
    await student('1405-0002', 'کریم', 'کاکړ', 'رحیم');
    final c = await student('1405-0003', 'سلیم', 'ځدراڼ', 'ولي');
    await mark(a, today, 'absent', 0);
    await mark(c, today, 'present', 0);

    await tester.pumpWidget(
      LocaleScope(
        locale: AppLocale.ps,
        setLocale: (_) {},
        child: MaterialApp(
          theme: AppTheme.build(Brightness.light),
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: Scaffold(
            body: AttendancePage(
              attendance: att,
              academic: AcademicRepository(db),
              sessions: AttendanceSessionRepository(db),
              session: Session(
                userId: 1,
                username: 'admin',
                role: 'admin',
                fullName: 'مدیر',
              ),
              clock: () => DateTime(2026, 5, 12, 8),
            ),
          ),
        ),
      ),
    );
    Future<void> settle() async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
    }

    await settle();
    expect(find.byType(ManualRoster), findsNothing);

    await tester.tap(find.text('غیرحاضر').first);
    await settle();
    expect(find.byType(ManualRoster), findsOneWidget);
    expect(find.text('احمد نوري'), findsOneWidget);
    expect(find.text('کریم کاکړ'), findsNothing);
    // فلټر پټ نه دی: د «پرمختللي فلټرونه» تڼۍ يې شمېر ښیي.
    expect(find.text('۱ کسان'), findsOneWidget);

    await tester.tap(find.text('نه دي ثبت شوي').first);
    await settle();
    expect(find.text('کریم کاکړ'), findsOneWidget);
    expect(find.text('احمد نوري'), findsNothing);

    await tester.tap(find.text('نه دي ثبت شوي').first);
    await settle();
    expect(find.text('۳ کسان'), findsOneWidget);
  });
}
