import 'package:drift/drift.dart';

import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;

/// یو درس چې استاد يې نن نشته.
class UncoveredLesson {
  final int entryId;
  final int slotId;
  final String slotName;
  final String time;
  final String subject;
  final String section;
  final int? substituteId;
  final String? substituteName;

  /// وزګار استادان، تر ټولو مناسب لومړی.
  final List<SubCandidate> candidates;

  const UncoveredLesson({
    required this.entryId,
    required this.slotId,
    required this.slotName,
    required this.time,
    required this.subject,
    required this.section,
    required this.candidates,
    this.substituteId,
    this.substituteName,
  });
  bool get covered => substituteId != null;
}

class SubCandidate {
  final int teacherId;
  final String name;

  /// هماغه کتاب/فن تدریسوي؟
  final bool sameSubject;

  /// نن څو درسونه لري (عوضي هم پکې).
  final int lessonsToday;
  const SubCandidate({
    required this.teacherId,
    required this.name,
    required this.sameSubject,
    required this.lessonsToday,
  });
}

class AbsentTeacher {
  final int id;
  final String name;

  /// `absent` | `leave` | `manual`
  final String reason;
  final List<UncoveredLesson> lessons;
  const AbsentTeacher({
    required this.id,
    required this.name,
    required this.reason,
    required this.lessons,
  });
  int get uncovered => lessons.where((l) => !l.covered).length;
}

/// **عوضي استاد** — «مولوي صاحب نن نشته، د هغه ټولګي ته څوک ځي؟»
///
/// غیرحاضر استادان د استادانو له حاضرۍ پخپله راځي. وړاندیز د درېیو
/// شرطونو له مخې: په همدې ساعت وزګار، پخپله حاضر، او غوره دا چې هماغه
/// مضمون تدریسوي. بیا د لږ بار لرونکی مخکې.
class SubstitutionRepository {
  final AppDatabase db;
  SubstitutionRepository(this.db);

  /// [manual]: هغه استادان چې مدیر يې په لاس «نشته» بولي — مخکې له
  /// دې چې د استادانو حاضري واخیستل شي.
  Future<List<AbsentTeacher>> dayPlan(
    DateTime date, {
    Set<int> manual = const {},
  }) async {
    final day = dateOnly(date);

    final absent = <int, String>{};
    for (final r
        in await db
            .customSelect(
              "SELECT person_id AS id, status FROM $staffDaySql "
              "WHERE person_kind = 'teacher' AND date = ? "
              "AND status IN ('absent','leave')",
              variables: [Variable<DateTime>(day)],
              readsFrom: {db.staffAttendances},
            )
            .get()) {
      absent[r.read<int>('id')] = r.read<String>('status');
    }
    // هغه چې په لاس ټاکل شوي، یا نن لا عوضي لري.
    for (final id in manual) {
      absent.putIfAbsent(id, () => 'manual');
    }
    final subs = await (db.select(
      db.substitutions,
    )..where((s) => s.date.equals(day))).get();
    for (final s in subs) {
      absent.putIfAbsent(s.absentTeacherId, () => 'manual');
    }
    if (absent.isEmpty) return const [];

    final teachers = {
      for (final t
          in await (db.select(db.teachers)
                ..where((t) => t.deletedAt.isNull())
                ..where((t) => t.status.equals('active')))
              .get())
        t.id: t,
    };

    // د ورځې ټول درسونه — د اونیز (weekday) او ورځني (0) دواړو.
    final entries = await db
        .customSelect(
          '''
SELECT t.id AS id, t.teacher_id AS tid, t.slot_id AS slot, sl.name AS sname,
       sl.start_time AS st, sl.end_time AS et, sl.sort_order AS ord,
       sub.name AS fan, COALESCE(NULLIF(sub.book,''), sub.name) AS title,
       $sectionLabelSql AS label
FROM timetable_entries t
JOIN time_slots sl ON sl.id = t.slot_id
JOIN subjects sub ON sub.id = t.subject_id
JOIN sections sec ON sec.id = t.section_id
JOIN grades g ON g.id = sec.grade_id
JOIN academic_years y ON y.id = sec.academic_year_id AND y.is_current = 1
WHERE t.day_of_week IN (0, ?) AND t.teacher_id IS NOT NULL
ORDER BY sl.sort_order
''',
          variables: [Variable<int>(day.weekday)],
          readsFrom: {
            db.timetableEntries,
            db.timeSlots,
            db.subjects,
            db.sections,
            db.grades,
            db.academicYears,
          },
        )
        .get();

    final busy = <int, Set<int>>{}; // ساعت ← بوخت استادان
    final load = <int, int>{};
    final fans = <int, Set<String>>{}; // استاد ← مضامین يې
    for (final e in entries) {
      final tid = e.read<int>('tid');
      fans.putIfAbsent(tid, () => {}).add(e.read<String>('fan'));
      if (absent.containsKey(tid)) continue;
      busy.putIfAbsent(e.read<int>('slot'), () => {}).add(tid);
      load[tid] = (load[tid] ?? 0) + 1;
    }
    final byEntry = {for (final s in subs) s.entryId: s};
    final slotOf = {
      for (final e in entries) e.read<int>('id'): e.read<int>('slot'),
    };
    for (final s in subs) {
      final slot = slotOf[s.entryId];
      if (slot == null) continue;
      busy.putIfAbsent(slot, () => {}).add(s.substituteTeacherId);
      load[s.substituteTeacherId] = (load[s.substituteTeacherId] ?? 0) + 1;
    }

    final out = <AbsentTeacher>[];
    for (final a in absent.entries) {
      final t = teachers[a.key];
      if (t == null) continue;
      final lessons = <UncoveredLesson>[];
      for (final e in entries.where((e) => e.read<int>('tid') == a.key)) {
        final id = e.read<int>('id');
        final slot = e.read<int>('slot');
        final fan = e.read<String>('fan');
        final sub = byEntry[id];
        final candidates =
            <SubCandidate>[
              for (final c in teachers.values)
                if (!absent.containsKey(c.id) &&
                    (!(busy[slot]?.contains(c.id) ?? false) ||
                        sub?.substituteTeacherId == c.id))
                  SubCandidate(
                    teacherId: c.id,
                    name: c.fullName,
                    sameSubject:
                        (fans[c.id]?.contains(fan) ?? false) ||
                        (c.specialization ?? '').contains(fan),
                    lessonsToday: load[c.id] ?? 0,
                  ),
            ]..sort((x, y) {
              if (x.sameSubject != y.sameSubject) return x.sameSubject ? -1 : 1;
              final l = x.lessonsToday.compareTo(y.lessonsToday);
              return l != 0 ? l : x.name.compareTo(y.name);
            });
        lessons.add(
          UncoveredLesson(
            entryId: id,
            slotId: slot,
            slotName: e.read<String>('sname'),
            time: '${e.read<String>('st')}–${e.read<String>('et')}',
            subject: e.read<String>('title'),
            section: e.read<String>('label'),
            candidates: candidates,
            substituteId: sub?.substituteTeacherId,
            substituteName: sub == null
                ? null
                : teachers[sub.substituteTeacherId]?.fullName ?? '—',
          ),
        );
      }
      out.add(
        AbsentTeacher(
          id: a.key,
          name: t.fullName,
          reason: a.value,
          lessons: lessons,
        ),
      );
    }
    out.sort((a, b) => b.uncovered.compareTo(a.uncovered));
    return out;
  }

  Future<void> assign({
    required DateTime date,
    required int entryId,
    required int absentTeacherId,
    required int substituteTeacherId,
    required Actor by,
  }) async {
    final row = SubstitutionsCompanion.insert(
      date: dateOnly(date),
      entryId: entryId,
      absentTeacherId: absentTeacherId,
      substituteTeacherId: substituteTeacherId,
      createdByUserId: Value(by.id == 0 ? null : by.id),
    );
    await db
        .into(db.substitutions)
        .insert(
          row,
          onConflict: DoUpdate(
            (_) => row,
            target: [db.substitutions.date, db.substitutions.entryId],
          ),
        );
  }

  Future<void> clear(DateTime date, int entryId) =>
      (db.delete(db.substitutions)
            ..where((s) => s.date.equals(dateOnly(date)))
            ..where((s) => s.entryId.equals(entryId)))
          .go();

  /// ټولې خالي کرښې پخپله ډکوي — له هرې بدلونې وروسته پلان نوی کېږي،
  /// نو یو استاد په یوه ساعت کې دوه ځایه نه ټاکل کېږي.
  Future<int> autoAssign(
    DateTime date, {
    Set<int> manual = const {},
    required Actor by,
  }) async {
    var n = 0;
    while (true) {
      final plan = await dayPlan(date, manual: manual);
      ({AbsentTeacher t, UncoveredLesson l})? next;
      for (final t in plan) {
        for (final l in t.lessons) {
          if (!l.covered && l.candidates.isNotEmpty) {
            next = (t: t, l: l);
            break;
          }
        }
        if (next != null) break;
      }
      if (next == null) return n;
      await assign(
        date: date,
        entryId: next.l.entryId,
        absentTeacherId: next.t.id,
        substituteTeacherId: next.l.candidates.first.teacherId,
        by: by,
      );
      n++;
    }
  }

  /// څو درسونه نن بې‌استاده پاتې دي — د ډاشبورډ لپاره.
  Future<int> uncoveredCount(DateTime date) async =>
      (await dayPlan(date)).fold<int>(0, (a, t) => a + t.uncovered);
}
