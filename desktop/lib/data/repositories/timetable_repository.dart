import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../db/database.dart';
import '../db/seed_names.dart' show slotName;
import '../../core/l10n/tr.dart';

/// د اونۍ هغه ورځې چې درس پکې کېږي.
///
/// **ولې پنجشنبه او جمعه نه؟** په افغانستان کې د اونۍ رخصتي پنجشنبه
/// (۴) او جمعه (۵) ده. دا له `schools.weekend_days` څخه راځي — دلته
/// یوازې تلواله ده.
const List<int> defaultTeachingDays = [6, 7, 1, 2, 3];

/// د ورځې نوم — د Dart `weekday` له مخې (۱=دوشنبه … ۷=یکشنبه).
String weekdayNamePs(int weekday) => switch (weekday) {
  1 => tr('دوشنبه'),
  2 => tr('سه‌شنبه'),
  3 => tr('چهارشنبه'),
  4 => tr('پنجشنبه'),
  5 => tr('جمعه'),
  6 => tr('شنبه'),
  _ => tr('یکشنبه'),
};

/// د جدول یوه خانه — یو درس له خپلو نومونو سره.
class TimetableCell {
  final TimetableEntry entry;
  final String subjectName;
  final String? teacherName;

  /// هغه کتاب چې مضمون پرې لوستل کېږي — د مدرسې لپاره.
  ///
  /// **دا ولې د استاد نوم پر ځای ښکاري؟** ځکه چې یوه مدرسه د
  /// «فقه» پر ځای «قدوري (صلوة)» ښیي — د درجې تر منځ توپیر کتاب
  /// دی، نه فن. که یوازې فن ښودل کېده، درې درجې به یو شان ښکارېدې.
  final String? book;

  /// `easy` | `medium` | `hard` — د خانې د رنګ لپاره.
  final String difficulty;

  /// دیني که عصري — د رنګ د بلې بڼې لپاره.
  final bool isReligious;

  const TimetableCell({
    required this.entry,
    required this.subjectName,
    this.teacherName,
    this.book,
    this.difficulty = 'medium',
    this.isReligious = false,
  });

  /// **د خانې لومړۍ کرښه — د کتاب نوم.**
  ///
  /// که کتاب نه وي ثبت شوی (مکتب معمولاً نه لري)، فن پاتې کېږي.
  String get title {
    final b = book?.trim() ?? '';
    return b.isEmpty ? subjectName : b;
  }
}

/// د یوه بخش بشپړ اونیز جدول.
class TimetableGrid {
  final List<TimeSlot> slots;
  final List<int> days;

  /// `[dayOfWeek][slotId]` → خانه.
  final Map<int, Map<int, TimetableCell>> cells;

  const TimetableGrid({
    required this.slots,
    required this.days,
    required this.cells,
  });

  TimetableCell? at(int day, int slotId) => cells[day]?[slotId];

  int get filled => cells.values.fold(0, (a, m) => a + m.length);

  /// څومره خانې باید ډکې شي — تفریح نه شمېرل کېږي.
  int get capacity => days.length * slots.where((s) => !s.isBreak).length;
}

/// **د مدرسې جدول** — درجې (کتارونه) × ساعتونه (ستنې).
///
/// **ولې دا له اونیز جدول بېل دی؟**
/// یو مکتب هره ورځ بېل مهالویش لري: د شنبې لومړی ساعت ریاضي، د
/// یکشنبې لومړی ساعت پښتو. یوه مدرسه داسې نه ده — د یوې درجې
/// ترتیب یو ځل جوړېږي او **هره ورځ هماغه** تدریسېږي. که د مدرسې
/// لپاره اونیز جدول کارېده، مدیر به یو ترتیب اوه ځله لیکه، او د
/// یوه کتاب بدلون به يې اوه ځایه سمولو ته اړ کړ.
///
/// نو د مدرسې کرښې «ورځې» نه دي — «درجې» دي. په ډیټابیس کې دا
/// د `day_of_week = 0` په بڼه ساتل کېږي، یعنې «هره ورځ».
class DailyGrid {
  final List<TimeSlot> slots;

  /// هر کتار — یوه درجه او د هغې بخش.
  final List<({int sectionId, String label, int sortOrder})> rows;

  /// `[sectionId][slotId]` → خانه.
  final Map<int, Map<int, TimetableCell>> cells;

  const DailyGrid({
    required this.slots,
    required this.rows,
    required this.cells,
  });

  TimetableCell? at(int sectionId, int slotId) => cells[sectionId]?[slotId];

  int get filled => cells.values.fold(0, (a, m) => a + m.length);

  int get capacity => rows.length * slots.where((s) => !s.isBreak).length;
}

/// **د مدرسې جدول د «هرې ورځې» شمېره.** یو نومول شوی ثابت دی نه
/// یو خام صفر، چې د کوډ لوستونکی ونه ګڼي دا یو تېروتنی دی.
const int everyDay = 0;

/// یو ټکر — یو استاد په یوه وخت کې په دوو ځایونو کې.
class TimetableConflict {
  final int teacherId;
  final String teacherName;
  final int dayOfWeek;
  final int slotId;
  final String slotName;
  final List<String> sections;

  const TimetableConflict({
    required this.teacherId,
    required this.teacherName,
    required this.dayOfWeek,
    required this.slotId,
    required this.slotName,
    required this.sections,
  });
}

sealed class SetEntryResult {
  const SetEntryResult();
}

class SetEntryOk extends SetEntryResult {
  final int entryId;
  const SetEntryOk(this.entryId);
}

/// استاد پر هماغه وخت بل ځای بوخت دی.
class SetEntryTeacherBusy extends SetEntryResult {
  final String teacherName;
  final String otherSection;
  const SetEntryTeacherBusy({
    required this.teacherName,
    required this.otherSection,
  });
}

/// خونه پر هماغه وخت نیول شوې.
/// د یوې خانې د لېږدولو پایله.
enum MoveResult {
  ok,
  swapped,

  /// له یوه بخشه بل ته — رد شوه.
  crossSection,

  /// سرچینه تشه وه.
  emptySource;

  bool get isOk => this == MoveResult.ok || this == MoveResult.swapped;
}

class SetEntryRoomBusy extends SetEntryResult {
  final String room;
  final String otherSection;
  const SetEntryRoomBusy({required this.room, required this.otherSection});
}

// ═══════════════════════════════════════════════════════════
//  ځیرک ترتیب
// ═══════════════════════════════════════════════════════════

/// یوه وړاندیز شوې خانه — لا نه ده ذخیره شوې.
class PlannedCell {
  final int sectionId;
  final int dayOfWeek;
  final int slotId;
  final int subjectId;
  final int? teacherId;

  const PlannedCell({
    required this.sectionId,
    required this.dayOfWeek,
    required this.slotId,
    required this.subjectId,
    this.teacherId,
  });

  String get key => '$sectionId/$dayOfWeek/$slotId';
}

/// د یوه ځیرک ترتیب بشپړه وړاندیز.
class ArrangementPlan {
  final List<PlannedCell> cells;

  /// کوم بدیل دی — د ‹ › تڼیو لپاره.
  final int variant;

  /// څومره خانې ډکې شوې او څومره غوښتل کېدې.
  final int placed;
  final int capacity;

  /// څو ځله یو استاد پر یوه وخت دوه ځایه پاتې شو.
  ///
  /// **صفر تل ممکن نه دی.** که یو ښوونځی درې استادان ولري او پنځه
  /// بخشونه، څوک باید ټکر وکړي. نو شمېره ښودل کېږي، نه پټېږي —
  /// مدیر پرېکړه کوي چې کوم بدیل غوره دی.
  final int teacherClashes;

  /// **د ترتیب کیفیت — ۰ تر ۱۰۰.**
  ///
  /// څومره چې سخت کتابونه سهار ته او اسان د ورځې پای ته نږدې وي،
  /// دومره لوړ. د هرې خانې لپاره:
  ///
  ///   `۱ − |د سختوالي ایډیال ځای − ریښتینی ځای|`
  ///
  /// چې ایډیال ځای: سخت = ۰٫۰ (لومړی ساعت)، منځنی = ۰٫۵،
  /// اسان = ۱٫۰ (وروستی ساعت). بیا اوسط × ۱۰۰.
  final double difficultyScore;

  /// څو ځله یو کتاب په یوه ورځ کې دوه ځله راغی — باید صفر وي.
  final int sameDayRepeats;

  /// څو خانې بې‌استاده پاتې شوې.
  final int unstaffed;

  const ArrangementPlan({
    required this.cells,
    required this.variant,
    required this.placed,
    required this.capacity,
    required this.teacherClashes,
    this.difficultyScore = 0,
    this.sameDayRepeats = 0,
    this.unstaffed = 0,
  });

  bool get isEmpty => cells.isEmpty;

  /// څومره خانې ډکې شوې — ۰ تر ۱۰۰.
  double get fillPercent => capacity == 0 ? 0 : placed / capacity * 100;

  /// **پاک دی؟** — هېڅ ټکر او هېڅ تکرار.
  bool get isClean => teacherClashes == 0 && sameDayRepeats == 0;

  /// د ترتیبولو لپاره یوه شمېره. **ټکر تر هر څه دروند دی** — یو
  /// پلان له یوه ټکر سره، له هر پاک پلان څخه بد دی، که څه هم
  /// نور يې ښه وي.
  double get rank =>
      teacherClashes * -1000.0 +
      sameDayRepeats * -60.0 +
      unstaffed * -1.5 +
      fillPercent * 1.0 +
      difficultyScore * 2.0;
}

/// د یوه مضمون د سختۍ درجه → د ورځې غوره ځای (۰ = لومړی ساعت).
///
/// **دا ولې؟** سهار ذهن تازه دی. یوه سخته موضوع چې د ورځې په
/// پای کې ورکړل شي، دوه ځله تکرار ته اړتیا لري — نو د مهالویش
/// یو ښه ترتیب د تدریس وخت سپموي.
double difficultyTarget(String difficulty) => switch (difficulty) {
  'hard' => 0.0,
  'easy' => 1.0,
  _ => 0.5,
};

int difficultyRank(String difficulty) => switch (difficulty) {
  'hard' => 0,
  'easy' => 2,
  _ => 1,
};

/// **یو ساده، ټاکلی تصادفي جنراتور.**
///
/// `Random()` دلته نه کارېږي، ځکه چې د یوه بدیل شمېره باید تل
/// هماغه ترتیب راوړي — که کارن › بیا ‹ ووهي، باید هماغه پخوانی
/// ترتیب بېرته وویني، نه یو نوی.
class _Lcg {
  int _s;
  _Lcg(int seed) : _s = (seed * 2654435761) & 0x7fffffff;

  int next(int max) {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return max <= 0 ? 0 : _s % max;
  }

  void shuffle(List<Object?> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = next(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
  }
}

// ═══════════════════════════════════════════════════════════

class TimetableRepository {
  final AppDatabase db;
  TimetableRepository(this.db);

  // ── ساعتونه ─────────────────────────────────────────────

  Future<List<TimeSlot>> slots() => (db.select(
    db.timeSlots,
  )..orderBy([(s) => OrderingTerm.asc(s.sortOrder)])).get();

  /// د یوه عادي ښوونځي اته ساعته، له یوې تفریح سره.
  ///
  /// دا یوازې پیل دی — مدیر يې په تنظیماتو کې بدلولی شي.
  Future<void> seedDefaultSlots({
    String dayStart = '07:30',
    int lessonMinutes = 45,
    int lessons = 8,
    int breakAfter = 4,
    int breakMinutes = 20,
  }) async {
    final existing = await db.select(db.timeSlots).get();
    if (existing.isNotEmpty) return;

    final parts = dayStart.split(':');
    var minutes =
        (int.tryParse(parts.first) ?? 7) * 60 +
        (parts.length > 1 ? (int.tryParse(parts[1]) ?? 30) : 30);

    String fmt(int m) =>
        '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';

    var order = 0;
    for (var i = 1; i <= lessons; i++) {
      await db
          .into(db.timeSlots)
          .insert(
            TimeSlotsCompanion.insert(
              name: slotName(i),
              startTime: fmt(minutes),
              endTime: fmt(minutes + lessonMinutes),
              sortOrder: Value(order++),
            ),
          );
      minutes += lessonMinutes;

      if (i == breakAfter) {
        await db
            .into(db.timeSlots)
            .insert(
              TimeSlotsCompanion.insert(
                name: tr('تفریح'),
                startTime: fmt(minutes),
                endTime: fmt(minutes + breakMinutes),
                isBreak: const Value(true),
                sortOrder: Value(order++),
              ),
            );
        minutes += breakMinutes;
      }
    }
  }

  // ── جدول ────────────────────────────────────────────────

  Future<TimetableGrid> grid({required int sectionId, List<int>? days}) async {
    final allSlots = await slots();

    final rows = await db
        .customSelect(
          '''
SELECT t.*, sub.name AS subject_name, sub.book AS book,
       sub.difficulty AS difficulty, sub.is_religious AS is_religious,
       tea.full_name AS teacher_name
FROM timetable_entries t
JOIN subjects sub ON sub.id = t.subject_id
LEFT JOIN teachers tea ON tea.id = t.teacher_id
WHERE t.section_id = ? AND t.day_of_week <> ?
''',
          // **د مدرسې کرښې (`day_of_week = 0`) دلته نه راځي.**
          // که راغلې وای، اونیز جدول به يې په هېڅ ستنه کې نه ښودلې
          // خو په «څو خانې ډکې دي» شمېر کې به شمېرل شوې وې — یو
          // شمېر چې له هغه څه سره نه برابرېده چې سترګه يې ویني.
          variables: [Variable<int>(sectionId), const Variable<int>(everyDay)],
          readsFrom: {db.timetableEntries, db.subjects, db.teachers},
        )
        .get();

    final cells = <int, Map<int, TimetableCell>>{};
    for (final r in rows) {
      final entry = db.timetableEntries.map(r.data);
      cells
          .putIfAbsent(entry.dayOfWeek, () => {})
          .putIfAbsent(
            entry.slotId,
            () => TimetableCell(
              entry: entry,
              subjectName: r.read<String>('subject_name'),
              teacherName: r.data['teacher_name'] as String?,
              book: r.data['book'] as String?,
              difficulty: (r.data['difficulty'] as String?) ?? 'medium',
              isReligious: (r.data['is_religious'] as int? ?? 0) == 1,
            ),
          );
    }

    return TimetableGrid(
      slots: allSlots,
      days: days ?? defaultTeachingDays,
      cells: cells,
    );
  }

  /// د مدرسې جدول — ټولې درجې په یوه پاڼه کې.
  Future<DailyGrid> dailyGrid({int? academicYearId}) async {
    final allSlots = await slots();

    final sectionRows = await db
        .customSelect(
          '''
SELECT sec.id AS section_id, sec.name AS section_name,
       g.name AS grade_name, g.sort_order AS sort_order, g.level AS level
FROM sections sec
JOIN grades g ON g.id = sec.grade_id
WHERE ${academicYearId == null ? currentYearSql('sec') : 'sec.academic_year_id = ?'}
ORDER BY g.sort_order, g.level, sec.name
''',
          variables: [
            if (academicYearId != null) Variable<int>(academicYearId),
          ],
          readsFrom: {db.sections, db.grades},
        )
        .get();

    final rows = [
      for (final r in sectionRows)
        (
          sectionId: r.read<int>('section_id'),
          // که یوه درجه یوازې یو بخش ولري، د بخش نوم بې‌ګټې تکرار
          // دی — «درجه رابعه — الف» له «درجه رابعه» څخه اوږد دی او
          // څه نه زیاتوي. خو کله چې دوه بخشونه وي، توپیر پکار دی.
          label:
              sectionRows
                      .where(
                        (x) =>
                            x.read<String>('grade_name') ==
                            r.read<String>('grade_name'),
                      )
                      .length >
                  1
              ? '${r.read<String>('grade_name')} — '
                    '${r.read<String>('section_name')}'
              : r.read<String>('grade_name'),
          sortOrder: r.read<int>('sort_order') * 1000 + r.read<int>('level'),
        ),
    ];

    final entryRows = await db
        .customSelect(
          '''
SELECT t.*, sub.name AS subject_name, sub.book AS book,
       sub.difficulty AS difficulty, sub.is_religious AS is_religious,
       tea.full_name AS teacher_name
FROM timetable_entries t
JOIN subjects sub ON sub.id = t.subject_id
LEFT JOIN teachers tea ON tea.id = t.teacher_id
WHERE t.day_of_week = ?
''',
          variables: [const Variable<int>(everyDay)],
          readsFrom: {db.timetableEntries, db.subjects, db.teachers},
        )
        .get();

    final cells = <int, Map<int, TimetableCell>>{};
    for (final r in entryRows) {
      final entry = db.timetableEntries.map(r.data);
      cells
          .putIfAbsent(entry.sectionId, () => {})
          .putIfAbsent(
            entry.slotId,
            () => TimetableCell(
              entry: entry,
              subjectName: r.read<String>('subject_name'),
              teacherName: r.data['teacher_name'] as String?,
              book: r.data['book'] as String?,
              difficulty: (r.data['difficulty'] as String?) ?? 'medium',
              isReligious: (r.data['is_religious'] as int? ?? 0) == 1,
            ),
          );
    }

    return DailyGrid(slots: allSlots, rows: rows, cells: cells);
  }

  /// یوه خانه ډکوي — **مخکې له ذخیره کولو ټکر ګوري**.
  ///
  /// **ولې دا په ریپوزیټوري کې دی، نه په پاڼه کې؟** ځکه چې ټکر یو
  /// د ډیټا قاعده ده، نه د پردې. سبا که مهالویش له API څخه راشي،
  /// هماغه قاعده باید پلې شي — نه دا چې یوازې هغه څوک يې مراعات
  /// کړي چې د پاڼې له لارې راځي.
  Future<SetEntryResult> setEntry({
    required int sectionId,
    required int dayOfWeek,
    required int slotId,
    required int subjectId,
    int? teacherId,
    String? room,
  }) async {
    if (teacherId != null) {
      final clash = await _teacherClash(
        teacherId: teacherId,
        dayOfWeek: dayOfWeek,
        slotId: slotId,
        exceptSectionId: sectionId,
      );
      if (clash != null) {
        return SetEntryTeacherBusy(
          teacherName: clash.$1,
          otherSection: clash.$2,
        );
      }
    }

    if (room != null && room.trim().isNotEmpty) {
      final clash = await _roomClash(
        room: room.trim(),
        dayOfWeek: dayOfWeek,
        slotId: slotId,
        exceptSectionId: sectionId,
      );
      if (clash != null) {
        return SetEntryRoomBusy(room: room.trim(), otherSection: clash);
      }
    }

    final id = await db
        .into(db.timetableEntries)
        .insert(
          TimetableEntriesCompanion.insert(
            sectionId: sectionId,
            dayOfWeek: dayOfWeek,
            slotId: slotId,
            subjectId: subjectId,
            teacherId: Value(teacherId),
            room: Value(room?.trim().isEmpty ?? true ? null : room!.trim()),
          ),
          // د حاضرۍ په څېر: ټکر پر لومړني کلي نه، پر زموږ پر یوځلي
          // کلي دی. پرته له `target` به سمول مات شوی و.
          onConflict: DoUpdate(
            (_) => TimetableEntriesCompanion(
              subjectId: Value(subjectId),
              teacherId: Value(teacherId),
              room: Value(room?.trim().isEmpty ?? true ? null : room!.trim()),
              updatedAt: Value(appNow()),
            ),
            target: [
              db.timetableEntries.sectionId,
              db.timetableEntries.dayOfWeek,
              db.timetableEntries.slotId,
            ],
          ),
        );

    return SetEntryOk(id);
  }

  // ── ځیرک ترتیب ──────────────────────────────────────────

  /// **یو ځیرک ترتیب جوړوي — خو نه يې ذخیره کوي.**
  ///
  /// درې قاعدې پلې کوي:
  ///   ۱. **سخت مضمونونه سهار.** د ورځې لومړي ساعتونه سختو ته،
  ///      منځني منځ ته، اسانه وروستیو ته.
  ///   ۲. **یو مضمون په یوه ورځ کې دوه ځله نه.** که ځای نه وي،
  ///      بل مضمون راځي — نه دا چې یو ټولګی په یوه ورځ کې درې
  ///      ساعته ریاضي ولري.
  ///   ۳. **د استاد ټکر څومره چې کېدی شي مخنیوی کېږي.** که یو
  ///      استاد پر هغه وخت بل بخش کې بوخت وي، لومړی بل مضمون
  ///      هڅه کېږي؛ که هېڅ ونه شي، خانه بې‌استاده ډکېږي — نه دا
  ///      چې تشه پاتې شي.
  ///
  /// **او یوه قاعده چې هېڅکله نه ماتېږي:** یوه درجه یوازې خپل
  /// مضمونونه اخلي. د «درجه ثانیه» قدوري هېڅکله «درجه رابعه» ته
  /// نه ځي، ځکه چې د نوماندانو لیست پخپله د درجې له مخې راټول
  /// شوی دی — نه دا چې وروسته فلټر شي.
  Future<ArrangementPlan> arrange({
    required bool daily,
    int? sectionId,
    int variant = 0,
    List<int>? days,
  }) async {
    final allSlots = await slots();
    final teaching = allSlots.where((s) => !s.isBreak).toList();
    if (teaching.isEmpty) {
      return ArrangementPlan(
        cells: const [],
        variant: variant,
        placed: 0,
        capacity: 0,
        teacherClashes: 0,
      );
    }

    // کوم بخشونه ترتیبېږي؟ د مدرسې حالت کې ټول، د مکتب کې یو.
    final targets = <({int sectionId, int gradeId})>[];
    final sectionRows = await db
        .customSelect(
          'SELECT sec.id, sec.grade_id FROM sections sec WHERE '
          '${sectionId == null ? currentYearSql('sec') : 'sec.id = ?'}'
          ' ORDER BY grade_id, name',
          variables: [if (sectionId != null) Variable<int>(sectionId)],
          readsFrom: {db.sections},
        )
        .get();
    for (final r in sectionRows) {
      targets.add((
        sectionId: r.read<int>('id'),
        gradeId: r.read<int>('grade_id'),
      ));
    }
    if (targets.isEmpty) {
      return ArrangementPlan(
        cells: const [],
        variant: variant,
        placed: 0,
        capacity: 0,
        teacherClashes: 0,
      );
    }

    final dayList = daily ? const [everyDay] : (days ?? defaultTeachingDays);

    // **د استادانو بوختیا** — هغه خانې چې د ترتیب له خارجه دي.
    // د مکتب په حالت کې نور بخشونه هم شته چې ترتیب يې نه بدلېږي؛
    // د هغوی استادان لا هم بوخت دي.
    final busy = <String, int>{};
    final outside = await db
        .customSelect(
          'SELECT section_id, day_of_week, slot_id, teacher_id '
          'FROM timetable_entries WHERE teacher_id IS NOT NULL',
          readsFrom: {db.timetableEntries},
        )
        .get();
    final rearranged = {for (final t in targets) t.sectionId};
    for (final r in outside) {
      if (rearranged.contains(r.read<int>('section_id'))) continue;
      busy['${r.read<int>('day_of_week')}/${r.read<int>('slot_id')}/'
          '${r.read<int>('teacher_id')}'] = r.read<int>(
        'section_id',
      );
    }

    // د هر مضمون تلوالی استاد — هغه چې لا دمخه ورکوي، بیا هغه چې
    // تخصص يې سمون خوري.
    final preferred = await _preferredTeachers();

    final cells = <PlannedCell>[];
    const clashes = 0;
    var repeats = 0;
    var unstaffed = 0;
    var scoreSum = 0.0;
    var scoreCount = 0;
    final rng = _Lcg(variant + 1);

    for (final target in targets) {
      final subjects = await _gradeSubjects(target.gradeId);
      if (subjects.isEmpty) continue;

      // د غوښتنې لیست: هر مضمون څو ځله. د سختۍ له مخې ترتیب، او
      // د بدیل له مخې د یو-شان-سختۍ ډلې دننه ګډوډ.
      final demand = _demand(
        subjects: subjects,
        capacity: dayList.length * teaching.length,
        rng: rng,
      );

      // خانې: لومړی د ورځې لومړي ساعتونه، بیا دویم… نو سخت
      // مضمونونه پر ټولو ورځو سهار خپرېږي، نه دا چې یوه ورځ ډکه
      // شي او بله تشه پاتې.
      final orderedDays = [...dayList];
      if (orderedDays.length > 1) rng.shuffle(orderedDays);

      final slotsOfDay = <({int day, TimeSlot slot, int index})>[];
      for (var i = 0; i < teaching.length; i++) {
        for (final d in orderedDays) {
          slotsOfDay.add((day: d, slot: teaching[i], index: i));
        }
      }

      final usedPerDay = <int, Set<int>>{};

      for (final cell in slotsOfDay) {
        if (demand.isEmpty) break;

        // د لیست له سره د لومړي هغه مضمون لټون چې پر دې ورځ لا نه
        // وي ورکړل شوی او استاد يې آزاد وي. **له سره** — ځکه چې
        // لیست د سختۍ په ترتیب دی، نو لومړی نوماند تل غوره دی.
        var pick = -1;
        var fallback = -1;
        for (var i = 0; i < demand.length; i++) {
          final sub = demand[i];
          if (usedPerDay[cell.day]?.contains(sub.id) ?? false) continue;
          fallback = fallback == -1 ? i : fallback;
          final teacher = preferred[sub.id];
          if (teacher == null ||
              !busy.containsKey('${cell.day}/${cell.slot.id}/$teacher')) {
            pick = i;
            break;
          }
        }
        // هېڅ بې‌ټکره نه شته — نو هغه واخله چې لږ تر لږه پر دې
        // ورځ تکرار نه دی. که هغه هم نه وي، دا خانه تشه پرېږده.
        if (pick == -1) pick = fallback;
        if (pick == -1) continue;

        final sub = demand.removeAt(pick);
        var teacher = preferred[sub.id];
        final busyKey = '${cell.day}/${cell.slot.id}/$teacher';

        // **ټکر هېڅکله نه جوړېږي.**
        //
        // مخکې دلته ټکر منل کېده او یوازې شمېرل کېده. خو یو استاد
        // چې په یوه وخت کې دوه ټولګیو کې وي، یو ناشونی مهالویش
        // دی — نه یو «لږ ښه» مهالویش. یوه بې‌استاده خانه له هغې
        // ډېره ښه ده: هغه یوه پرېکړه ده چې مدیر يې وروسته کوي،
        // نه یوه دروغجنه ژمنه.
        if (teacher != null && busy.containsKey(busyKey)) {
          teacher = null;
          unstaffed++;
        } else if (teacher != null) {
          busy[busyKey] = target.sectionId;
        } else {
          unstaffed++;
        }

        // د یوې ورځې تکرار — باید صفر وي، خو که خانې له کتابونو
        // ډېرې وي، ناچاره کېږي.
        if (usedPerDay[cell.day]?.contains(sub.id) ?? false) repeats++;
        usedPerDay.putIfAbsent(cell.day, () => {}).add(sub.id);

        // د ترتیب کیفیت — د دې خانې ونډه.
        final ideal = switch (difficultyRank(sub.difficulty)) {
          0 => 0.0,
          2 => 1.0,
          _ => 0.5,
        };
        final actual = teaching.length <= 1
            ? 0.0
            : cell.index / (teaching.length - 1);
        scoreSum += 1 - (ideal - actual).abs();
        scoreCount++;

        cells.add(
          PlannedCell(
            sectionId: target.sectionId,
            dayOfWeek: cell.day,
            slotId: cell.slot.id,
            subjectId: sub.id,
            teacherId: teacher,
          ),
        );
      }
    }

    return ArrangementPlan(
      cells: cells,
      variant: variant,
      placed: cells.length,
      capacity: targets.length * dayList.length * teaching.length,
      teacherClashes: clashes,
      difficultyScore: scoreCount == 0 ? 0 : scoreSum / scoreCount * 100,
      sameDayRepeats: repeats,
      unstaffed: unstaffed,
    );
  }

  /// ═══════════════════════════════════════════════════════
  ///  **ځیرک ترتیب — څو وړاندیزونه، ټول پاک.**
  ///
  ///  **ولې څو، نه یو؟** ځکه چې «غوره ترتیب» یوه پرېکړه نه ده چې
  ///  ریاضي يې یوازې وکړي. دوه ترتیبونه ښايي دواړه پاک وي — خو
  ///  یو يې د مدیر خوښ وي ځکه چې قرآن سهار دی. نو ریاضي هغه کار
  ///  کوي چې ریاضي يې کولی شي (ټکرونه صفر، سخت کتابونه سهار)، او
  ///  پاتې انتخاب کارن ته پرېږدي.
  ///
  ///  **څنګه کار کوي:**
  ///
  ///    ۱. **ډېر بدیلونه ازمویي** — هر یو له خپل ثابت تصادفي
  ///       تخم سره، نو پایله يې تکراري ده.
  ///    ۲. هر بدیل **پخپله ټکر نه جوړوي** (پورته وګوره)، نو ټول
  ///       نوماندان پاک راځي.
  ///    ۳. هر یو په څلورو معیارونو **شمېرل کېږي**: ټکر، د یوې
  ///       ورځې تکرار، بې‌استاده خانې، ډکوالی او د سختوالي ترتیب.
  ///    ۴. یو شان پایلې لرې کېږي — دوه ورته وړاندیزونه کارن ته
  ///       انتخاب نه دی، شور دی.
  ///
  ///  ترتیب شوی لیست راګرځوي، غوره يې لومړی.
  Future<List<ArrangementPlan>> proposals({
    required bool daily,
    int? sectionId,
    List<int>? days,
    int tries = 28,
    int keep = 5,
  }) async {
    final found = <ArrangementPlan>[];
    final seen = <String>{};

    for (var v = 0; v < tries; v++) {
      final plan = await arrange(
        daily: daily,
        sectionId: sectionId,
        variant: v,
        days: days,
      );
      if (plan.isEmpty) continue;

      // د یوه پلان نښه — که دوه ورته وي، دویم بې‌ګټې دی.
      final key = plan.cells
          .map(
            (c) => '${c.sectionId}.${c.dayOfWeek}.${c.slotId}.${c.subjectId}',
          )
          .join('|');
      if (!seen.add(key)) continue;

      found.add(plan);
    }

    found.sort((a, b) => b.rank.compareTo(a.rank));

    // **یوازې پاک وړاندیزونه** — که پاک شته. که نه (لکه دوه
    // استادان او پنځه ټولګي)، غوره پاتې راځي، خو کارن ته يې
    // ټکرونه ښکاره ښودل کېږي.
    final clean = found.where((p) => p.isClean).toList();
    final pool = clean.isEmpty ? found : clean;
    return pool.take(keep).toList();
  }

  /// د یوې درجې مضمونونه — او یوازې د هغې.
  ///
  /// `grade_id IS NULL` مضمونونه ټولو ته ګډ دي (ریاضي، پښتو).
  /// هغه چې درجه لري، یوازې هماغې درجې ته — همدا هغه کرښه ده چې
  /// د یوه ټولګي کتابونه بل ته تلو ته نه پرېږدي.
  Future<List<Subject>> _gradeSubjects(int gradeId) =>
      (db.select(db.subjects)
            ..where((s) => s.gradeId.isNull() | s.gradeId.equals(gradeId))
            ..orderBy([
              (s) => OrderingTerm.asc(s.sortOrder),
              (s) => OrderingTerm.asc(s.name),
            ]))
          .get();

  /// د هر مضمون تلوالی استاد.
  ///
  /// لومړی هغه چې لا دمخه يې په مهالویش کې ورکوي — د یوه ترتیب
  /// بدلون باید د استادانو ټاکنه له سره ونه اړوي. بیا هغه چې
  /// تخصص يې د مضمون له نامه سره سمون خوري.
  Future<Map<int, int>> _preferredTeachers() async {
    final out = <int, int>{};

    final existing = await db
        .customSelect(
          'SELECT subject_id, teacher_id, COUNT(*) AS c '
          'FROM timetable_entries WHERE teacher_id IS NOT NULL '
          'GROUP BY subject_id, teacher_id ORDER BY c DESC',
          readsFrom: {db.timetableEntries},
        )
        .get();
    for (final r in existing) {
      out.putIfAbsent(
        r.read<int>('subject_id'),
        () => r.read<int>('teacher_id'),
      );
    }

    final bySpec = await db
        .customSelect(
          '''
SELECT sub.id AS subject_id, MIN(t.id) AS teacher_id
FROM subjects sub
JOIN teachers t ON t.specialization = sub.name
WHERE t.deleted_at IS NULL AND t.status = 'active'
GROUP BY sub.id
''',
          readsFrom: {db.subjects, db.teachers},
        )
        .get();
    for (final r in bySpec) {
      out.putIfAbsent(
        r.read<int>('subject_id'),
        () => r.read<int>('teacher_id'),
      );
    }

    return out;
  }

  /// څو ساعته هر مضمون واخلي — د سختۍ له مخې ترتیب شوی لیست.
  static List<Subject> _demand({
    required List<Subject> subjects,
    required int capacity,
    required _Lcg rng,
  }) {
    // د یو-شان-سختۍ ډلې دننه ګډوډول — دا هغه څه دي چې بدیلونه
    // یو له بله بېلوي.
    final groups = <int, List<Subject>>{};
    for (final s in subjects) {
      groups.putIfAbsent(difficultyRank(s.difficulty), () => []).add(s);
    }
    for (final g in groups.values) {
      rng.shuffle(g);
    }

    // **مساوي وېش، خو سخت مضمونونه پاتې ساعتونه اخلي.** که ۷
    // مضمونونه او ۳۰ ساعتونه وي، هر یو ۴ اخلي او دوه پاتې کېږي —
    // هغه دوه سختو ته ځي، ځکه چې سخت مضمون تکرار ته زیاته اړتیا
    // لري.
    final ordered = [...?groups[0], ...?groups[1], ...?groups[2]];
    if (ordered.isEmpty) return [];

    final base = capacity ~/ ordered.length;
    var extra = capacity - base * ordered.length;

    final demand = <Subject>[];
    final counts = <Subject, int>{};
    for (final s in ordered) {
      var n = base;
      if (extra > 0) {
        n++;
        extra--;
      }
      counts[s] = n;
    }

    // **د سختۍ کمربندونه — نه ګډوډ.**
    //
    // مخکې يې یو ګډ راوند‌رابین کاوه: سخت، سخت، منځنی، منځنی،
    // اسان… نو یو اسان کتاب به هم د لومړي ساعت خانه نیوله. دا هغه
    // څه ماتوي چې ټول ترتیب ورته دی: **سهار ذهن تازه دی.**
    //
    // اوس لومړی **ټول** سخت کتابونه خپل ټول تکرارونه اخلي، بیا
    // منځني، بیا اسان. ځکه چې خانې د ساعت په ترتیب مصرفېږي (لومړی
    // د ټولو ورځو لومړی ساعت، بیا دویم…)، پایله یو پاک ویش دی:
    // سخت → سهار، منځني → منځ، اسان → د ورځې پای.
    //
    // یوه ډلې **دننه** راوند‌رابین پاتې دی، چې دوه سخت کتابونه یو
    // بل پسې پر یوه ساعت ونه لګېږي.
    for (final rank in [0, 1, 2]) {
      final band = ordered
          .where((x) => difficultyRank(x.difficulty) == rank)
          .toList();
      if (band.isEmpty) continue;

      var round = 0;
      var guard = 0;
      while (demand.length < capacity && guard++ < 10000) {
        var added = false;
        for (final x in band) {
          if ((counts[x] ?? 0) > round) {
            demand.add(x);
            added = true;
            if (demand.length >= capacity) break;
          }
        }
        if (!added) break;
        round++;
      }
    }
    return demand;
  }

  /// یو ترتیب ذخیره کوي — **لومړی زاړه خانې پاکوي**.
  ///
  /// که پاکول نه کېدل، یو نوی ترتیب به د زاړه پر سر لیکل شوی و او
  /// هغه خانې چې نوي ترتیب کې تشې دي، به لا هم زاړه درسونه لرلې.
  Future<void> applyPlan(ArrangementPlan plan) async {
    if (plan.isEmpty) return;
    await db.transaction(() async {
      final sections = {for (final c in plan.cells) c.sectionId};
      final days = {for (final c in plan.cells) c.dayOfWeek};
      for (final sec in sections) {
        for (final d in days) {
          await (db.delete(db.timetableEntries)
                ..where((t) => t.sectionId.equals(sec))
                ..where((t) => t.dayOfWeek.equals(d)))
              .go();
        }
      }
      for (final c in plan.cells) {
        await db
            .into(db.timetableEntries)
            .insert(
              TimetableEntriesCompanion.insert(
                sectionId: c.sectionId,
                dayOfWeek: c.dayOfWeek,
                slotId: c.slotId,
                subjectId: c.subjectId,
                teacherId: Value(c.teacherId),
              ),
            );
      }
    });
  }

  /// **یوه خانه بلې ته لېږدول — د موږک په کش کولو.**
  ///
  /// که هدف ډک وي، دواړه سره بدلېږي (سواپ)، نه دا چې یوه ورکه شي.
  ///
  /// **بخش نه بدلېږي.** د یوه ټولګي درس بل ټولګي ته کشول رد کېږي —
  /// ځکه چې د درجه ثانیه قدوري په درجه رابعه کې معنا نه لري، او
  /// یوه ناغلطه کش کولو به یوه ټوله درجه خرابه کړې وه.
  Future<MoveResult> moveEntry({
    required int sectionId,
    required int fromDay,
    required int fromSlotId,
    required int toDay,
    required int toSlotId,
    int? toSectionId,
  }) async {
    if (toSectionId != null && toSectionId != sectionId) {
      return MoveResult.crossSection;
    }
    if (fromDay == toDay && fromSlotId == toSlotId) return MoveResult.ok;

    Future<TimetableEntry?> at(int day, int slot) =>
        (db.select(db.timetableEntries)..where(
              (t) =>
                  t.sectionId.equals(sectionId) &
                  t.dayOfWeek.equals(day) &
                  t.slotId.equals(slot),
            ))
            .getSingleOrNull();

    final src = await at(fromDay, fromSlotId);
    if (src == null) return MoveResult.emptySource;
    final dst = await at(toDay, toSlotId);

    await db.transaction(() async {
      // دواړه لومړی ړنګېږي — که نه، د یوځلي کلي ټکر به دویم
      // لیکل بند کړل.
      await (db.delete(
        db.timetableEntries,
      )..where((t) => t.id.equals(src.id))).go();
      if (dst != null) {
        await (db.delete(
          db.timetableEntries,
        )..where((t) => t.id.equals(dst.id))).go();
      }

      await db
          .into(db.timetableEntries)
          .insert(
            TimetableEntriesCompanion.insert(
              sectionId: sectionId,
              dayOfWeek: toDay,
              slotId: toSlotId,
              subjectId: src.subjectId,
              teacherId: Value(src.teacherId),
              room: Value(src.room),
            ),
          );
      if (dst != null) {
        await db
            .into(db.timetableEntries)
            .insert(
              TimetableEntriesCompanion.insert(
                sectionId: sectionId,
                dayOfWeek: fromDay,
                slotId: fromSlotId,
                subjectId: dst.subjectId,
                teacherId: Value(dst.teacherId),
                room: Value(dst.room),
              ),
            );
      }
    });

    return dst == null ? MoveResult.ok : MoveResult.swapped;
  }

  /// **د ټولو خانو یوه انځور** — د انډو/ریډو لپاره.
  ///
  /// **ولې ټول جدول، نه یوازې بدلون؟** ځکه چې «ځیرک ترتیب» په یوه
  /// کلیک کې څلوېښت خانې بدلوي. د هر بدلون جلا ساتل به پیچلي کوډ
  /// ته اړتیا لرله او یوه هېره شوې قضیه به انډو خرابه کړې وه. یو
  /// بشپړ انځور کوچنی دی (څو سوه کرښې) او هېڅکله نه غلطېږي.
  Future<List<PlannedCell>> snapshot({int? sectionId, bool? daily}) async {
    final rows = await db
        .customSelect(
          'SELECT section_id, day_of_week, slot_id, subject_id, teacher_id '
          'FROM timetable_entries'
          '${sectionId == null ? '' : ' WHERE section_id = ?'}',
          variables: [if (sectionId != null) Variable<int>(sectionId)],
          readsFrom: {db.timetableEntries},
        )
        .get();
    return [
      for (final r in rows)
        if (daily == null ||
            (daily
                ? r.read<int>('day_of_week') == everyDay
                : r.read<int>('day_of_week') != everyDay))
          PlannedCell(
            sectionId: r.read<int>('section_id'),
            dayOfWeek: r.read<int>('day_of_week'),
            slotId: r.read<int>('slot_id'),
            subjectId: r.read<int>('subject_id'),
            teacherId: r.data['teacher_id'] as int?,
          ),
    ];
  }

  /// یو پخوانی انځور بېرته راولي.
  Future<void> restore(
    List<PlannedCell> cells, {
    int? sectionId,
    bool? daily,
  }) async {
    await db.transaction(() async {
      final del = db.delete(db.timetableEntries);
      if (sectionId != null) del.where((t) => t.sectionId.equals(sectionId));
      if (daily != null) {
        del.where(
          (t) => daily
              ? t.dayOfWeek.equals(everyDay)
              : t.dayOfWeek.equals(everyDay).not(),
        );
      }
      await del.go();

      for (final c in cells) {
        await db
            .into(db.timetableEntries)
            .insert(
              TimetableEntriesCompanion.insert(
                sectionId: c.sectionId,
                dayOfWeek: c.dayOfWeek,
                slotId: c.slotId,
                subjectId: c.subjectId,
                teacherId: Value(c.teacherId),
              ),
            );
      }
    });
  }

  // ── د ساعتونو جوړښت ─────────────────────────────────────

  /// **د درسي ساعتونو له سره جوړول** — د ښوونځي د تنظیماتو له مخې.
  ///
  /// **زاړه درسونه څنګه ژغورل کېږي؟** نوي ساعتونه نوي `id`ونه
  /// لري، نو زاړه خانې به بې‌ځایه شوې وې. نو د زاړه او نوي ترتیب
  /// تر منځ د **ځای له مخې** نقشه جوړېږي: زوړ لومړی درسي ساعت →
  /// نوی لومړی، دویم → دویم. که نوی جوړښت لنډ وي، هغه درسونه چې
  /// ځای نه لري، ړنګېږي — او شمېره يې راګرځي، چې کارن پوه شي.
  /// **د هر ساعت خپله اوږدوالی** — که ورکړل شي.
  ///
  /// **ولې دا پکار ده؟** ځکه چې هر ښوونځی یو شان نه دی. ځینې د
  /// قرآن لومړی ساعت اوږد غواړي (۶۰ دقیقې) او پاتې لنډ (۴۵)؛ ځینې
  /// وروستی ساعت لنډوي چې شاګردان ژر کور ته لاړ شي. یوه ثابته
  /// شمېره به يې هېڅ یوه ته نه وه برابره.
  ///
  /// که `perPeriodMinutes` تش وي، ټول ساعتونه `periodMinutes`
  /// اخلي — هغه ساده حالت چې ډېری ښوونځي يې کاروي.
  Future<int> rebuildSlots({
    required String dayStart,
    required int periodsPerDay,
    required int periodMinutes,
    required int breakAfterPeriods,
    required int breakMinutes,
    required int breaksPerDay,
    List<int>? perPeriodMinutes,
  }) async {
    final oldTeaching = (await slots()).where((s) => !s.isBreak).toList();

    final parts = dayStart.split(':');
    var minutes =
        (int.tryParse(parts.first) ?? 7) * 60 +
        (parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0);

    String fmt(int m) =>
        '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';

    return db.transaction(() async {
      // د زاړه ترتیب انځور — د ځای له مخې، نه د id له مخې.
      final oldIndex = {
        for (var i = 0; i < oldTeaching.length; i++) oldTeaching[i].id: i,
      };
      final entries = await db.select(db.timetableEntries).get();

      await db.delete(db.timetableEntries).go();
      await db.delete(db.timeSlots).go();

      final newTeaching = <int>[];
      var order = 0;
      var breaksUsed = 0;

      for (var i = 1; i <= periodsPerDay; i++) {
        final len = minutesFor(
          index: i - 1,
          uniform: periodMinutes,
          perPeriod: perPeriodMinutes,
        );
        newTeaching.add(
          await db
              .into(db.timeSlots)
              .insert(
                TimeSlotsCompanion.insert(
                  name: slotName(i),
                  startTime: fmt(minutes),
                  endTime: fmt(minutes + len),
                  sortOrder: Value(order++),
                ),
              ),
        );
        minutes += len;

        // تفریح د هرو `breakAfterPeriods` ساعتونو وروسته، خو له
        // ټاکل شوې شمېرې زیاته نه — او د ورځې تر پایه هېڅکله نه.
        final due =
            breakAfterPeriods > 0 &&
            i % breakAfterPeriods == 0 &&
            i != periodsPerDay &&
            breaksUsed < breaksPerDay;
        if (due) {
          breaksUsed++;
          await db
              .into(db.timeSlots)
              .insert(
                TimeSlotsCompanion.insert(
                  name: tr('تفریح'),
                  startTime: fmt(minutes),
                  endTime: fmt(minutes + breakMinutes),
                  isBreak: const Value(true),
                  sortOrder: Value(order++),
                ),
              );
          minutes += breakMinutes;
        }
      }

      var dropped = 0;
      for (final e in entries) {
        final idx = oldIndex[e.slotId];
        if (idx == null || idx >= newTeaching.length) {
          dropped++;
          continue;
        }
        await db
            .into(db.timetableEntries)
            .insert(
              TimetableEntriesCompanion.insert(
                sectionId: e.sectionId,
                dayOfWeek: e.dayOfWeek,
                slotId: newTeaching[idx],
                subjectId: e.subjectId,
                teacherId: Value(e.teacherId),
                room: Value(e.room),
              ),
            );
      }
      return dropped;
    });
  }

  /// د یوه ساعت اوږدوالی — یا ګډ، یا خپل.
  ///
  /// یوه ځای ټاکل شوې، ځکه چې مخکتنه، حساب او ذخیره درې واړه يې
  /// کاروي — او که هر یوه خپله پرېکړه کوله، یوه ورځ به يې توپیر
  /// کړی و.
  static int minutesFor({
    required int index,
    required int uniform,
    List<int>? perPeriod,
  }) {
    if (perPeriod == null || index >= perPeriod.length) return uniform;
    final v = perPeriod[index];
    // صفر یا منفي ساعت شتون نه لري — نو ګډې اندازې ته ورګرځي.
    return v > 0 ? v : uniform;
  }

  /// د ورځې د پای وخت — د تنظیماتو له مخې حساب شوی.
  static String computeDayEnd({
    required String dayStart,
    required int periodsPerDay,
    required int periodMinutes,
    required int breakAfterPeriods,
    required int breakMinutes,
    required int breaksPerDay,
    List<int>? perPeriodMinutes,
  }) {
    final parts = dayStart.split(':');
    var m =
        (int.tryParse(parts.first) ?? 7) * 60 +
        (parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0);

    var breaksUsed = 0;
    for (var i = 1; i <= periodsPerDay; i++) {
      m += minutesFor(
        index: i - 1,
        uniform: periodMinutes,
        perPeriod: perPeriodMinutes,
      );
      if (breakAfterPeriods > 0 &&
          i % breakAfterPeriods == 0 &&
          i != periodsPerDay &&
          breaksUsed < breaksPerDay) {
        breaksUsed++;
        m += breakMinutes;
      }
    }
    // له نیمې شپې تېرېدل — یو ښوونځی چې د ماښام کورس ولري.
    m %= 24 * 60;
    return '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';
  }

  Future<void> clearEntry({
    required int sectionId,
    required int dayOfWeek,
    required int slotId,
  }) {
    return (db.delete(db.timetableEntries)
          ..where((t) => t.sectionId.equals(sectionId))
          ..where((t) => t.dayOfWeek.equals(dayOfWeek))
          ..where((t) => t.slotId.equals(slotId)))
        .go();
  }

  Future<(String, String)?> _teacherClash({
    required int teacherId,
    required int dayOfWeek,
    required int slotId,
    required int exceptSectionId,
  }) async {
    final row = await db
        .customSelect(
          '''
SELECT tea.full_name AS teacher_name,
       $sectionLabelSql AS section_label
FROM timetable_entries t
JOIN teachers tea ON tea.id = t.teacher_id
JOIN sections sec ON sec.id = t.section_id
JOIN grades g ON g.id = sec.grade_id
WHERE t.teacher_id = ? AND t.day_of_week = ? AND t.slot_id = ?
  AND t.section_id <> ?
LIMIT 1
''',
          variables: [
            Variable<int>(teacherId),
            Variable<int>(dayOfWeek),
            Variable<int>(slotId),
            Variable<int>(exceptSectionId),
          ],
          readsFrom: {db.timetableEntries, db.teachers, db.sections, db.grades},
        )
        .getSingleOrNull();

    return row == null
        ? null
        : (row.read<String>('teacher_name'), row.read<String>('section_label'));
  }

  Future<String?> _roomClash({
    required String room,
    required int dayOfWeek,
    required int slotId,
    required int exceptSectionId,
  }) async {
    final row = await db
        .customSelect(
          '''
SELECT $sectionLabelSql AS section_label
FROM timetable_entries t
JOIN sections sec ON sec.id = t.section_id
JOIN grades g ON g.id = sec.grade_id
WHERE t.room = ? AND t.day_of_week = ? AND t.slot_id = ?
  AND t.section_id <> ?
LIMIT 1
''',
          variables: [
            Variable<String>(room),
            Variable<int>(dayOfWeek),
            Variable<int>(slotId),
            Variable<int>(exceptSectionId),
          ],
          readsFrom: {db.timetableEntries, db.sections, db.grades},
        )
        .getSingleOrNull();

    return row?.read<String>('section_label');
  }

  /// د یوه استاد اونیز جدول — «زه چېرې او کله یم؟».
  Future<List<({int day, TimeSlot slot, String subject, String section})>>
  teacherSchedule(int teacherId) async {
    final rows = await db
        .customSelect(
          '''
SELECT t.day_of_week AS day, t.slot_id AS slot_id,
       sub.name AS subject,
       $sectionLabelSql AS section
FROM timetable_entries t
JOIN subjects sub ON sub.id = t.subject_id
JOIN sections sec ON sec.id = t.section_id
JOIN grades g ON g.id = sec.grade_id
WHERE t.teacher_id = ?
''',
          variables: [Variable<int>(teacherId)],
          readsFrom: {db.timetableEntries, db.subjects, db.sections, db.grades},
        )
        .get();

    final allSlots = {for (final s in await slots()) s.id: s};
    final out = <({int day, TimeSlot slot, String subject, String section})>[];
    for (final r in rows) {
      final slot = allSlots[r.read<int>('slot_id')];
      if (slot == null) continue;
      out.add((
        day: r.read<int>('day'),
        slot: slot,
        subject: r.read<String>('subject'),
        section: r.read<String>('section'),
      ));
    }
    out.sort((a, b) {
      final d = a.day.compareTo(b.day);
      return d != 0 ? d : a.slot.sortOrder.compareTo(b.slot.sortOrder);
    });
    return out;
  }

  /// د ټول ښوونځي ټکرونه — که مهالویش له بهر څخه راوړل شوی وي.
  Future<List<TimetableConflict>> conflicts() async {
    final rows = await db
        .customSelect(
          '''
SELECT t.teacher_id AS teacher_id, t.day_of_week AS day,
       t.slot_id AS slot_id,
       tea.full_name AS teacher_name,
       sl.name AS slot_name,
       GROUP_CONCAT($sectionLabelSql, ' / ') AS sections,
       COUNT(*) AS c
FROM timetable_entries t
JOIN teachers tea ON tea.id = t.teacher_id
JOIN sections sec ON sec.id = t.section_id
JOIN grades g ON g.id = sec.grade_id
JOIN time_slots sl ON sl.id = t.slot_id
WHERE t.teacher_id IS NOT NULL
GROUP BY t.teacher_id, t.day_of_week, t.slot_id
HAVING c > 1
ORDER BY t.day_of_week, sl.sort_order
''',
          readsFrom: {
            db.timetableEntries,
            db.teachers,
            db.sections,
            db.grades,
            db.timeSlots,
          },
        )
        .get();

    return rows
        .map(
          (r) => TimetableConflict(
            teacherId: r.read<int>('teacher_id'),
            teacherName: r.read<String>('teacher_name'),
            dayOfWeek: r.read<int>('day'),
            slotId: r.read<int>('slot_id'),
            slotName: r.read<String>('slot_name'),
            sections: (r.read<String>('sections')).split(' / '),
          ),
        )
        .toList();
  }

  /// د یوه استاد اونیز بار — د عادلانه ویش لپاره.
  Future<Map<int, int>> teacherLoads() async {
    final rows = await db
        .customSelect(
          'SELECT teacher_id, COUNT(*) AS c FROM timetable_entries '
          'WHERE teacher_id IS NOT NULL GROUP BY teacher_id',
          readsFrom: {db.timetableEntries},
        )
        .get();
    return {for (final r in rows) r.read<int>('teacher_id'): r.read<int>('c')};
  }
}
