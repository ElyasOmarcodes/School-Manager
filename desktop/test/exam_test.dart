import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/exam_repository.dart';
import 'package:school_manager/data/repositories/student_repository.dart';

void main() {
  late AppDatabase db;
  late ExamRepository exams;
  late AcademicRepository academic;
  late StudentRepository students;

  late int examId;
  late int gradeId;
  late int sectionId;
  late int yearId;
  late List<int> subjectIds;
  late Map<String, int> studentByName;

  setUp(() async {
    db = AppDatabase.memory();
    exams = ExamRepository(db);
    academic = AcademicRepository(db);
    students = StudentRepository(db);

    await academic.seedDefaults(
      yearLabel: '1405',
      startsOn: DateTime(2026, 1, 1),
      endsOn: DateTime(2026, 12, 31),
    );
    await academic.seedDefaultSubjects();

    yearId = (await academic.currentYear())!.id;
    final sections = await academic.sections();
    final tenth = sections.firstWhere((s) => s.level == 10);
    gradeId = tenth.gradeId;
    sectionId = tenth.sectionId;

    final all = await academic.subjects();
    subjectIds = [
      all.firstWhere((s) => s.name == 'ریاضي').id,
      all.firstWhere((s) => s.name == 'پښتو').id,
      all.firstWhere((s) => s.name == 'انګلیسي').id,
    ];

    examId = await exams.create(
      name: 'د لومړۍ ربعې ازموینه',
      examType: 'midterm',
      academicYearId: yearId,
      startsOn: DateTime(2026, 5, 10),
      endsOn: DateTime(2026, 5, 20),
    );
    await exams.addSubjects(
      examId: examId,
      gradeId: gradeId,
      subjectIds: subjectIds,
    );

    studentByName = {};
    var i = 1;
    for (final name in ['احمد', 'کریم', 'زرغونه', 'بلال']) {
      final id = await students.admit(
        student: StudentsCompanion.insert(
          admissionNo: '1405-000$i',
          firstName: name,
          fatherName: 'پلار',
          gender: 'male',
        ),
        guardians: [
          GuardiansCompanion.insert(fullName: 'پلار', relation: 'father'),
        ],
        sectionId: sectionId,
        academicYearId: yearId,
        rollNo: i,
        byUserId: 1,
        byUserName: 'admin',
      );
      studentByName[name] = id;
      i++;
    }
  });

  tearDown(() => db.close());

  Future<List<ExamSubjectRow>> examSubjects() =>
      exams.subjectsOf(examId, gradeId: gradeId);

  /// د یوه مضمون نمرې لیکي.
  Future<void> mark(
    int subjectIndex,
    Map<String, double?> byName, {
    Set<String> absent = const {},
  }) async {
    final subs = await examSubjects();
    await exams.saveMarks(
      examSubjectId: subs[subjectIndex].examSubject.id,
      byStudent: {
        for (final e in byName.entries)
          studentByName[e.key]!: (
            obtained: e.value,
            isAbsent: absent.contains(e.key),
          ),
      },
      byUserId: 1,
    );
  }

  /// د ټولګي د یوه مضمون پاڼه — هماغه چې د نمرو پاڼه يې کاروي.
  Future<List<ResultRow>> sheet([int subjectIndex = 0]) async =>
      (await exams.board(
        [examId],
        filter: ResultFilter(
          sectionId: sectionId,
          subjectId: subjectIds[subjectIndex],
          sort: 'roll',
        ),
      )).rows;

  SubjectResult markOf(List<ResultRow> rows, String name) =>
      rows.firstWhere((r) => r.student.firstName == name).subjects.single;

  // ═════════════════════════════════════════════════════════

  group('د ازموینې جوړول', () {
    test('ازموینه له مضمونونو سره ثبتېږي', () async {
      final list = await exams.list();
      expect(list, hasLength(1));
      expect(list.first.exam.name, 'د لومړۍ ربعې ازموینه');
      expect(list.first.subjectCount, 3);
    });

    test('د لیکلو پرمختګ له صفر څخه پیلېږي', () async {
      final row = (await exams.list()).first;
      // ۳ مضمونه × ۴ شاګردان = ۱۲ نمرې پکار دي.
      expect(row.expectedCount, 12);
      expect(row.markedCount, 0);
      expect(row.isComplete, isFalse);
    });

    test('هماغه مضمون دوه ځله نه زیاتېږي', () async {
      await exams.addSubjects(
        examId: examId,
        gradeId: gradeId,
        subjectIds: subjectIds,
      );
      expect(await examSubjects(), hasLength(3));
    });

    test('خپرول یوه جلا پرېکړه ده', () async {
      expect((await exams.list()).first.exam.isPublished, isFalse);
      await exams.publish(examId, published: true);
      final after = (await exams.list()).first.exam;
      expect(after.isPublished, isTrue);
      expect(after.publishedAt, isNotNull);
    });
  });

  group('د نمرو لیکل', () {
    test('د نمرو پاڼه ټول شاګردان ښیي، حتی هغه چې نمره نه لري', () async {
      final rows = await sheet();
      expect(rows, hasLength(4));
      expect(rows.every((r) => r.subjects.single.obtained == null), isTrue);
      expect(rows.map((r) => r.rollNo), [1, 2, 3, 4]);
    });

    test('نمرې ثبتېږي او بیرته راځي', () async {
      await mark(0, {'احمد': 85, 'کریم': 42});

      final rows = await sheet();
      expect(markOf(rows, 'احمد').obtained, 85);
    });

    test('سمول کار کوي — دویم ثبت نه ماتېږي', () async {
      await mark(0, {'احمد': 85});
      await mark(0, {'احمد': 90});

      final rows = await sheet();
      expect(markOf(rows, 'احمد').obtained, 90);
      expect(await db.select(db.marks).get(), hasLength(1));
    });

    test('له بشپړې نمرې پورته نمره ټکنۍ کېږي', () async {
      // استاد «۹۵۰» ولیکل — یو اضافي صفر. باید ۱۰۰ شي، نه ۹۵۰.
      await mark(0, {'احمد': 950});

      final rows = await sheet();
      expect(markOf(rows, 'احمد').obtained, 100);
    });

    test('غیرحاضر له صفر نمرې بېل دی', () async {
      await mark(0, {'احمد': null, 'کریم': 0}, absent: {'احمد'});

      final rows = await sheet();
      final ahmad = markOf(rows, 'احمد');
      final karim = markOf(rows, 'کریم');

      expect(ahmad.isAbsent, isTrue);
      expect(ahmad.obtained, isNull);
      expect(karim.isAbsent, isFalse);
      expect(karim.obtained, 0);
    });

    test('پرمختګ د لیکلو سره پورته ځي', () async {
      await mark(0, {'احمد': 85, 'کریم': 42, 'زرغونه': 90, 'بلال': 30});
      final row = (await exams.list()).first;
      expect(row.markedCount, 4);
      expect(row.progress, closeTo(33.3, 0.5));
    });
  });

  group('پایلې او درجه', () {
    Future<void> markAll() async {
      await mark(0, {'احمد': 90, 'کریم': 70, 'زرغونه': 90, 'بلال': 30});
      await mark(1, {'احمد': 80, 'کریم': 75, 'زرغونه': 80, 'بلال': 50});
      await mark(2, {'احمد': 70, 'کریم': 65, 'زرغونه': 70, 'بلال': 60});
    }

    test('مجموعه او سلنه سمې دي', () async {
      await markAll();
      final results = await exams.sectionResults(
        examId: examId,
        sectionId: sectionId,
      );
      final ahmad = results.firstWhere((r) => r.student.firstName == 'احمد');

      expect(ahmad.obtainedTotal, 240);
      expect(ahmad.fullTotal, 300);
      expect(ahmad.percent, 80);
      expect(ahmad.band.letter, 'A');
    });

    test('مساوي مجموعه = مساوي درجه، او راتلونکی يې پرېږدي', () async {
      await markAll();
      final results = await exams.sectionResults(
        examId: examId,
        sectionId: sectionId,
      );

      final ahmad = results.firstWhere((r) => r.student.firstName == 'احمد');
      final zarghuna = results.firstWhere(
        (r) => r.student.firstName == 'زرغونه',
      );
      final karim = results.firstWhere((r) => r.student.firstName == 'کریم');

      // دواړه ۲۴۰ لري — دواړه لومړی.
      expect(ahmad.obtainedTotal, zarghuna.obtainedTotal);
      expect(ahmad.rank, 1);
      expect(zarghuna.rank, 1);
      // راتلونکی دویم نه، درېیم دی.
      expect(karim.rank, 3);
    });

    test('یو ناکام مضمون د ښه اوسط سره هم ناکام دی', () async {
      // بلال په ریاضي کې ۳۰ — د ۴۰ تر کچې ښکته.
      await markAll();
      final results = await exams.sectionResults(
        examId: examId,
        sectionId: sectionId,
      );
      final bilal = results.firstWhere((r) => r.student.firstName == 'بلال');

      expect(bilal.percent, closeTo(46.7, 0.2));
      expect(bilal.passedAll, isFalse);
      expect(bilal.failed, hasLength(1));
      expect(bilal.failed.first.subjectName, 'ریاضي');
    });

    test('غیرحاضر مضمون ناکام ګڼل کېږي', () async {
      await mark(0, {'احمد': null}, absent: {'احمد'});
      await mark(1, {'احمد': 90});
      await mark(2, {'احمد': 90});

      final r = await exams.studentResult(
        examId: examId,
        studentId: studentByName['احمد']!,
      );
      expect(r!.failed, hasLength(1));
      expect(r.failed.first.isAbsent, isTrue);
    });

    test('د یوه شاګرد کارنامه له درجې سره راځي', () async {
      await markAll();
      final r = await exams.studentResult(
        examId: examId,
        studentId: studentByName['کریم']!,
      );
      expect(r, isNotNull);
      expect(r!.subjects, hasLength(3));
      expect(r.outOf, 4);
      expect(r.rank, 3);
    });

    test('نه‌لیکل شوې نمره صفر ګڼل کېږي، نه چې کرښه ورکه شي', () async {
      // یوازې یو مضمون لیکل شوی — پاتې دوه تش دي.
      await mark(0, {'احمد': 90});
      final r = await exams.studentResult(
        examId: examId,
        studentId: studentByName['احمد']!,
      );
      expect(r!.subjects, hasLength(3));
      expect(r.obtainedTotal, 90);
      expect(r.fullTotal, 300);
    });
  });

  group('د درجې کچه', () {
    test('هره سلنه خپله درجه مومي', () {
      expect(bandFor(95).letter, 'A+');
      expect(bandFor(90).letter, 'A+');
      expect(bandFor(89.9).letter, 'A');
      expect(bandFor(40).letter, 'E');
      expect(bandFor(39.9).letter, 'F');
      expect(bandFor(0).letter, 'F');
    });
  });

  group('د مضمون انځور', () {
    Future<ExamClassSubject> math() async => (await exams.board(
      [examId],
      filter: ResultFilter(sectionId: sectionId),
    )).classSubjects.firstWhere((s) => s.name == 'ریاضي');

    test('اوسط، لوړه، ټیټه او د پاس شمېر', () async {
      await mark(0, {'احمد': 90, 'کریم': 70, 'زرغونه': 50, 'بلال': 30});
      final m = await math();
      expect(m.inMarks(m.stats.average), 60);
      expect(m.inMarks(m.stats.highest), 90);
      expect(m.inMarks(m.stats.lowest), 30);
      expect(m.stats.passed, 3);
      expect(m.stats.failed, 1);
      expect(m.isComplete, isTrue);
    });

    test('غیرحاضر په اوسط کې نه راځي، خو په ناکامو کې شمېرل کېږي', () async {
      await mark(
        0,
        {'احمد': 100, 'کریم': 50, 'زرغونه': null, 'بلال': null},
        absent: {'زرغونه', 'بلال'},
      );
      final m = await math();
      expect(m.stats.average, 75);
      expect(m.stats.absent, 2);
      expect(m.stats.passed, 2);
      // د ټولګي په پایله کې هم غیرحاضر «ناکام» دی — شمېرې سره نه اوړي.
      expect(m.stats.failed, 2);
    });
  });

  // ═════════════════════════════════════════════════════════
  //  د افغانستان نصاب: ۴۰ + ۶۰ = ۱۰۰
  // ═════════════════════════════════════════════════════════

  group('د نمرو طرحه', () {
    test('تلواله ۴۰ + ۶۰ = ۱۰۰، بریا ۴۰٪', () async {
      final s = await exams.scheme();
      expect(s.yearTotal, 100);
      expect([for (final k in s.counted) k.fullMark], [40, 60]);
      expect(s.passMarkFor(40), 16);
      expect(s.passMarkFor(60), 24);
      expect(s.passMarkFor(100), 40);
      expect(s.kindOf('monthly').weight, 0);
    });

    test('خراب یا تش JSON تلوالې ته راګرځي', () {
      for (final bad in [null, '', '{', '[]', '{"kinds":[]}', '{"kinds":7}']) {
        expect(ExamScheme.parse(bad).yearTotal, 100, reason: '$bad');
      }
    });

    test('ثبت او بېرته لوستل، نوی ډول هم', () async {
      await db
          .into(db.schools)
          .insert(SchoolsCompanion.insert(name: 'ازمایښت'));
      final s = await exams.scheme();
      final key = s.nextKey();
      await exams.saveScheme(
        s.copyWith(
          kinds: [
            ...s.kinds,
            ExamKind(key: key, name: 'شفاهي', fullMark: 25, counts: true),
          ],
          passPercent: 50,
        ),
      );
      final back = await exams.scheme();
      expect(back.kindOf(key).name, 'شفاهي');
      expect(back.yearTotal, 125);
      expect(back.passMarkFor(40), 20);
      expect(back.nextKey(), isNot(key));
    });

    test('بې نمرو ازموینه د طرحې سره بدلېږي؛ لیکل شوې نه', () async {
      await db
          .into(db.schools)
          .insert(SchoolsCompanion.insert(name: 'ازمایښت'));
      final fin = await exams.create(
        name: 'کلنۍ',
        examType: 'final',
        academicYearId: yearId,
        weightPercent: 60,
        startsOn: DateTime(2026, 11, 1),
        endsOn: DateTime(2026, 11, 9),
      );
      await exams.addSubjects(
        examId: fin,
        gradeId: gradeId,
        subjectIds: subjectIds,
        fullMark: 60,
        passMark: 24,
      );
      await mark(0, {'احمد': 85});
      final s = await exams.scheme();
      await exams.saveScheme(
        s.copyWith(
          kinds: [
            for (final k in s.kinds) k.counts ? k.copyWith(fullMark: 50) : k,
          ],
        ),
      );
      final a = await exams.subjectsOf(fin);
      expect(a.first.examSubject.fullMark, 50);
      expect(a.first.examSubject.passMark, 20);
      expect((await exams.byId(fin))!.weightPercent, 50);
      final b = await exams.subjectsOf(examId);
      expect(b.first.examSubject.fullMark, 100);
    });
  });

  group('څلورنیم‌میاشتنۍ + کلنۍ', () {
    late int mid;
    late int fin;

    Future<int> exam(String kind, int full, DateTime on) async {
      final id = await exams.create(
        name: kind,
        examType: kind,
        academicYearId: yearId,
        weightPercent: (await exams.scheme()).kindOf(kind).weight,
        startsOn: on,
        endsOn: on,
      );
      await exams.addSubjects(
        examId: id,
        gradeId: gradeId,
        subjectIds: subjectIds,
        fullMark: full,
        passMark: (full * 0.4).round(),
      );
      return id;
    }

    /// [byName]: نوم → د درې مضامینو نمرې؛ `-1` = غیرحاضر، `null` = تش.
    Future<void> put(int id, Map<String, List<double?>> byName) async {
      for (final (i, es) in (await exams.subjectsOf(id)).indexed) {
        await exams.saveMarks(
          examSubjectId: es.examSubject.id,
          byStudent: {
            for (final e in byName.entries)
              if (e.value[i] != null)
                studentByName[e.key]!: (
                  obtained: e.value[i] == -1 ? null : e.value[i],
                  isAbsent: e.value[i] == -1,
                ),
          },
          byUserId: 1,
        );
      }
    }

    setUp(() async {
      mid = await exam('midterm', 40, DateTime(2026, 7, 20));
      fin = await exam('final', 60, DateTime(2026, 11, 20));
      await put(mid, {
        'احمد': [32, 38, 40],
        'کریم': [10, 30, 30],
        'زرغونه': [12, 20, 20],
        'بلال': [20, -1, 20],
      });
      await put(fin, {
        'احمد': [46, 56, 58],
        'کریم': [35, 40, 40],
        'زرغونه': [20, 30, 30],
        'بلال': [30, 30, null],
      });
    });

    ResultRow of(ExamBoard b, String n) =>
        b.all.firstWhere((r) => r.student.firstName == n);

    test('۳۲ + ۴۶ = ۷۸ له ۱۰۰، او دواړه برخې ښکاري', () async {
      final b = await exams.board([mid, fin]);
      expect(b.isCombined, isTrue);
      expect([for (final e in b.exams) e.id], [mid, fin]);
      final r = of(b, 'احمد');
      expect(r.subjects.first.obtained, 78);
      expect(r.subjects.first.fullMark, 100);
      expect([for (final x in r.subjects.first.parts) x!.obtained], [32, 46]);
      expect(r.obtainedTotal, 270);
      expect(r.fullTotal, 300);
      expect(r.percent, 90);
      expect(r.isTop(b.scheme), isTrue);
      expect(r.rank, 1);
    });

    test('بریا د مجموعې له مخې ده، نه د هرې ازموینې', () async {
      final b = await exams.board([mid, fin]);
      // کریم: ۱۰ + ۳۵ = ۴۵ ← کامیاب، که څه هم په څلورنیم‌میاشتنۍ کې ناکام و.
      expect(of(b, 'کریم').outcome, ExamOutcome.passed);
      final m = await exams.board([mid]);
      expect(of(m, 'کریم').outcome, ExamOutcome.failed);
      // زرغونه: ۱۲ + ۲۰ = ۳۲ ← په یوه مضمون کې پاتې.
      final z = of(b, 'زرغونه');
      expect(z.outcome, ExamOutcome.failed);
      expect(z.failed.single.obtained, 32);
    });

    test('نیمه لیکل شوې پایله «نیمګړې» ده، نه ناکامه', () async {
      final r = of(await exams.board([mid, fin]), 'بلال');
      expect(r.outcome, ExamOutcome.partial);
      expect(r.anyAbsent, isTrue);
    });

    test('زړه ازموینه چې له ۱۰۰ لیکل شوې وه، ۴۰ ته راوړل کېږي', () async {
      final old = await exam('midterm', 100, DateTime(2026, 7, 1));
      await put(old, {
        'احمد': [80, 95, 100],
      });
      final r = of(await exams.board([old, fin]), 'احمد');
      expect(r.subjects.first.obtained, 32 + 46);
      expect(r.subjects.first.fullMark, 100);
    });

    test('فلټرونه: کامیاب، ناکام، ممتاز، لومړي، غیرحاضر، نیمګړي', () async {
      final b = await exams.board([mid, fin]);
      List<String> pick(ResultFilter f) => [
        for (final r in b.filtered(f).rows) r.student.firstName,
      ];
      expect(pick(const ResultFilter(outcome: 'passed')), ['احمد', 'کریم']);
      expect(pick(const ResultFilter(outcome: 'failed')), ['زرغونه']);
      expect(pick(const ResultFilter(outcome: 'top')), ['احمد']);
      expect(pick(const ResultFilter(outcome: 'absent')), ['بلال']);
      expect(pick(const ResultFilter(outcome: 'pending')), ['بلال']);
      expect(pick(const ResultFilter(outcome: 'first3')), hasLength(3));
      expect(pick(const ResultFilter()), hasLength(4));
    });

    test('د نمرې شرط: پورته، ټیټ، مساوي، ترمنځ', () async {
      final math = subjectIds.first;
      final b = await exams.board([mid], filter: ResultFilter(subjectId: math));
      List<String> pick(MarkTest t) => [
        for (final r
            in b
                .filtered(ResultFilter(subjectId: math, mark: t, sort: 'roll'))
                .rows)
          r.student.firstName,
      ];
      expect(pick(const MarkTest(MarkOp.atLeast, 20)), ['احمد', 'بلال']);
      expect(pick(const MarkTest(MarkOp.atMost, 12)), ['کریم', 'زرغونه']);
      expect(pick(const MarkTest(MarkOp.equal, 20)), ['بلال']);
      expect(pick(const MarkTest(MarkOp.between, 11, 25)), ['زرغونه', 'بلال']);
      // سرچپه لیکل شوي حدونه هم سم کار کوي.
      expect(pick(const MarkTest(MarkOp.between, 25, 11)), ['زرغونه', 'بلال']);
    });

    test('فلټر درجه نه بدلوي', () async {
      final b = await exams.board([mid, fin]);
      final z = b.filtered(const ResultFilter(outcome: 'failed')).rows.single;
      expect(z.rank, of(b, 'زرغونه').rank);
      expect(z.rank, 3);
    });

    test('کارنامه: یوه ازموینه، او دواړه یوځای', () async {
      final ids = [studentByName['احمد']!, studentByName['کریم']!];
      final one = await exams.reportCards(examIds: [mid], studentIds: ids);
      expect(one, hasLength(2));
      expect(one.first.exams.single.id, mid);
      final both = await exams.reportCards(
        examIds: [mid, fin],
        studentIds: ids,
      );
      final a = both.firstWhere(
        (c) => c.result.student.id == studentByName['احمد'],
      );
      expect(a.exams, hasLength(2));
      expect(a.result.obtainedTotal, 270);
      expect(a.result.outOf, 4);
    });

    test(
      'د ازموینې سمون: د لیکل شوې نمرې لاندې بشپړه نمره نه منل کېږي',
      () async {
        final err = await exams.setSubjects(
          examId: mid,
          subjectsByGrade: {gradeId: subjectIds},
          fullMark: 30,
          passMark: 12,
        );
        expect(err, isNotNull);
        expect((await exams.subjectsOf(mid)).first.examSubject.fullMark, 40);
        expect(
          await exams.setSubjects(
            examId: mid,
            subjectsByGrade: {gradeId: subjectIds},
            fullMark: 50,
            passMark: 20,
          ),
          isNull,
        );
        expect((await exams.subjectsOf(mid)).first.examSubject.fullMark, 50);
      },
    );

    test('د لیکل شویو نمرو مضمون نه لرې کېږي', () async {
      final err = await exams.setSubjects(
        examId: mid,
        subjectsByGrade: {gradeId: subjectIds.take(2).toList()},
        fullMark: 40,
        passMark: 16,
      );
      expect(err, isNotNull);
      expect(await exams.subjectsOf(mid), hasLength(3));
    });
  });

  group('مضمونونه', () {
    test('تلواله مضمونونه دیني او عصري دواړه لري', () async {
      final all = await academic.subjects();
      expect(all.where((s) => s.isReligious).length, greaterThanOrEqualTo(4));
      expect(all.where((s) => !s.isReligious).length, greaterThanOrEqualTo(8));
    });

    test('د یوه ټولګي مضمونونه عام مضمونونه هم لري', () async {
      final special = await academic.addSubject(
        name: 'اقتصاد',
        gradeId: gradeId,
      );
      final forGrade = await academic.subjects(gradeId: gradeId);

      expect(forGrade.map((s) => s.id), contains(special));
      expect(forGrade.map((s) => s.name), contains('ریاضي'));
    });

    test('دوه ځله کرل مضمونونه نه دوهڅنده کوي', () async {
      final before = (await academic.subjects()).length;
      await academic.seedDefaultSubjects();
      expect(await academic.subjects(), hasLength(before));
    });
  });
}
