import 'package:drift/drift.dart';

import '../../core/data/madrasa_curriculum.dart';
import '../db/database.dart';
import '../../core/l10n/tr.dart';

/// `'4,5'` → `{4, 5}` — د ډارټ د `weekday` شمېرې (۱ = دوشنبه … ۷ = یکشنبه).
Set<int> weekendSet(String? days) => {
  for (final e in (days ?? '4,5').split(',')) ?int.tryParse(e.trim()),
};

/// یو بخش له خپل ټولګي سره — د غوره کولو لیستونو لپاره.
class SectionOption {
  final int sectionId;
  final int gradeId;
  final String gradeName;
  final int level;
  final String sectionName;
  final int capacity;
  final int enrolledCount;

  /// د دې جز سرپرست استاد — اختیاري.
  final int? headTeacherId;

  const SectionOption({
    required this.sectionId,
    required this.gradeId,
    required this.gradeName,
    required this.level,
    required this.sectionName,
    required this.capacity,
    required this.enrolledCount,
    this.headTeacherId,
  });

  /// **یوه درجه چې اجزا نه لري، خپل نوم لري — بس.**
  ///
  /// مدرسه «درجه اولی — الف» نه لري؛ یوازې «درجه اولی» لري. کله چې
  /// شمېر ډېر شي او مدیر يې په اجزاوو ووېشي، بیا نوم ورسره ملګری
  /// کېږي. نو یو تش نوم دلته «هېڅ جز نشته» معنا لري، نه یوه ورکه
  /// ډیټا.
  String get label => sectionLabel(gradeName, sectionName);

  /// یو لنډ نوم چې د نښې دننه ځای ونیسي — بې‌نومه جز «ټول» شي.
  String get partLabel => sectionName.trim().isEmpty ? tr('ټوله') : sectionName;

  /// ایا دا درجه/ټولګی په اجزاوو وېشل شوی دی؟
  bool get isWhole => sectionName.trim().isEmpty;
  bool get isFull => enrolledCount >= capacity;
  int get freeSeats => capacity - enrolledCount;
}

/// یو ټولګی/درجه له خپلو بخشونو سره — د ټولګیو د پاڼې لپاره.
class GradeWithSections {
  final Grade grade;
  final List<SectionOption> sections;
  const GradeWithSections(this.grade, this.sections);

  int get capacity => sections.fold(0, (a, b) => a + b.capacity);
  int get enrolled => sections.fold(0, (a, b) => a + b.enrolledCount);
  double get fillPercent => capacity == 0 ? 0 : (enrolled / capacity) * 100;
}

/// د مکتب د ټولګیو نومونه، له لومړي تر دوولسم.
List<String> get schoolGradeNames => [
  tr('لومړی'),
  tr('دویم'),
  tr('دریم'),
  tr('څلورم'),
  tr('پنځم'),
  tr('شپږم'),
  tr('اووم'),
  tr('اتم'),
  tr('نهم'),
  tr('لسم'),
  tr('یوولسم'),
  tr('دوولسم'),
];

/// د ټولګیو، بخشونو او د زده‌کړې کلونو ذخیره.
class AcademicRepository {
  final AppDatabase db;
  AcademicRepository(this.db);

  Future<School?> school() => db.select(db.schools).getSingleOrNull();

  /// ایا دا مدرسه ده؟ — د نصاب، د جدول بڼې او د ظرفیت پرېکړې پرې دي.
  Future<bool> isMadrasa() async {
    final s = await school();
    return s != null && (s.kind == 'madrasa' || s.kind == 'both');
  }

  Future<AcademicYear?> currentYear() {
    return (db.select(db.academicYears)
          ..where((y) => y.isCurrent.equals(true))
          ..limit(1))
        .getSingleOrNull();
  }

  /// د بخشونو لیست له ډک‌والي سره — چې ویزارډ وښيي «۳۲ له ۴۰ څخه».
  Future<List<SectionOption>> sections({int? academicYearId}) async {
    final year = academicYearId ?? (await currentYear())?.id;
    if (year == null) return const [];

    final rows = await db
        .customSelect(
          '''
SELECT
  sec.id            AS section_id,
  sec.name          AS section_name,
  sec.capacity      AS capacity,
  sec.head_teacher_id AS head_teacher_id,
  g.id              AS grade_id,
  g.name            AS grade_name,
  g.level           AS level,
  (SELECT COUNT(*) FROM enrollments e
     WHERE e.section_id = sec.id AND e.is_active = 1) AS enrolled
FROM sections sec
JOIN grades g ON g.id = sec.grade_id
WHERE sec.academic_year_id = ?
ORDER BY g.level, sec.name
''',
          variables: [Variable<int>(year)],
          readsFrom: {db.sections, db.grades, db.enrollments},
        )
        .get();

    return rows
        .map(
          (r) => SectionOption(
            sectionId: r.read<int>('section_id'),
            gradeId: r.read<int>('grade_id'),
            gradeName: r.read<String>('grade_name'),
            level: r.read<int>('level'),
            sectionName: r.read<String>('section_name'),
            capacity: r.read<int>('capacity'),
            enrolledCount: r.read<int>('enrolled'),
            headTeacherId: r.data['head_teacher_id'] as int?,
          ),
        )
        .toList();
  }

  /// راتلونکی د حاضرۍ نمبر (roll no) په یوه بخش کې.
  Future<int> nextRollNo(int sectionId) async {
    final row = await db
        .customSelect(
          'SELECT MAX(roll_no) AS m FROM enrollments '
          'WHERE section_id = ? AND is_active = 1',
          variables: [Variable<int>(sectionId)],
          readsFrom: {db.enrollments},
        )
        .getSingle();
    return (row.data['m'] as int? ?? 0) + 1;
  }

  /// د لومړي ران لپاره تلواله جوړښت — یو کال، ټولګي او بخشونه.
  ///
  /// پرته له دې، نوی ښوونځی به د داخلې پاڼه پرانیزي او هېڅ ټولګی به
  /// ونه ویني. دا د تنظیماتو له پاڼې څخه بدلېدی شي.
  Future<void> seedDefaults({
    required String yearLabel,
    required DateTime startsOn,
    required DateTime endsOn,
    int fromLevel = 1,
    int toLevel = 12,
    List<String>? sectionNames,

    /// که مدرسه وي، د ټولګیو پر ځای درجې جوړېږي — او د هرې درجې
    /// خپل کتابونه. دا هغه توپیر دی چې د پوهنې وزارت نصاب ټاکي.
    bool madrasa = false,
    int? capacity,
  }) async {
    final existing = await db.select(db.academicYears).get();
    if (existing.isNotEmpty) return;

    if (madrasa) {
      // **مدرسه د «الف/ب» ویش نه اخلي.** هغه دوه نومه د مکتب دي؛
      // دلته هره درجه یوه ده، او که مدیر ورته اجزا وغواړي، په لاس
      // يې جوړوي.
      return seedMadrasaStructure(
        yearLabel: yearLabel,
        startsOn: startsOn,
        endsOn: endsOn,
        capacity: capacity ?? madrasaDefaultCapacity,
      );
    }

    await db.transaction(() async {
      final yearId = await db
          .into(db.academicYears)
          .insert(
            AcademicYearsCompanion.insert(
              label: yearLabel,
              startsOn: startsOn,
              endsOn: endsOn,
              isCurrent: const Value(true),
            ),
          );

      final names = schoolGradeNames;

      for (var level = fromLevel; level <= toLevel; level++) {
        final gradeId = await db
            .into(db.grades)
            .insert(
              GradesCompanion.insert(
                name: level <= names.length ? names[level - 1] : '$level',
                level: level,
                sortOrder: Value(level),
              ),
            );
        for (final s in sectionNames ?? [tr('الف'), tr('ب')]) {
          await db
              .into(db.sections)
              .insert(
                SectionsCompanion.insert(
                  gradeId: gradeId,
                  academicYearId: yearId,
                  name: s,
                  capacity: Value(capacity ?? 40),
                ),
              );
        }
      }
    });
  }

  /// **د مدرسې تلواله ظرفیت له مکتب څخه لوړ دی.**
  ///
  /// یو صنف په مکتب کې ۴۰ کسه دی؛ یوه درجه په مدرسه کې ډېره وخت
  /// له شپېتو ډېره وي. که ۴۰ پاتې وای، هره درجه به د لومړۍ ورځې
  /// «ډکه» ښکارېده او مدیر به يې هره یوه په لاس لوړوله.
  static const int madrasaDefaultCapacity = 80;

  /// د مدرسې بشپړ جوړښت — درې‌ولس درجې، د هرې یوې مضامین او کتابونه.
  Future<void> seedMadrasaStructure({
    required String yearLabel,
    required DateTime startsOn,
    required DateTime endsOn,

    /// **تلواله: یو بې‌نومه جز** — یعنې «ټوله درجه».
    ///
    /// مخکې «الف» جوړېده او هره درجه به «درجه اولی — الف» ښکارېده،
    /// که څه هم دویم جز يې هېڅکله نه و. یو نوم چې یوازې یو غړی
    /// لري، نوم نه دی — شور دی.
    List<String> sectionNames = const [''],
    int capacity = madrasaDefaultCapacity,
  }) async {
    await db.transaction(() async {
      var yearId = (await currentYear())?.id;
      yearId ??= await db
          .into(db.academicYears)
          .insert(
            AcademicYearsCompanion.insert(
              label: yearLabel,
              startsOn: startsOn,
              endsOn: endsOn,
              isCurrent: const Value(true),
            ),
          );

      final existingGrades = {
        for (final g in await db.select(db.grades).get())
          sourceOf(g.name): g.id,
      };

      for (final lvl in madrasaCurriculum) {
        var gradeId = existingGrades[lvl.name];
        gradeId ??= await db
            .into(db.grades)
            .insert(
              GradesCompanion.insert(
                name: tr(lvl.name),
                level: lvl.level,
                sortOrder: Value(lvl.level),
              ),
            );

        // یوه درجه معمولاً یو بخش لري — مدرسه «الف/ب» نه ویشي مګر
        // چې شمېر ډېر شي. نو یوازې یو جوړېږي، پاتې يې مدیر زیاتوي.
        final hasSection =
            await (db.select(db.sections)
                  ..where((s) => s.gradeId.equals(gradeId!))
                  ..where((s) => s.academicYearId.equals(yearId!))
                  ..limit(1))
                .getSingleOrNull() !=
            null;
        if (!hasSection) {
          for (final s in sectionNames) {
            await db
                .into(db.sections)
                .insert(
                  SectionsCompanion.insert(
                    gradeId: gradeId,
                    academicYearId: yearId,
                    name: s,
                    capacity: Value(capacity),
                  ),
                );
          }
        }

        var order = 0;
        for (final sub in lvl.subjects) {
          final already =
              await (db.select(db.subjects)
                    ..where((t) => t.gradeId.equals(gradeId!))
                    ..where((t) => t.name.equals(tr(sub.name)))
                    ..limit(1))
                  .getSingleOrNull();
          if (already != null) continue;

          await db
              .into(db.subjects)
              .insert(
                SubjectsCompanion.insert(
                  name: tr(sub.name),
                  gradeId: Value(gradeId),
                  book: Value(tr(sub.book)),
                  // **د مدرسې ټول فنون دیني ګڼل کېږي مګر څو یو.**
                  // حساب، خط او انګلیسي عصري دي؛ پاتې ټول دیني.
                  isReligious: Value(!_worldlyFans.contains(sub.name)),
                  difficulty: Value(difficultyOfFan(sub.name)),
                  sortOrder: Value(order++),
                ),
              );
        }
      }

      await db
          .update(db.schools)
          .write(
            SchoolsCompanion(
              timetableMode: const Value('daily'),
              classesView: const Value('grid'),
              defaultCapacity: Value(capacity),
            ),
          );
    });
  }

  /// **د فن سختوالی — یو معقول وړاندیز، نه یو حکم.**
  ///
  /// **دا ولې پکار ده؟** ځکه چې «ځیرک ترتیب» سخت کتابونه سهار
  /// ږدي — او که هر کتاب «منځنی» وي، هغه ټول ترتیب بې‌معنا دی.
  /// یو تش ارزښت دلته «نه پوهېږم» معنا نه لري؛ «ټول یو شان» معنا
  /// لري، چې غلطه ده.
  ///
  /// مدیر يې د هر کتاب لپاره سموي — دا یوازې د پیل ټکی دی.
  static const _hardFans = {
    'فقه',
    'اصول فقه',
    'حدیث',
    'اصول حدیث',
    'منطق',
    'فلسفه',
    'بلاغت',
    'معاني',
    'تفسیر',
    'اصول تفسیر',
    'فرائض',
    'کلام',
    'عقائد',
  };

  static const _easyFans = {
    'خط',
    'حساب',
    'ریاضي',
    'انګلیسي',
    'کمپیوټر',
    'ورزش',
    'رسم',
    'جغرافیه',
    'ادب فارسي',
    'پښتو',
    'دري',
    'املا',
  };

  static String difficultyOfFan(String name) {
    final fan = sourceOf(name);
    if (_hardFans.contains(fan)) return 'hard';
    if (_easyFans.contains(fan)) return 'easy';
    return 'medium';
  }

  static const _worldlyFans = {
    'حساب',
    'ریاضي',
    'خط',
    'انګلیسي',
    'کمپیوټر',
    'ساینس',
    'جغرافیه',
  };

  // ── ټولګي او بخشونه ─────────────────────────────────────

  Future<List<Grade>> grades() =>
      (db.select(db.grades)..orderBy([
            (g) => OrderingTerm.asc(g.sortOrder),
            (g) => OrderingTerm.asc(g.level),
          ]))
          .get();

  /// ټولګي له بخشونو سره — د پاڼې د دواړو بڼو (کتار او ګریډ) لپاره.
  Future<List<GradeWithSections>> gradesWithSections({
    int? academicYearId,
  }) async {
    final all = await sections(academicYearId: academicYearId);
    final byGrade = <int, List<SectionOption>>{};
    for (final s in all) {
      (byGrade[s.gradeId] ??= []).add(s);
    }
    final list = await grades();
    return [
      for (final g in list) GradeWithSections(g, byGrade[g.id] ?? const []),
    ];
  }

  Future<int> addGrade({required String name, int? level}) async {
    final existing = await grades();
    final nextLevel =
        level ??
        (existing.isEmpty
            ? 1
            : existing.map((g) => g.level).reduce((a, b) => a > b ? a : b) + 1);
    return db
        .into(db.grades)
        .insert(
          GradesCompanion.insert(
            name: name,
            level: nextLevel,
            sortOrder: Value(nextLevel),
          ),
        );
  }

  Future<void> renameGrade(int id, String name) => (db.update(
    db.grades,
  )..where((g) => g.id.equals(id))).write(GradesCompanion(name: Value(name)));

  /// یو ټولګی یوازې هغه وخت ړنګېږي چې تش وي.
  ///
  /// **ولې؟** ځکه چې د ټولګي ړنګول به د هغه د بخشونو، ثبتونو، نمرو
  /// او حاضرۍ تړاو مات کړ. یوه غلطه کېکاږنه به د یوه کال ډیټا
  /// له منځه وړه. نو مخکې له ړنګولو شمېر کتل کېږي.
  Future<String?> deleteGrade(int id) async {
    final secs = await (db.select(
      db.sections,
    )..where((s) => s.gradeId.equals(id))).get();

    for (final s in secs) {
      final n = await _enrolledCount(s.id);
      if (n > 0) {
        return tr('دې ټولګي کې لا شاګردان شته — لومړی يې بل ځای ته واړوه.');
      }
      final why = await _sectionHistory(s.id);
      if (why != null) return why;
    }
    if (await _count('exam_subjects', 'grade_id', id) > 0) {
      return tr(
        'دا ټولګی په ازموینو کې راغلی — نمرې يې باید پاتې شي، نو نه ړنګېږي.',
      );
    }
    if (await _count('fee_types', 'grade_id', id) > 0) {
      return tr('د دې ټولګي لپاره د فیس ډول ټاکل شوی — لومړی هغه لرې کړئ.');
    }
    if (await _count('attendance_sessions', 'grade_id', id) > 0) {
      return tr(
        'د حاضرۍ یوه ناسته په دې ټولګي پورې تړلې ده — لومړی هغه لرې کړئ.',
      );
    }

    await db.transaction(() async {
      for (final s in secs) {
        await _dropSection(s.id);
      }
      // کتابونه د ټولګي برخه دي — پرته له ټولګي بې‌ځایه پاتې کېږي.
      await db.customUpdate(
        'DELETE FROM timetable_entries WHERE subject_id IN '
        '(SELECT id FROM subjects WHERE grade_id = ?)',
        variables: [Variable<int>(id)],
        updates: {db.timetableEntries},
      );
      await (db.delete(db.subjects)..where((s) => s.gradeId.equals(id))).go();
      await (db.delete(db.grades)..where((g) => g.id.equals(id))).go();
    });
    return null;
  }

  /// ولې دا جز نه شي ړنګېدی — `null` = هېڅ تاریخچه نه لري.
  ///
  /// تش جز هم ښايي د تېر کال شاګردان ولري. پخوا يې ړنګول د ډیټابیس
  /// یوه خامه تېروتنه وه؛ اوس دلیل په ساده ژبه وايي.
  Future<String?> _sectionHistory(int id) async {
    if (await _count('enrollments', 'section_id', id) > 0 ||
        await _count('attendances', 'section_id', id) > 0) {
      return tr(
        'دلته پخواني شاګردان ثبت دي — تاریخچه يې باید پاتې شي، نو نه ړنګېږي.',
      );
    }
    if (await _count('attendance_sessions', 'section_id', id) > 0) {
      return tr('د حاضرۍ یوه ناسته ورپورې تړلې ده — لومړی هغه لرې کړئ.');
    }
    return null;
  }

  Future<int> _count(String table, String column, int id) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM $table WHERE $column = ?',
          variables: [Variable<int>(id)],
        )
        .getSingle();
    return row.read<int>('c');
  }

  Future<void> _dropSection(int id) async {
    await (db.delete(
      db.timetableEntries,
    )..where((t) => t.sectionId.equals(id))).go();
    await (db.delete(db.sections)..where((s) => s.id.equals(id))).go();
  }

  Future<int> _enrolledCount(int sectionId) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM enrollments '
          'WHERE section_id = ? AND is_active = 1',
          variables: [Variable<int>(sectionId)],
          readsFrom: {db.enrollments},
        )
        .getSingle();
    return row.read<int>('c');
  }

  Future<int> addSection({
    required int gradeId,
    required String name,
    int? capacity,
    String? room,
    int? headTeacherId,
  }) async {
    final year = await currentYear();
    if (year == null) throw StateError('د زده‌کړې کال نشته');
    final school = await this.school();

    // **لومړی جز چې زیاتېږي، بې‌نومه يې نوم اخلي.**
    //
    // یوه درجه چې تر اوسه یوه وه، اوس دوه کېږي — نو هغه بې‌نومه
    // «ټوله» باید «الف» شي. که نه، لیست به «درجه اولی» او «درجه
    // اولی — ب» ښودل، چې لومړی يې څه دی معلوم نه و.
    //
    // **دا قاعده دلته ده، نه په پاڼه کې**، ځکه چې هر هغه لار چې
    // جز زیاتوي — پاڼه، ویزارډ، یا یو راتلونکی import — همدې
    // پایلې ته اړتیا لري.
    if (name.trim().isNotEmpty) {
      final whole =
          await (db.select(db.sections)
                ..where((x) => x.gradeId.equals(gradeId))
                ..where((x) => x.academicYearId.equals(year.id))
                ..where((x) => x.name.equals(''))
                ..limit(1))
              .getSingleOrNull();
      if (whole != null) {
        await (db.update(db.sections)..where((x) => x.id.equals(whole.id)))
            .write(SectionsCompanion(name: Value(tr('الف'))));
      }
    }

    return db
        .into(db.sections)
        .insert(
          SectionsCompanion.insert(
            gradeId: gradeId,
            academicYearId: year.id,
            name: name,
            capacity: Value(capacity ?? school?.defaultCapacity ?? 40),
            room: Value(room),
            headTeacherId: Value(headTeacherId),
          ),
        );
  }

  Future<void> updateSection({
    required int id,
    String? name,
    int? capacity,
    String? room,
    int? headTeacherId,
    bool clearHeadTeacher = false,
  }) {
    return (db.update(db.sections)..where((s) => s.id.equals(id))).write(
      SectionsCompanion(
        name: name == null ? const Value.absent() : Value(name),
        capacity: capacity == null ? const Value.absent() : Value(capacity),
        room: room == null ? const Value.absent() : Value(room),
        headTeacherId: clearHeadTeacher
            ? const Value(null)
            : (headTeacherId == null
                  ? const Value.absent()
                  : Value(headTeacherId)),
      ),
    );
  }

  Future<String?> deleteSection(int id) async {
    if (await _enrolledCount(id) > 0) {
      return tr('دې بخش کې لا شاګردان شته — لومړی يې بل بخش ته واړوه.');
    }
    final why = await _sectionHistory(id);
    if (why != null) return why;
    await db.transaction(() => _dropSection(id));
    return null;
  }

  /// **د ښوونځي پېژندنه سمول — خو `kind` نه.**
  ///
  /// ډول (ښوونځی/مدرسه) قصداً نه دی سمېدونکی. په هغه پورې د نصاب
  /// جوړښت، د مهالویش بڼه، د درجو نومونه او د حفظ ماډل تړلي دي.
  /// د ډول بدلول به د دې ټولو معنا بدله کړه — او هغه معلومات چې
  /// لا دمخه ثبت شوي، بې‌ځایه شوي وای. که چا واقعاً بدلول غوښتل،
  /// نوی ډیټابیس پکار دی، نه یو ډراپ‌ډاون.
  Future<void> updateSchool({
    required String name,
    String? nameEn,
    String? address,
    String? phone,
    String? email,
    String? logoPath,
  }) => db
      .update(db.schools)
      .write(
        SchoolsCompanion(
          name: Value(name),
          nameEn: Value(nameEn),
          address: Value(address),
          phone: Value(phone),
          email: Value(email),
          logoPath: Value(logoPath),
        ),
      );

  /// د اونۍ رخصتي. **د حاضرۍ هغه ناستې چې د زړې رخصتۍ له مخې جوړې وې،
  /// ورسره بدلېږي** — که نه، کلیز به وایي «درس شته» او ناسته به ولاړه وي.
  Future<void> setWeekend(Set<int> days) async {
    final old = weekendSet((await school())?.weekendDays);
    String teaching(Set<int> off) => [
      for (var d = 1; d <= 7; d++)
        if (!off.contains(d)) d,
    ].join(',');
    await db.transaction(() async {
      await db
          .update(db.schools)
          .write(
            SchoolsCompanion(
              weekendDays: Value((days.toList()..sort()).join(',')),
            ),
          );
      await (db.update(db.attendanceSessions)
            ..where((s) => s.days.equals(teaching(old))))
          .write(AttendanceSessionsCompanion(days: Value(teaching(days))));
    });
  }

  /// د ټولګیو د پاڼې بڼه — `rows` یا `grid`. په ښوونځي کې ساتل کېږي
  /// چې د پروګرام په بیا-پرانیستو کې هماغه پاتې شي.
  Future<void> setClassesView(String view) =>
      db.update(db.schools).write(SchoolsCompanion(classesView: Value(view)));

  Future<void> setDefaultCapacity(int capacity) => db
      .update(db.schools)
      .write(SchoolsCompanion(defaultCapacity: Value(capacity)));

  /// د مهالویش د رنګ تنظیم — یو ځل ټاکل کېږي، تل پاتې کېږي.
  Future<void> setTimetableColorBy(String value) => db
      .update(db.schools)
      .write(SchoolsCompanion(timetableColorBy: Value(value)));

  Future<void> setTimetableMode(String mode) =>
      db.update(db.schools).write(SchoolsCompanion(timetableMode: Value(mode)));

  // ── مضمونونه ────────────────────────────────────────────

  Future<List<Subject>> subjects({int? gradeId}) {
    final q = db.select(db.subjects)
      ..orderBy([
        (s) => OrderingTerm.asc(s.sortOrder),
        (s) => OrderingTerm.asc(s.name),
      ]);
    // د یوه ټولګي مضمونونه = هغه چې ورته ټاکل شوي + هغه چې ټولو
    // ټولګیو ته عام دي (`grade_id IS NULL`).
    if (gradeId != null) {
      q.where((s) => s.gradeId.equals(gradeId) | s.gradeId.isNull());
    }
    return q.get();
  }

  /// د یوه مضمون بشپړ حال — نوم، کتاب، سختوالی او ټولګی.
  Future<Subject?> subject(int id) =>
      (db.select(db.subjects)..where((s) => s.id.equals(id))).getSingleOrNull();

  Future<int> addSubject({
    required String name,
    String? code,
    int? gradeId,
    String? book,
    String difficulty = 'medium',
    int fullMark = 100,
    int passMark = 40,
    bool isReligious = false,
    int? teacherId,
    int? pages,
  }) async {
    // د دې ټولګي په پای کې کېښودل شي، نه په سر کې — چې د نصاب
    // ترتیب خراب نه شي.
    final row = await db
        .customSelect(
          'SELECT COALESCE(MAX(sort_order), -1) AS m FROM subjects '
          '${gradeId == null ? 'WHERE grade_id IS NULL' : 'WHERE grade_id = ?'}',
          variables: [if (gradeId != null) Variable<int>(gradeId)],
          readsFrom: {db.subjects},
        )
        .getSingle();

    return db
        .into(db.subjects)
        .insert(
          SubjectsCompanion.insert(
            name: name,
            code: Value(code),
            gradeId: Value(gradeId),
            book: Value(book),
            difficulty: Value(difficulty),
            fullMark: Value(fullMark),
            passMark: Value(passMark),
            isReligious: Value(isReligious),
            teacherId: Value(teacherId),
            pages: Value(pages),
            sortOrder: Value(row.read<int>('m') + 1),
          ),
        );
  }

  Future<void> updateSubject({
    required int id,
    String? name,
    String? code,
    int? gradeId,
    bool clearGrade = false,
    String? book,
    String? difficulty,
    int? fullMark,
    int? passMark,
    bool? isReligious,
    int? teacherId,
    bool clearTeacher = false,
    int? pages,
    bool clearPages = false,
  }) {
    return (db.update(db.subjects)..where((s) => s.id.equals(id))).write(
      SubjectsCompanion(
        name: name == null ? const Value.absent() : Value(name),
        code: code == null ? const Value.absent() : Value(code),
        gradeId: clearGrade
            ? const Value(null)
            : (gradeId == null ? const Value.absent() : Value(gradeId)),
        book: book == null ? const Value.absent() : Value(book),
        difficulty: difficulty == null
            ? const Value.absent()
            : Value(difficulty),
        fullMark: fullMark == null ? const Value.absent() : Value(fullMark),
        passMark: passMark == null ? const Value.absent() : Value(passMark),
        isReligious: isReligious == null
            ? const Value.absent()
            : Value(isReligious),
        teacherId: clearTeacher
            ? const Value(null)
            : (teacherId == null ? const Value.absent() : Value(teacherId)),
        pages: clearPages
            ? const Value(null)
            : (pages == null ? const Value.absent() : Value(pages)),
      ),
    );
  }

  /// **مضمون یوازې هغه وخت ړنګېږي چې نمرې ورسره نه وي تړلې.**
  ///
  /// که ړنګ شي، د تېر کال د کارنامو کرښې به بې‌نومه پاتې شوې —
  /// یو رپوټ چې «۸۷ نمرې» ښیي خو نه پوهېږي د څه. نو مخکې کتل کېږي.
  Future<String?> removeSubject(int id) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM exam_subjects WHERE subject_id = ?',
          variables: [Variable<int>(id)],
          readsFrom: {db.examSubjects},
        )
        .getSingle();
    if (row.read<int>('c') > 0) {
      return tr(
        'دا مضمون په ازموینو کې کارېدلی — ړنګېدی نه شي، خو نوم يې بدلولی شې.',
      );
    }

    await (db.delete(
      db.timetableEntries,
    )..where((t) => t.subjectId.equals(id))).go();
    await (db.delete(db.subjects)..where((s) => s.id.equals(id))).go();
    return null;
  }

  /// د یوه ټولګي/درجې لپاره د نوم وړاندیزونه.
  ///
  /// مدرسه: د هماغې درجې رسمي فنون له کتابونو سره. مکتب: عام
  /// مضمونونه. په دواړو حالتونو کې کارن خپل نوم هم لیکلی شي —
  /// وړاندیز دی، نه بندیز.
  Future<List<({String name, String? book, bool religious})>>
  subjectSuggestions(String? gradeName) async {
    if (await isMadrasa() && gradeName != null) {
      final fans = madrasaSubjectsOf(gradeName);
      if (fans.isNotEmpty) {
        return [
          for (final f in fans)
            (
              name: tr(f.name),
              book: tr(f.book),
              religious: !_worldlyFans.contains(f.name),
            ),
        ];
      }
    }
    return [
      for (final s in schoolSubjectSuggestions)
        (name: tr(s.name), book: null, religious: s.religious),
    ];
  }

  /// د افغانستان د ښوونځیو عام مضمونونه.
  ///
  /// **ولې دیني مضمونونه نښه شوي دي؟** ځکه چې مدرسې د دیني او
  /// عصري مضمونونو جلا اوسط غواړي — د کارنامې پر مخ دوه مجموعې
  /// ښکاري. که نښه نه وای، هغه به يې په لاس بېلولو ته اړ و.
  Future<void> seedDefaultSubjects() async {
    final existing = await db.select(db.subjects).get();
    if (existing.isNotEmpty) return;

    // مدرسه خپل نصاب لري — د هرې درجې خپل کتابونه. هغه د
    // `seedMadrasaStructure` په ترڅ کې ثبتېږي، نو دلته څه نه کوو.
    if (await isMadrasa()) return;

    // **د سختۍ درجه د تلوالې برخه ده، نه یو وروسته فکر.**
    //
    // ځیرک مهالویش سخت مضمونونه سهار ږدي. که ټول «منځني» پیل
    // شوي وای، هغه ځانګړتیا به تر هغې بې‌ګټې وه چې مدیر يې د
    // شپاړسو مضمونونو درجه په لاس ټاکلې وای — او هېڅوک يې نه
    // کوي. نو د یوه معقول پیل سره راځي، او سمېدونکې ده.
    final list = [
      (tr('قرآن کریم'), 'QRN', true, 'medium'),
      (tr('اسلامیات'), 'ISL', true, 'medium'),
      (tr('عربي'), 'ARB', true, 'hard'),
      (tr('حدیث'), 'HDS', true, 'medium'),
      (tr('فقه'), 'FQH', true, 'hard'),
      (tr('پښتو'), 'PSH', false, 'medium'),
      (tr('دري'), 'DRI', false, 'medium'),
      (tr('انګلیسي'), 'ENG', false, 'hard'),
      (tr('ریاضي'), 'MTH', false, 'hard'),
      (tr('فزیک'), 'PHY', false, 'hard'),
      (tr('کیمیا'), 'CHM', false, 'hard'),
      (tr('بیولوژي'), 'BIO', false, 'medium'),
      (tr('تاریخ'), 'HIS', false, 'easy'),
      (tr('جغرافیه'), 'GEO', false, 'easy'),
      (tr('کمپیوټر'), 'CMP', false, 'easy'),
      (tr('ورزش'), 'SPT', false, 'easy'),
    ];

    var order = 0;
    for (final (name, code, religious, difficulty) in list) {
      await db
          .into(db.subjects)
          .insert(
            SubjectsCompanion.insert(
              name: name,
              code: Value(code),
              isReligious: Value(religious),
              difficulty: Value(difficulty),
              sortOrder: Value(order++),
            ),
          );
    }
  }
}
