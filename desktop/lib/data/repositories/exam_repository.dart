import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/text_search.dart';
import '../db/database.dart';
import 'exam_scheme.dart';
import '../../core/l10n/tr.dart';

export 'exam_scheme.dart';

// ═══════════════════════════════════════════════════════════
//  د نمرو کچه
// ═══════════════════════════════════════════════════════════

/// یوه درجه — «اعلی»، «ډېر ښه»…
class GradeBand {
  final double minPercent;
  final String letter;
  final String _label;
  String get label => tr(_label);
  const GradeBand(this.minPercent, this.letter, this._label);
}

/// **دا کچه ولې دا شان ده؟** په افغانستان کې د پوهنې وزارت کچه له
/// ۱۰۰ څخه ده او د کامیابۍ حد ۴۰ دی — نه ۵۰ او نه د A/B/C امریکايي
/// بڼه. نو د پاس/ناکام کرښه دلته ۴۰ ده، او نومونه هغه دي چې د
/// کارنامې پر مخ لیکل کېږي.
const List<GradeBand> gradeBands = [
  GradeBand(90, 'A+', 'اعلی'),
  GradeBand(80, 'A', 'ډېر ښه'),
  GradeBand(70, 'B', 'ښه'),
  GradeBand(60, 'C', 'منځنی'),
  GradeBand(50, 'D', 'بس'),
  GradeBand(40, 'E', 'کمزوری'),
  GradeBand(0, 'F', 'ناکام'),
];

GradeBand bandFor(double percent) =>
    gradeBands.firstWhere((b) => percent >= b.minPercent);

// ═══════════════════════════════════════════════════════════
//  ماډلونه
// ═══════════════════════════════════════════════════════════

/// مضمون د **کتاب** په نوم ښکاري («صرف بهایي»)، نه د فن په نوم.
const subjectTitleSql =
    "COALESCE(NULLIF(TRIM(COALESCE(sub.book, '')), ''), sub.name)";

class ExamRow {
  final Exam exam;
  final int subjectCount;
  final int markedCount;
  final int expectedCount;

  const ExamRow({
    required this.exam,
    this.subjectCount = 0,
    this.markedCount = 0,
    this.expectedCount = 0,
  });

  double get progress =>
      expectedCount == 0 ? 0 : (markedCount / expectedCount) * 100;
  bool get isComplete => expectedCount > 0 && markedCount >= expectedCount;
}

/// یو مضمون د یوې ازموینې دننه، له نوم سره.
class ExamSubjectRow {
  final ExamSubject examSubject;
  final String subjectName;
  final String gradeName;

  const ExamSubjectRow({
    required this.examSubject,
    required this.subjectName,
    required this.gradeName,
  });
}

/// د یوه مضمون پایله د یوه شاګرد لپاره.
class SubjectResult {
  final int subjectId;

  /// د `exam_subjects` کرښه — د ثبت لپاره. په راټوله پایله کې `null`.
  final int? examSubjectId;
  final String subjectName;
  final double? obtained;
  final int fullMark;
  final int passMark;
  final bool isAbsent;

  /// **په راټوله پایله کې** د هرې ازموینې برخه («۳۲ + ۴۶»)، د ازموینو په
  /// ترتیب؛ `null` = دا مضمون په هغه ازموینه کې نه و.
  final List<SubjectResult?> parts;

  const SubjectResult({
    required this.subjectName,
    required this.fullMark,
    required this.passMark,
    this.subjectId = 0,
    this.examSubjectId,
    this.obtained,
    this.isAbsent = false,
    this.parts = const [],
  });

  /// نمره ثبت شوې (یا «غیرحاضر» لیکل شوی). تشه خانه ناکامي نه ده.
  /// په راټوله پایله کې: **ټولې** برخې ثبت دي.
  bool get isEntered => parts.isEmpty
      ? isAbsent || obtained != null
      : parts.every((p) => p == null || p.isEntered);

  /// لږ تر لږه یوه برخه ثبت ده.
  bool get anyEntered =>
      parts.isEmpty ? isEntered : parts.any((p) => p?.isEntered ?? false);

  /// تر اوسه د ثبت شویو برخو بشپړه نمره.
  int get enteredFull => parts.isEmpty
      ? (isEntered ? fullMark : 0)
      : parts.fold(0, (a, p) => a + (p?.enteredFull ?? 0));

  /// په یوه برخه کې هم غیرحاضر و.
  bool get everAbsent => isAbsent || parts.any((p) => p?.isAbsent ?? false);

  bool get passed => !isAbsent && (obtained ?? 0) + 1e-9 >= passMark;
  double get percent => fullMark == 0 ? 0 : ((obtained ?? 0) / fullMark) * 100;
}

/// د یوه شاګرد د ازموینې پایله — **څلور حالته، نه دوه**.
///
/// پخوا هغه چې لا نمره نه لرله «ناکام» ښکارېده، او د یوې نوې ازموینې
/// پاڼې ټول ټولګی سور ښوده. نه‌ثبت شوې نمره ناکامي نه ده.
enum ExamOutcome { none, partial, passed, failed }

mixin _Outcome {
  List<SubjectResult> get subjects;

  bool get hasMarks => subjects.any((s) => s.anyEntered);
  bool get isComplete =>
      subjects.isNotEmpty && subjects.every((s) => s.isEntered);

  /// یوازې هغه مضامین چې نمره يې **ثبت شوې** او نه ده بس.
  List<SubjectResult> get failed => [
    for (final s in subjects)
      if (s.isEntered && !s.passed) s,
  ];

  bool get passedAll => isComplete && failed.isEmpty;

  ExamOutcome get outcome => !hasMarks
      ? ExamOutcome.none
      : !isComplete
      ? ExamOutcome.partial
      : failed.isEmpty
      ? ExamOutcome.passed
      : ExamOutcome.failed;

  /// تر اوسه د ثبت شویو مضامینو پوره نمرې او سلنه.
  int get enteredFull => subjects.fold(0, (a, s) => a + s.enteredFull);
}

/// د یوه شاګرد کارنامه — د پایلو د جدول هماغه کرښه، د خپل ټولګي دننه.
typedef StudentResult = ResultRow;

/// د چاپي کارنامې ټول معلومات — پایله، ټولګی، حاضري، عکس.
class ReportCard {
  final StudentResult result;
  final String className;

  /// هغه ازموینې چې په دې کارنامه کې حساب شوې (یوه یا څو).
  final List<Exam> exams;

  /// د کال له پیله د ازموینې تر پایه.
  final int present;
  final int absent;
  final int leave;

  const ReportCard({
    required this.result,
    required this.className,
    required this.exams,
    this.present = 0,
    this.absent = 0,
    this.leave = 0,
  });

  int get marked => present + absent + leave;
}

/// **د یوې ډلې لنډیز** — ټوله ازموینه، یو ټولګی، یا یو مضمون. هماغه
/// شمېرې په کارتونو، سرلیکونو او فلټرونو کې، نو هېڅکله سره نه اوړي.
class ExamStats {
  final int total;
  final int passed;
  final int failed;

  /// لا نه‌ثبت یا نیمګړې نمرې.
  final int pending;
  final int absent;
  final int top;

  /// د هغو کسانو اوسط سلنه چې نمره لري.
  final double average;
  final double highest;
  final double lowest;

  const ExamStats({
    this.total = 0,
    this.passed = 0,
    this.failed = 0,
    this.pending = 0,
    this.absent = 0,
    this.top = 0,
    this.average = 0,
    this.highest = 0,
    this.lowest = 0,
  });

  factory ExamStats.of(Iterable<ResultRow> rows, ExamScheme scheme) {
    final list = rows.toList();
    int count(bool Function(ResultRow) t) => list.where(t).length;
    // غیرحاضر د اوسط برخه نه ده: هغه ازموینه نه ده ورکړې.
    final scores = [
      for (final r in list)
        if (r.subjects.any((s) => s.obtained != null)) r.percent,
    ];
    return ExamStats(
      total: list.length,
      passed: count((r) => r.outcome == ExamOutcome.passed),
      failed: count((r) => r.outcome == ExamOutcome.failed),
      pending: count(
        (r) =>
            r.outcome == ExamOutcome.none || r.outcome == ExamOutcome.partial,
      ),
      absent: count((r) => r.anyAbsent),
      top: count((r) => r.isTop(scheme)),
      average: scores.isEmpty
          ? 0
          : scores.reduce((a, b) => a + b) / scores.length,
      highest: scores.isEmpty ? 0 : scores.reduce((a, b) => a > b ? a : b),
      lowest: scores.isEmpty ? 0 : scores.reduce((a, b) => a < b ? a : b),
    );
  }

  bool get hasMarks => total > pending || average > 0;
}

/// د ازموینې دننه یو ټولګی — «لسم — الف».
class ExamClass {
  final int sectionId;
  final int gradeId;
  final String name;
  final int subjectCount;

  /// څو نمرې لیکل شوې، له څو څخه.
  final int marked;
  final int expected;
  final ExamStats stats;

  /// اول نمره.
  final ResultRow? first;

  const ExamClass({
    required this.sectionId,
    required this.gradeId,
    required this.name,
    required this.subjectCount,
    required this.marked,
    required this.expected,
    required this.stats,
    this.first,
  });

  double get progress => expected == 0 ? 0 : marked / expected;
  bool get isComplete => expected > 0 && marked >= expected;
}

/// د یوه ټولګي یو مضمون.
class ExamClassSubject {
  final int subjectId;
  final int? examSubjectId;
  final String name;
  final int fullMark;
  final int passMark;
  final int marked;
  final ExamStats stats;

  const ExamClassSubject({
    required this.subjectId,
    required this.name,
    required this.fullMark,
    required this.passMark,
    required this.marked,
    required this.stats,
    this.examSubjectId,
  });

  int get expected => stats.total;
  bool get isComplete => expected > 0 && marked >= expected;

  /// اوسط، لوړه او ټیټه **په نمرو** (نه سلنه) — استاد په نمرو فکر کوي.
  double inMarks(double percent) => percent * fullMark / 100;
}

// ═══════════════════════════════════════════════════════════
//  د پایلو فلټر
// ═══════════════════════════════════════════════════════════

/// د نمرې شرط: «۳۰ او پورته»، «۲۰ او ټیټ»، «مساوي له ۴۰»، «له ۲۰ تر ۳۰».
enum MarkOp { atLeast, atMost, equal, between }

class MarkTest {
  final MarkOp op;
  final double a;
  final double b;
  const MarkTest(this.op, this.a, [this.b = 0]);

  bool matches(double v) {
    const e = 1e-6;
    return switch (op) {
      MarkOp.atLeast => v >= a - e,
      MarkOp.atMost => v <= a + e,
      MarkOp.equal => (v - a).abs() < e,
      MarkOp.between => v >= (a < b ? a : b) - e && v <= (a < b ? b : a) + e,
    };
  }
}

/// **د پایلو فلټر — په هره کچه یو شان.** ټوله ازموینه، یو ټولګی، یو
/// مضمون: هماغه پوښتنې (کامیاب، ناکام، ممتاز، دومره نمرې…).
class ResultFilter {
  final int? gradeId;
  final int? sectionId;

  /// `null` = ټول مضامین.
  final int? subjectId;

  final String query;

  /// `rank` (د نمرو له مخې) | `name` | `roll`
  final String sort;

  /// `all` | `passed` | `failed` | `top` | `first3` | `absent` | `pending`
  final String outcome;

  /// یو مضمون → پر نمره؛ ټول مضامین → پر سلنه.
  final MarkTest? mark;

  const ResultFilter({
    this.gradeId,
    this.sectionId,
    this.subjectId,
    this.query = '',
    this.sort = 'rank',
    this.outcome = 'all',
    this.mark,
  });

  ResultFilter copyWith({
    int? Function()? gradeId,
    int? Function()? sectionId,
    int? Function()? subjectId,
    String? query,
    String? sort,
    String? outcome,
    MarkTest? Function()? mark,
  }) => ResultFilter(
    gradeId: gradeId == null ? this.gradeId : gradeId(),
    sectionId: sectionId == null ? this.sectionId : sectionId(),
    subjectId: subjectId == null ? this.subjectId : subjectId(),
    query: query ?? this.query,
    sort: sort ?? this.sort,
    outcome: outcome ?? this.outcome,
    mark: mark == null ? this.mark : mark(),
  );
}

/// د پایلو یوه کرښه — یو شاګرد، یو یا څو مضامین.
class ResultRow with _Outcome {
  final Student student;
  final int gradeId;
  final int sectionId;

  /// «لسم — الف».
  final String className;
  final int? rollNo;
  @override
  final List<SubjectResult> subjects;
  final double obtained;
  final int full;

  /// `0` = لا نمره نه لري، نو درجه هم نه.
  final int rank;

  /// د درجې د ډلې شمېر — «۳م له ۲۸».
  final int outOf;

  const ResultRow({
    required this.student,
    required this.subjects,
    required this.obtained,
    required this.full,
    required this.rank,
    this.outOf = 0,
    this.gradeId = 0,
    this.sectionId = 0,
    this.className = '—',
    this.rollNo,
  });

  ResultRow ranked(int rank, int outOf) => ResultRow(
    student: student,
    subjects: subjects,
    obtained: obtained,
    full: full,
    rank: rank,
    outOf: outOf,
    gradeId: gradeId,
    sectionId: sectionId,
    className: className,
    rollNo: rollNo,
  );

  String get fullName => [
    student.firstName,
    if (student.lastName?.isNotEmpty ?? false) student.lastName,
  ].join(' ');

  double get obtainedTotal => obtained;
  int get fullTotal => full;

  /// تر اوسه د **ثبت شویو** نمرو سلنه.
  double get percent => enteredFull == 0 ? 0 : (obtained / enteredFull) * 100;

  /// سلنه د **ټولو** مضامینو له مخې — د درجې او ممتازو په پرتله کې. (که
  /// نه، د یوه مضمون ۹۵ به د شپږو له ۹۰ مخکې شوای.)
  double get percentOfAll => full == 0 ? 0 : (obtained / full) * 100;
  GradeBand get band => bandFor(percent);

  // **پاس/ناکام د اوسط له مخې نه ټاکل کېږي** ([_Outcome.failed]). یو
  // شاګرد چې په ریاضي کې ۱۰ واخلي خو په نورو کې ۹۰، اوسط يې ښه دی — خو
  // هغه مضمون ناکام دی او باید بیا ازموینه ورکړي.

  bool get anyAbsent => subjects.any((s) => s.everAbsent);

  /// ممتاز = لوړه سلنه **او** هېڅ ناکام مضمون.
  bool isTop(ExamScheme scheme) =>
      hasMarks && failed.isEmpty && percent + 1e-9 >= scheme.topPercent;
}

/// د پایلو بشپړ جدول: ټول کسان (د درجې سره) او هغه چې فلټر يې غواړي.
class ExamBoard {
  /// د پیل د نېټې په ترتیب — «څلورنیم‌میاشتنۍ، کلنۍ».
  final List<Exam> exams;
  final ExamScheme scheme;

  /// د ډلې ټول کسان — د لنډیز شمېرو لپاره.
  final List<ResultRow> all;

  /// فلټر او ترتیب شوي — پر پرده او په چاپ کې.
  final List<ResultRow> rows;

  const ExamBoard({
    this.exams = const [],
    this.scheme = ExamScheme.standard,
    this.all = const [],
    this.rows = const [],
  });

  bool get isCombined => exams.length > 1;
  ExamStats get stats => ExamStats.of(all, scheme);

  /// د ټولو کسانو مضامین، په ترتیب — د جدول ستنې.
  List<SubjectResult> get subjects {
    final seen = <int, SubjectResult>{};
    for (final r in all) {
      for (final s in r.subjects) {
        seen.putIfAbsent(s.subjectId, () => s);
      }
    }
    return seen.values.toList();
  }

  /// هماغه جدول، بل فلټر — پرته له دې چې ډیټابیس بیا ولوستل شي.
  ExamBoard filtered(ResultFilter f) => ExamBoard(
    exams: exams,
    scheme: scheme,
    all: all,
    rows: ExamRepository.applyFilter(all, f, scheme),
  );

  List<ExamClass> get classes {
    final groups = <int, List<ResultRow>>{};
    for (final r in all) {
      groups.putIfAbsent(r.sectionId, () => []).add(r);
    }
    return [
      for (final g in groups.values)
        () {
          final ranked = ExamRepository.rankRows(g);
          final first = ranked.where((r) => r.rank == 1).firstOrNull;
          return ExamClass(
            sectionId: g.first.sectionId,
            gradeId: g.first.gradeId,
            name: g.first.className,
            subjectCount: g.first.subjects.length,
            marked: g.fold(
              0,
              (a, r) => a + r.subjects.where((s) => s.isEntered).length,
            ),
            expected: g.fold(0, (a, r) => a + r.subjects.length),
            stats: ExamStats.of(g, scheme),
            first: first != null && first.obtained > 0 ? first : null,
          );
        }(),
    ];
  }

  List<ExamClassSubject> get classSubjects => [
    for (final s in subjects)
      () {
        final rows = [
          for (final r in all)
            if (r.subjects.where((x) => x.subjectId == s.subjectId).firstOrNull
                case final SubjectResult x)
              ExamRepository.single(r, x),
        ];
        return ExamClassSubject(
          subjectId: s.subjectId,
          examSubjectId: s.examSubjectId,
          name: s.subjectName,
          fullMark: s.fullMark,
          passMark: s.passMark,
          marked: rows.where((r) => r.subjects.first.isEntered).length,
          stats: ExamStats.of(rows, scheme),
        );
      }(),
  ];

  /// لومړي کسان — د ټول جدول، د سلنې له مخې. مساوي کسان ټول راځي.
  List<ResultRow> leaders(int limit) => [
    for (final r in rankedAll)
      if (r.rank > 0 && r.rank <= limit && r.obtained > 0) r,
  ];

  /// د هر ټولګي لومړي — د ټولګي خپله درجه.
  List<({ExamClass cls, List<ResultRow> top})> leadersPerClass(int limit) {
    final groups = <int, List<ResultRow>>{};
    for (final r in all) {
      groups.putIfAbsent(r.sectionId, () => []).add(r);
    }
    return [
      for (final c in classes)
        if ([
              for (final r in ExamRepository.rankRows(groups[c.sectionId]!))
                if (r.rank > 0 && r.rank <= limit && r.obtained > 0) r,
            ]..sort((a, b) => a.rank.compareTo(b.rank))
            case final List<ResultRow> top when top.isNotEmpty)
          (cls: c, top: top),
    ];
  }

  List<ResultRow> get rankedAll =>
      [...all]..sort((a, b) => _byRank(a.rank).compareTo(_byRank(b.rank)));
}

int _byRank(int r) => r == 0 ? 1 << 30 : r;

// ═══════════════════════════════════════════════════════════

class ExamRepository {
  final AppDatabase db;
  ExamRepository(this.db);

  // ── طرحه ────────────────────────────────────────────────

  Future<ExamScheme> scheme() async {
    final s = await (db.select(db.schools)..limit(1)).getSingleOrNull();
    return ExamScheme.parse(s?.examSchemeJson);
  }

  /// طرحه ساتي، او هغه ازموینې ورسره برابروي چې **لا هېڅ نمره نه لري**.
  ///
  /// هغه ازموینه چې نمرې پکې لیکل شوې، نه لمسېږي: «۳۵ له ۴۰» په یوه
  /// بدلون «۳۵ له ۵۰» نه شي کېدی. هغه د ازموینې له خپل سمونه بدلېږي.
  Future<void> saveScheme(ExamScheme next) async {
    await db.transaction(() async {
      await db
          .update(db.schools)
          .write(SchoolsCompanion(examSchemeJson: Value(next.toJson())));
      for (final k in next.kinds) {
        final empty = await db
            .customSelect(
              '''
SELECT e.id AS id FROM exams e
WHERE e.exam_type = ? AND e.deleted_at IS NULL AND NOT EXISTS (
  SELECT 1 FROM marks m JOIN exam_subjects es ON es.id = m.exam_subject_id
  WHERE es.exam_id = e.id)
''',
              variables: [Variable<String>(k.key)],
              readsFrom: {db.exams, db.marks, db.examSubjects},
            )
            .get();
        for (final r in empty) {
          final id = r.read<int>('id');
          await update(id: id, weightPercent: k.weight);
          await _setMarksRange(id, k.fullMark, next.passMarkFor(k.fullMark));
        }
      }
    });
  }

  Future<void> _setMarksRange(int examId, int full, int pass) =>
      (db.update(db.examSubjects)..where((e) => e.examId.equals(examId))).write(
        ExamSubjectsCompanion(fullMark: Value(full), passMark: Value(pass)),
      );

  // ── ازموینې ─────────────────────────────────────────────

  Future<List<ExamRow>> list({int? academicYearId}) async {
    final rows = await db
        .customSelect(
          '''
SELECT e.*,
  (SELECT COUNT(*) FROM exam_subjects es WHERE es.exam_id = e.id)
    AS subject_count,
  (SELECT COUNT(*) FROM marks m
     JOIN exam_subjects es2 ON es2.id = m.exam_subject_id
     WHERE es2.exam_id = e.id) AS marked_count,
  -- څومره نمرې باید ولیکل شي: د هر مضمون × د هغه ټولګي شاګردان.
  (SELECT COALESCE(SUM(cnt), 0) FROM (
      SELECT (SELECT COUNT(*) FROM enrollments en
                JOIN sections sc ON sc.id = en.section_id
                JOIN students st ON st.id = en.student_id
              WHERE sc.grade_id = es3.grade_id
                AND st.deleted_at IS NULL
                -- تعلیق شوی شاګرد ازموینه نه ورکوي؛ که يې وشمېرو،
                -- پرمختګ به هېڅکله ۱۰۰٪ ته ونه رسېږي.
                AND st.status <> 'suspended'
                AND ${examRosterSql('en', 'es3.exam_id')}) AS cnt
      FROM exam_subjects es3 WHERE es3.exam_id = e.id
   )) AS expected_count
FROM exams e
WHERE e.deleted_at IS NULL
  ${academicYearId == null ? '' : 'AND e.academic_year_id = ?'}
ORDER BY e.starts_on DESC
''',
          variables: [
            if (academicYearId != null) Variable<int>(academicYearId),
          ],
          readsFrom: {
            db.exams,
            db.examSubjects,
            db.marks,
            db.enrollments,
            db.sections,
          },
        )
        .get();

    return rows
        .map(
          (r) => ExamRow(
            exam: db.exams.map(r.data),
            subjectCount: r.read<int>('subject_count'),
            markedCount: r.read<int>('marked_count'),
            expectedCount: r.read<int>('expected_count'),
          ),
        )
        .toList();
  }

  Future<int> create({
    required String name,
    required String examType,
    required int academicYearId,
    int term = 1,
    int weightPercent = 100,
    required DateTime startsOn,
    required DateTime endsOn,
  }) {
    return db
        .into(db.exams)
        .insert(
          ExamsCompanion.insert(
            name: name,
            examType: Value(examType),
            academicYearId: academicYearId,
            term: Value(term),
            weightPercent: Value(weightPercent),
            startsOn: startsOn,
            endsOn: endsOn,
          ),
        );
  }

  /// د یوې ازموینې مضمونونه — د هر ټولګي لپاره.
  ///
  /// **ولې «ټول مضمونونه» پخپله نه اضافه کوو؟** ځکه چې د یوې میاشتنۍ
  /// ازموینې لپاره ښايي یوازې درې مضمونه وي. که ټول پخپله راغلل،
  /// مدیر به يې پاکولو ته اړ و — او د نه‌لیکل شویو نمرو شمېر به يې
  /// غلط ښوده.
  Future<void> addSubjects({
    required int examId,
    required int gradeId,
    required List<int> subjectIds,
    int fullMark = 100,
    int passMark = 40,
  }) async {
    var order = 0;
    for (final sid in subjectIds) {
      await db
          .into(db.examSubjects)
          .insert(
            ExamSubjectsCompanion.insert(
              examId: examId,
              gradeId: gradeId,
              subjectId: sid,
              fullMark: Value(fullMark),
              passMark: Value(passMark),
              sortOrder: Value(order++),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<List<ExamSubjectRow>> subjectsOf(int examId, {int? gradeId}) async {
    final rows = await db
        .customSelect(
          '''
SELECT es.*, $subjectTitleSql AS subject_name, g.name AS grade_name
FROM exam_subjects es
JOIN subjects sub ON sub.id = es.subject_id
JOIN grades g ON g.id = es.grade_id
WHERE es.exam_id = ? ${gradeId == null ? '' : 'AND es.grade_id = ?'}
ORDER BY g.level, es.sort_order
''',
          variables: [
            Variable<int>(examId),
            if (gradeId != null) Variable<int>(gradeId),
          ],
          readsFrom: {db.examSubjects, db.subjects, db.grades},
        )
        .get();

    return rows
        .map(
          (r) => ExamSubjectRow(
            examSubject: db.examSubjects.map(r.data),
            subjectName: r.read<String>('subject_name'),
            gradeName: r.read<String>('grade_name'),
          ),
        )
        .toList();
  }

  Future<void> publish(int examId, {required bool published}) {
    return (db.update(db.exams)..where((e) => e.id.equals(examId))).write(
      ExamsCompanion(
        isPublished: Value(published),
        publishedAt: Value(published ? appNow() : null),
      ),
    );
  }

  // ── نمرې ────────────────────────────────────────────────

  /// ډله‌ییز ثبت — استاد ټوله کرښه ډکوي بیا یو ځل ساتي.
  ///
  /// **تشه خانه** (`obtained: null`, نه غیرحاضر) = نمره **پاکېږي**. پخوا
  /// تشې خانې پرېښودل کېدې، نو هغه نمره چې په تېروتنه د بل شاګرد پر
  /// نوم لیکل شوې وه، هېڅکله نه شوه لرې کېدی.
  Future<int> saveMarks({
    required int examSubjectId,
    required Map<int, ({double? obtained, bool isAbsent})> byStudent,
    required int byUserId,

    /// د نمرو پاڼه هره کرښه پخپله ساتي؛ د پلټنې یوه کرښه يې د وتلو پر
    /// مهال لیکل کېږي ([logMarks])، نه د هرې نمرې لپاره.
    bool audit = true,
  }) async {
    final subject = await (db.select(
      db.examSubjects,
    )..where((e) => e.id.equals(examSubjectId))).getSingle();

    var written = 0;
    await db.transaction(() async {
      for (final e in byStudent.entries) {
        final v = e.value;
        if (v.obtained == null && !v.isAbsent) {
          written +=
              await (db.delete(db.marks)
                    ..where((m) => m.examSubjectId.equals(examSubjectId))
                    ..where((m) => m.studentId.equals(e.key)))
                  .go();
          continue;
        }
        // **د بشپړې نمرې تر پورته نه منل کېږي.** یوه اضافي صفر
        // («۹۵۰» د «۹۵» پر ځای) به ټول اوسط خراب کړ او څوک به يې
        // نه پېژانده.
        final clamped = v.obtained
            ?.clamp(0, subject.fullMark.toDouble())
            .toDouble();

        await db
            .into(db.marks)
            .insert(
              MarksCompanion.insert(
                examSubjectId: examSubjectId,
                studentId: e.key,
                obtained: Value(v.isAbsent ? null : clamped),
                isAbsent: Value(v.isAbsent),
                enteredByUserId: Value(byUserId),
                enteredAt: Value(appNow()),
              ),
              onConflict: DoUpdate(
                (_) => MarksCompanion(
                  obtained: Value(v.isAbsent ? null : clamped),
                  isAbsent: Value(v.isAbsent),
                  enteredByUserId: Value(byUserId),
                  enteredAt: Value(appNow()),
                ),
                target: [db.marks.examSubjectId, db.marks.studentId],
              ),
            );
        written++;
      }

      if (audit) await logMarks(examSubjectId, written, byUserId);
    });

    return written;
  }

  Future<void> logMarks(int examSubjectId, int count, int byUserId) async {
    if (count == 0) return;
    await db
        .into(db.auditLogs)
        .insert(
          AuditLogsCompanion.insert(
            action: 'update',
            entity: 'marks',
            entityId: Value(examSubjectId),
            userId: Value(byUserId),
            changesJson: Value('{"count":$count}'),
          ),
        );
  }

  // ═════════════════════════════════════════════════════════
  //  د پایلو انجن — یو ځای، ټولې پوښتنې
  // ═════════════════════════════════════════════════════════

  /// **د پایلو جدول** — یوه ازموینه، یا څو سره یوځای.
  ///
  /// یوازې څلورنیم‌میاشتنۍ ← `[mid]`؛ د کال نمره ← `[mid, annual]`؛ یوازې د
  /// یوې میاشتې ← `[monthly]`. ټولګی، مضمون او نور شرطونه په [filter] کې.
  ///
  /// **په راټوله کې** د هرې ازموینې نمره د هغې ونډې ته راوړل کېږي
  /// (`weight_percent`): که کلنۍ له ۱۰۰ لیکل شوې وي خو ونډه يې ۶۰ وي،
  /// ۸۰ به ۴۸ شي. که له ۶۰ لیکل شوې وي، هماغسې پاتې کېږي.
  ///
  /// **درجه تل مخکې له فلټره ټاکل کېږي** — که وروسته وای، د «احمد» په
  /// لټولو سره به هر احمد «لومړی» شوی و.
  Future<ExamBoard> board(
    List<int> examIds, {
    ResultFilter filter = const ResultFilter(),
  }) async {
    final rules = await scheme();
    if (examIds.isEmpty) return ExamBoard(scheme: rules);
    final ids = examIds.toSet().join(',');
    final exams =
        await (db.select(db.exams)
              ..where((e) => e.id.isIn(examIds))
              ..orderBy([
                (e) => OrderingTerm.asc(e.startsOn),
                (e) => OrderingTerm.asc(e.id),
              ]))
            .get();
    final slot = {for (var i = 0; i < exams.length; i++) exams[i].id: i};

    final where = <String>[rosterSql('en'), 's.deleted_at IS NULL'];
    final args = <Variable<Object>>[];
    void eq(String col, int? v) {
      if (v == null) return;
      where.add('$col = ?');
      args.add(Variable<int>(v));
    }

    eq('sec.grade_id', filter.gradeId);
    eq('sec.id', filter.sectionId);
    eq('es.subject_id', filter.subjectId);

    final rows = await db
        .customSelect(
          '''
SELECT s.*, en.roll_no AS roll_no, sec.id AS sec_id, sec.grade_id AS grade_id,
       $sectionLabelSql AS class_name,
       es.id AS es_id, es.exam_id AS exam_id, es.subject_id AS subject_id,
       $subjectTitleSql AS subject_name,
       es.full_mark AS full_mark, es.pass_mark AS pass_mark,
       m.obtained AS obtained, m.is_absent AS is_absent
FROM exam_subjects es
JOIN exams x ON x.id = es.exam_id
JOIN sections sec ON sec.grade_id = es.grade_id
JOIN grades g ON g.id = sec.grade_id
JOIN enrollments en ON en.section_id = sec.id
  AND en.academic_year_id = x.academic_year_id
JOIN students s ON s.id = en.student_id
JOIN subjects sub ON sub.id = es.subject_id
LEFT JOIN marks m ON m.exam_subject_id = es.id AND m.student_id = s.id
WHERE es.exam_id IN ($ids) AND ${where.join(' AND ')}
ORDER BY g.sort_order, g.level, sec.name, en.roll_no, s.id,
         x.starts_on, x.id, es.sort_order, es.id
''',
          variables: args,
          readsFrom: {
            db.enrollments,
            db.students,
            db.sections,
            db.grades,
            db.exams,
            db.examSubjects,
            db.subjects,
            db.marks,
          },
        )
        .get();

    // د SQL کرښې یو شاګرد څو ځله راوړي — د هر مضمون لپاره یوه.
    final byStudent = <int, List<QueryRow>>{};
    for (final r in rows) {
      byStudent.putIfAbsent(r.read<int>('id'), () => []).add(r);
    }

    final combined = exams.length > 1;
    final drafts = <ResultRow>[];
    for (final group in byStudent.values) {
      final first = group.first;
      final student = db.students.map(first.data);

      final bySubject = <int, List<SubjectResult?>>{};
      for (final r in group) {
        final parts = bySubject.putIfAbsent(
          r.read<int>('subject_id'),
          () => List.filled(exams.length, null),
        );
        final at = slot[r.read<int>('exam_id')]!;
        final full = r.read<int>('full_mark');
        final pass = r.read<int>('pass_mark');
        final weight = exams[at].weightPercent;
        // ونډه نه لري (میاشتنۍ) ← خپله بشپړه نمره يې.
        final share = combined && weight > 0 && full > 0 ? weight : full;
        final k = full == 0 ? 1.0 : share / full;
        final mark = (r.data['obtained'] as num?)?.toDouble();
        parts[at] = SubjectResult(
          subjectId: r.read<int>('subject_id'),
          examSubjectId: r.read<int>('es_id'),
          subjectName: r.read<String>('subject_name'),
          fullMark: share,
          passMark: (pass * k).round(),
          obtained: mark == null ? null : mark * k,
          isAbsent: (r.data['is_absent'] as int? ?? 0) == 1,
        );
      }

      final subs = [
        for (final p in bySubject.values) combined ? _merge(p) : p.first!,
      ];
      final row = ResultRow(
        student: student,
        gradeId: first.read<int>('grade_id'),
        sectionId: first.read<int>('sec_id'),
        className: first.read<String>('class_name'),
        rollNo: first.data['roll_no'] as int?,
        subjects: subs,
        obtained: subs.fold(0, (a, x) => a + (x.obtained ?? 0)),
        full: subs.fold(0, (a, x) => a + x.fullMark),
        rank: 0,
      );
      // تعلیق شوی شاګرد ازموینه نه ورکوي — مګر دا چې نمره يې لا شته.
      if (student.status == 'suspended' && !row.hasMarks) continue;
      drafts.add(row);
    }

    final all = rankRows(drafts);
    return ExamBoard(
      exams: exams,
      scheme: rules,
      all: all,
      rows: applyFilter(all, filter, rules),
    );
  }

  /// د یوه مضمون برخې سره یوځای — «۳۲ + ۴۶ = ۷۸ له ۱۰۰».
  static SubjectResult _merge(List<SubjectResult?> parts) {
    final have = [for (final p in parts) ?p];
    final entered = have.where((p) => p.isEntered);
    final marks = have.where((p) => p.obtained != null);
    return SubjectResult(
      subjectId: have.first.subjectId,
      subjectName: have.first.subjectName,
      fullMark: have.fold(0, (a, p) => a + p.fullMark),
      passMark: have.fold(0, (a, p) => a + p.passMark),
      obtained: marks.isEmpty
          ? null
          : marks.fold(0.0, (a, p) => a! + p.obtained!),
      // یوازې هغه وخت چې په ټولو برخو کې غیرحاضر وي؛ که نه، د پاتې
      // ازموینې نمره حساب ده.
      isAbsent: entered.isNotEmpty && entered.every((p) => p.isAbsent),
      parts: parts,
    );
  }

  /// د یوه مضمون لپاره هماغه کرښه — د مضمون د لنډیز لپاره.
  static ResultRow single(ResultRow r, SubjectResult s) => ResultRow(
    student: r.student,
    gradeId: r.gradeId,
    sectionId: r.sectionId,
    className: r.className,
    rollNo: r.rollNo,
    subjects: [s],
    obtained: s.obtained ?? 0,
    full: s.fullMark,
    rank: 0,
  );

  /// **درجه‌بندي.** مساوي نمره = مساوي درجه، او راتلونکی يې پرېږدي: دوه
  /// دویم کسان، بیا څلورم. سلنه پرتله کېږي، نه خامه مجموعه — یو ټولګی
  /// شپږ مضامین لري او بل اته.
  static List<ResultRow> rankRows(List<ResultRow> rows) {
    final marked = [
      for (final r in rows)
        if (r.hasMarks) r,
    ]..sort((a, b) => b.percentOfAll.compareTo(a.percentOfAll));
    final rankOf = <int, int>{};
    var rank = 0;
    double? last;
    for (var i = 0; i < marked.length; i++) {
      final v = marked[i].percentOfAll;
      if (last == null || (v - last).abs() > 1e-9) {
        rank = i + 1;
        last = v;
      }
      rankOf[marked[i].student.id] = rank;
    }
    return [
      for (final r in rows) r.ranked(rankOf[r.student.id] ?? 0, rows.length),
    ];
  }

  /// د فلټر پلي کول — د پایلې، نمرې او نوم شرطونه **له راټولولو وروسته**،
  /// ځکه چې «ناکام» د ټولو مضامینو له مخې ټاکل کېږي.
  static List<ResultRow> applyFilter(
    List<ResultRow> all,
    ResultFilter f,
    ExamScheme scheme,
  ) {
    final q = f.query;
    final out = [
      for (final r in all)
        if (_matches(r, f.outcome, scheme) &&
            _markOk(r, f) &&
            _named(r.student, q))
          r,
    ];
    switch (f.sort) {
      case 'name':
        out.sort((a, b) => a.fullName.compareTo(b.fullName));
      case 'roll':
        out.sort((a, b) => (a.rollNo ?? 9999).compareTo(b.rollNo ?? 9999));
      default:
        // بې نمرو شاګردان (درجه ۰) په پای کې، نه په سر کې.
        out.sort((a, b) => _byRank(a.rank).compareTo(_byRank(b.rank)));
    }
    return out;
  }

  static bool _markOk(ResultRow r, ResultFilter f) {
    final t = f.mark;
    if (t == null) return true;
    // نه‌لیکل شوې نمره صفر نه ده — «۲۰ او ټیټ» يې نه نیسي.
    if (!r.subjects.any((s) => s.obtained != null)) return false;
    return t.matches(
      f.subjectId != null
          ? r.obtained
          : double.parse(r.percent.toStringAsFixed(1)),
    );
  }

  static bool _matches(ResultRow r, String outcome, ExamScheme scheme) =>
      switch (outcome) {
        'passed' => r.outcome == ExamOutcome.passed,
        'failed' => r.outcome == ExamOutcome.failed,
        'top' => r.isTop(scheme),
        'first3' => r.rank > 0 && r.rank <= 3 && r.obtained > 0,
        'absent' => r.anyAbsent,
        'pending' =>
          r.outcome == ExamOutcome.none || r.outcome == ExamOutcome.partial,
        _ => true,
      };

  static bool _named(Student s, String q) => textHit(
    '${s.firstName} ${s.lastName ?? ''} ${s.fatherName} ${s.admissionNo}',
    q,
  );

  /// د یوې ازموینې پایلې — لنډه لار.
  Future<List<ResultRow>> results({
    required int examId,
    ResultFilter filter = const ResultFilter(),
  }) async => (await board([examId], filter: filter)).rows;

  /// د یوه بخش بشپړه نتیجه، د درجې له مخې ترتیب شوې.
  Future<List<StudentResult>> sectionResults({
    required int examId,
    required int sectionId,
  }) => results(
    examId: examId,
    filter: ResultFilter(sectionId: sectionId),
  );

  /// د یوه شاګرد کارنامه.
  Future<StudentResult?> studentResult({
    required int examId,
    required int studentId,
  }) async {
    // د ازموینې د کال ټولګی — نه د نن. شاګرد چې سږ یو ټولګی پورته شوی،
    // د پروسږکال کارنامه يې لا هم د پروسږکال ټولګي ده.
    final exam = await byId(examId);
    if (exam == null) return null;
    final enrollment =
        await (db.select(db.enrollments)
              ..where((e) => e.studentId.equals(studentId))
              ..where((e) => e.academicYearId.equals(exam.academicYearId))
              ..orderBy([
                (e) => OrderingTerm.desc(e.isActive),
                (e) => OrderingTerm.desc(e.id),
              ])
              ..limit(1))
            .getSingleOrNull();
    if (enrollment == null) return null;

    final all = await sectionResults(
      examId: examId,
      sectionId: enrollment.sectionId,
    );
    return all.where((r) => r.student.id == studentId).firstOrNull;
  }

  /// د څو شاګردانو کارنامې — په هماغه ترتیب چې غوښتل شوې.
  ///
  /// څو ازموینې ← د کال کارنامه (د هرې ازموینې ستنه، بیا مجموعه).
  ///
  /// مقام د **ټولګي دننه** دی، نه د هغه لیست چې پر پرده فلټر شوی: که
  /// مدیر یوازې یو شاګرد ولټوي او کارنامه يې چاپ کړي، «۱ له ۱» به درواغ وي.
  Future<List<ReportCard>> reportCards({
    required List<int> examIds,
    required List<int> studentIds,
  }) async {
    if (studentIds.isEmpty || examIds.isEmpty) return const [];
    final whole = await board(examIds);
    final groups = <int, List<ResultRow>>{};
    for (final r in whole.all) {
      groups.putIfAbsent(r.sectionId, () => []).add(r);
    }
    final results = {
      for (final g in groups.values)
        for (final r in rankRows(g)) r.student.id: r,
    };

    // حاضري د کال له پیله د **وروستۍ** ازموینې تر پایه.
    final ids = studentIds.join(',');
    final last = whole.exams.last;
    final counts = <int, Map<String, int>>{};
    for (final r
        in await db
            .customSelect(
              'SELECT a.student_id AS st, a.status AS s, COUNT(*) AS c '
              'FROM attendances a JOIN exams e ON e.id = ? '
              'JOIN academic_years y ON y.id = e.academic_year_id '
              'WHERE a.session_id = 0 AND a.student_id IN ($ids) '
              'AND a.date >= y.starts_on AND a.date <= e.ends_on '
              'GROUP BY a.student_id, a.status',
              variables: [Variable<int>(last.id)],
              readsFrom: {db.attendances, db.exams, db.academicYears},
            )
            .get()) {
      (counts[r.read<int>('st')] ??= {})[r.read<String>('s')] = r.read<int>(
        'c',
      );
    }

    return [
      for (final id in studentIds)
        if (results[id] case final StudentResult r)
          ReportCard(
            result: r,
            className: r.className,
            exams: whole.exams,
            // ناوخته هم راغلی دی — حاضر شمېرل کېږي.
            present: (counts[id]?['present'] ?? 0) + (counts[id]?['late'] ?? 0),
            absent: counts[id]?['absent'] ?? 0,
            leave: counts[id]?['leave'] ?? 0,
          ),
    ];
  }

  /// د یوه شاګرد ټولې **خپرې شوې** پایلې — د والدینو اپ يې راښکي.
  ///
  /// **ولې یوازې خپرې شوې؟** ځکه چې یوه نیمګړې لیکل شوې نمره د کور
  /// خوا ته د اندېښنې لامل کېږي. مدیر پرېکړه کوي چې کله يې وګوري.
  ///
  /// د ادارې پروفایل (`onlyPublished: false`) ټولې ښیي.
  Future<List<({Exam exam, StudentResult result})>> publishedResultsFor(
    int studentId, {
    bool onlyPublished = true,
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT DISTINCT e.id AS exam_id
FROM exams e
JOIN exam_subjects es ON es.exam_id = e.id
JOIN marks m ON m.exam_subject_id = es.id AND m.student_id = ?
WHERE e.deleted_at IS NULL ${onlyPublished ? 'AND e.is_published = 1' : ''}
ORDER BY e.starts_on DESC
''',
          variables: [Variable<int>(studentId)],
          readsFrom: {db.exams, db.examSubjects, db.marks},
        )
        .get();

    final out = <({Exam exam, StudentResult result})>[];
    for (final r in rows) {
      final examId = r.read<int>('exam_id');
      final result = await studentResult(examId: examId, studentId: studentId);
      final exam = result == null ? null : await byId(examId);
      if (exam != null) out.add((exam: exam, result: result!));
    }
    return out;
  }

  // ═════════════════════════════════════════════════════════
  //  د ازموینې اداره
  // ═════════════════════════════════════════════════════════

  /// د یوه ټولګي/مضمون د `exam_subjects` کرښه — د نمرو د ثبت لپاره.
  Future<ExamSubject?> examSubjectFor({
    required int examId,
    required int sectionId,
    required int subjectId,
  }) async {
    final sec = await (db.select(
      db.sections,
    )..where((s) => s.id.equals(sectionId))).getSingleOrNull();
    if (sec == null) return null;
    return (db.select(db.examSubjects)
          ..where((e) => e.examId.equals(examId))
          ..where((e) => e.gradeId.equals(sec.gradeId))
          ..where((e) => e.subjectId.equals(subjectId))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<Exam?> byId(int id) =>
      (db.select(db.exams)..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<void> update({
    required int id,
    String? name,
    String? examType,
    int? term,
    int? weightPercent,
    DateTime? startsOn,
    DateTime? endsOn,
  }) {
    return (db.update(db.exams)..where((e) => e.id.equals(id))).write(
      ExamsCompanion(
        name: name == null ? const Value.absent() : Value(name),
        examType: examType == null ? const Value.absent() : Value(examType),
        term: term == null ? const Value.absent() : Value(term),
        weightPercent: weightPercent == null
            ? const Value.absent()
            : Value(weightPercent),
        startsOn: startsOn == null ? const Value.absent() : Value(startsOn),
        endsOn: endsOn == null ? const Value.absent() : Value(endsOn),
      ),
    );
  }

  /// **ازموینه چې نمرې ولري، نه ړنګېږي.**
  ///
  /// که ړنګه شوې وای، د یوې غلطې کېکاږنې سره به د سلګونو شاګردانو
  /// نمرې له منځه تللې وې — او هېڅ بېرته راګرځېدل يې نه و. نو
  /// مخکې شمېر کتل کېږي؛ پرته له نمرو خو ړنګېږي.
  Future<String?> remove(int examId) async {
    final row = await db
        .customSelect(
          '''
SELECT COUNT(*) AS c FROM marks
WHERE exam_subject_id IN (SELECT id FROM exam_subjects WHERE exam_id = ?)
''',
          variables: [Variable<int>(examId)],
          readsFrom: {db.marks, db.examSubjects},
        )
        .getSingle();

    if (row.read<int>('c') > 0) {
      return tr(
        'دې ازموینې کې نمرې ثبت شوې — ړنګېدی نه شي. پر ځای يې نوم او نېټې بدلولی شئ.',
      );
    }

    await db.transaction(() async {
      await (db.delete(
        db.examSubjects,
      )..where((e) => e.examId.equals(examId))).go();
      await (db.delete(db.exams)..where((e) => e.id.equals(examId))).go();
    });
    return null;
  }

  /// د یوې ازموینې مضامین له سره ټاکي — زاړه چې نمرې نه لري، ځي.
  ///
  /// بشپړه نمره د ټولې ازموینې لپاره یوه ده. که نمرې لا لیکل شوې وي،
  /// نوې بشپړه نمره د لوړې لیکل شوې نمرې تر لاندې نه شي کېدی.
  ///
  /// بېرته راګرځي: د تېروتنې پیغام، یا `null`. هېڅ شی نیم نه پاتې کېږي.
  Future<String?> setSubjects({
    required int examId,
    required Map<int, List<int>> subjectsByGrade,
    int fullMark = 100,
    int passMark = 40,
  }) async {
    final existing = await (db.select(
      db.examSubjects,
    )..where((e) => e.examId.equals(examId))).get();
    final wanted = <String>{
      for (final e in subjectsByGrade.entries)
        for (final s in e.value) '${e.key}:$s',
    };
    final stats = {
      for (final r
          in await db
              .customSelect(
                'SELECT m.exam_subject_id AS es, MAX(m.obtained) AS top '
                'FROM marks m JOIN exam_subjects es ON es.id = m.exam_subject_id '
                'WHERE es.exam_id = ? GROUP BY m.exam_subject_id',
                variables: [Variable<int>(examId)],
                readsFrom: {db.marks, db.examSubjects},
              )
              .get())
        r.read<int>('es'): (r.data['top'] as num?)?.toDouble() ?? 0,
    };

    final drop = [
      for (final e in existing)
        if (!wanted.contains('${e.gradeId}:${e.subjectId}')) e,
    ];
    if (drop.any((e) => stats.containsKey(e.id))) {
      return tr('یو مضمون چې نمرې لري، له ازموینې نه ایستل کېږي.');
    }
    final highest = stats.values.fold(0.0, (a, b) => a > b ? a : b);
    if (highest > fullMark) {
      return tr('یو شاګرد {0} نمرې اخیستې — بشپړه نمره له دې کمه نه شي کېدی.', [
        Numerals.local(_plain(highest)),
      ]);
    }

    await db.transaction(() async {
      for (final e in drop) {
        await (db.delete(
          db.examSubjects,
        )..where((x) => x.id.equals(e.id))).go();
      }
      for (final entry in subjectsByGrade.entries) {
        await addSubjects(
          examId: examId,
          gradeId: entry.key,
          subjectIds: entry.value,
          fullMark: fullMark,
          passMark: passMark,
        );
      }
      await _setMarksRange(examId, fullMark, passMark);
    });
    return null;
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : '$v';
}
