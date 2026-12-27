@Tags(['perf'])
library;

import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/attendance_repository.dart';
import 'package:school_manager/data/repositories/report_repository.dart';
import 'package:school_manager/data/repositories/student_repository.dart';
import 'package:school_manager/data/repositories/year_repository.dart';

/// د کارکړنې ازموینه — د یوه ریښتیني ښوونځي د کال په اندازه ډیټا.
///
/// دا ازموینه یوه پوښتنه ځوابوي: ایا SQLite د زرګونو ریکارډونو
/// مدیریت کولی شي؟ او ایا ژبه پکې رول لري؟
///
/// پایله: نه ژبه، بلکې **index** پرېکړه کوي. لاندې شمېرې دا ښیي.
void main() {
  const students = 850;
  const schoolDays = 200;
  const totalRows = students * schoolDays; // ۱۷۰,۰۰۰

  late AppDatabase db;

  setUpAll(() async {
    // index ټول د `onCreate` په مهال جوړېږي — د یادښت ډیټابیس کې هم.
    db = AppDatabase.memory();

    final sw = Stopwatch()..start();

    await db.batch((b) {
      for (var i = 1; i <= students; i++) {
        b.insert(
          db.students,
          StudentsCompanion.insert(
            admissionNo: 'S-${i.toString().padLeft(4, '0')}',
            firstName: 'شاګرد$i',
            fatherName: 'پلار$i',
            gender: i.isEven ? 'male' : 'female',
          ),
        );
      }
    });

    final start = DateTime(2026, 1, 1);
    // په ډلو کې لیکو — چې د یوه لوی batch یادښت ونه نیسي.
    for (var day = 0; day < schoolDays; day += 20) {
      await db.batch((b) {
        for (var d = day; d < day + 20 && d < schoolDays; d++) {
          final date = start.add(Duration(days: d));
          for (var s = 1; s <= students; s++) {
            b.insert(
              db.attendances,
              AttendancesCompanion.insert(
                studentId: s,
                date: date,
                // ~۹۴٪ حاضر — د ریښتیني ښوونځي په څېر.
                status: (s + d) % 17 == 0 ? 'absent' : 'present',
              ),
            );
          }
        }
      });
    }

    sw.stop();
    // ignore: avoid_print
    print('د $totalRows کرښو لیکل: ${sw.elapsedMilliseconds}ms');
  });

  /// **اصلي پوښتنې د پروګرام، پر بشپړ ښوونځي** — نه یوازې خام SQL.
  /// ماسپښین دوهمه ناسته هم شته، نو د ورځې شرط هم تمرین کېږي.
  group('پاڼې پر ۸۵۰ شاګردانو', () {
    final day = DateTime(2026, 5, 12);

    setUpAll(() async {
      await db.into(db.schools).insert(SchoolsCompanion.insert(name: 'لویه'));
      await AcademicRepository(db).seedDefaults(
        yearLabel: '1405',
        startsOn: DateTime(2026),
        endsOn: DateTime(2026, 12, 31),
        fromLevel: 1,
        toLevel: 12,
        sectionNames: const ['الف', 'ب'],
      );
      final secs = await db.select(db.sections).get();
      final year = (await db.select(db.academicYears).get()).single;
      await db.batch((b) {
        for (var s = 1; s <= students; s++) {
          b.insert(
            db.enrollments,
            EnrollmentsCompanion.insert(
              studentId: s,
              sectionId: secs[s % secs.length].id,
              academicYearId: year.id,
            ),
          );
          b.insert(
            db.attendances,
            AttendancesCompanion.insert(
              studentId: s,
              date: day,
              status: 'absent',
              sessionId: const Value(9),
            ),
          );
        }
      });
    });

    Future<T> timed<T>(String name, int maxMs, Future<T> Function() f) async {
      await f(); // لومړی ځل پوښتنه چمتو کوي
      final sw = Stopwatch()..start();
      final r = await f();
      // ignore: avoid_print
      print('$name: ${sw.elapsedMilliseconds}ms');
      expect(sw.elapsedMilliseconds, lessThan(maxMs), reason: name);
      return r;
    }

    test('لټون په څو کلیمو', () async {
      final page = await timed(
        'لټون',
        250,
        () => StudentRepository(
          db,
        ).list(filter: const StudentFilter(query: 'پلار۴۲۳ شاګرد۴۲۳')),
      );
      expect(page.items.single.student.id, 423);
    });

    test('د ورځې غیرحاضران — دوهمه ناسته نه شمېرل کېږي', () async {
      final list = await timed(
        'غیرحاضران',
        250,
        () => AttendanceRepository(db).absentees(day),
      );
      expect(list, hasLength(students ~/ 17));
    });

    test('د میاشتې راپور', () async {
      final r = await timed(
        'میاشتنی راپور',
        900,
        () => ReportRepository(db).attendance(
          month: day,
          from: DateTime(2026, 5),
          to: DateTime(2026, 5, 31),
        ),
      );
      expect(r.rows, hasLength(students));
    });

    test('د کال تړلو او ارتقا جدول', () async {
      final rows = await timed(
        'ارتقا',
        1500,
        () => YearRepository(db).promotionPlan(),
      );
      expect(rows, hasLength(students));
    });
  });

  tearDownAll(() => db.close());

  test('ډیټا ریښتیا لیکل شوې', () async {
    final n = await db
        .customSelect('SELECT COUNT(*) AS c FROM attendances')
        .getSingle();
    expect(n.data['c'], greaterThanOrEqualTo(totalRows));
  });

  test('د یوه شاګرد کلنۍ حاضري — تر ۵۰ms', () async {
    final sw = Stopwatch()..start();
    final rows = await (db.select(
      db.attendances,
    )..where((a) => a.studentId.equals(423) & a.sessionId.equals(0))).get();
    sw.stop();

    // ignore: avoid_print
    print(
      'د یوه شاګرد کلنۍ حاضري (${rows.length} کرښې): '
      '${sw.elapsedMicroseconds}µs',
    );

    expect(rows, hasLength(schoolDays));
    expect(sw.elapsedMilliseconds, lessThan(50));
  });

  test('د یوې ورځې غیرحاضران — تر ۵۰ms', () async {
    final day = DateTime(2026, 1, 1).add(const Duration(days: 60));
    final sw = Stopwatch()..start();
    final rows = await (db.select(
      db.attendances,
    )..where((a) => a.date.equals(day) & a.status.equals('absent'))).get();
    sw.stop();

    // ignore: avoid_print
    print(
      'د یوې ورځې غیرحاضران (${rows.length} تنه): '
      '${sw.elapsedMicroseconds}µs',
    );

    expect(sw.elapsedMilliseconds, lessThan(50));
  });

  test('د ټول کال د حاضرۍ سلنه — تر ۵۰۰ms', () async {
    final sw = Stopwatch()..start();
    final r = await db
        .customSelect(
          "SELECT status, COUNT(*) AS c FROM attendances GROUP BY status",
        )
        .get();
    sw.stop();

    // ignore: avoid_print
    print(
      'د ټول کال ټولټال ($totalRows کرښې): '
      '${sw.elapsedMilliseconds}ms',
    );

    expect(r, isNotEmpty);
    expect(sw.elapsedMilliseconds, lessThan(500));
  });

  test('index ریښتیا کارېږي — نه د ټول جدول لټون', () async {
    final plan = await db
        .customSelect(
          'EXPLAIN QUERY PLAN '
          'SELECT * FROM attendances WHERE student_id = 423',
        )
        .get();

    final text = plan.map((r) => r.data.values.join(' ')).join('\n');
    // ignore: avoid_print
    print('پلان: $text');

    // که دلته «SCAN» راشي، index نه کارېږي او سیسټم به ورو شي.
    expect(text.toUpperCase(), contains('USING INDEX'));
  });
}
