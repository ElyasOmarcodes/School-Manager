import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:image/image.dart' as img;

import '../core/config/modules.dart';
import '../core/utils/calendars.dart';
import '../data/db/database.dart';
import '../data/repositories/academic_repository.dart' show weekendSet;
import '../data/repositories/actor.dart';
import '../data/repositories/attendance_repository.dart';
import '../data/repositories/cash_repository.dart';
import '../data/repositories/event_repository.dart';
import '../data/repositories/exam_repository.dart';
import '../data/repositories/fee_repository.dart';
import '../data/repositories/hifz_repository.dart';
import '../data/repositories/holiday_repository.dart';
import '../data/repositories/leave_repository.dart';
import '../data/repositories/message_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../data/repositories/timetable_repository.dart';
import '../data/repositories/user_repository.dart';

/// **د پاکټونو منځپانګه** — هغه څه چې د هر کس تلیفون يې ویني.
///
/// قاعده: دلته یوازې *معلومات* راځي، نه جملې. «غیرحاضر»، «نه دی ورکړل
/// شوی»، د میاشتو نومونه… تلیفون يې په خپله ژبه لیکي. نېټې میلادي ISO دي
/// او تلیفون يې د ښوونځي په کلیز ښیي.
///
/// یو `ParcelMaker` د یوې جوړونې لپاره دی: هغه پوښتنې چې د ډېرو کورونو
/// ترمنځ ګډې دي (د ټولګي پایلې، مهالویش، رخصتۍ) یو ځل کېږي.
class ParcelMaker {
  final AppDatabase db;
  final DateTime now;
  ParcelMaker(this.db, {required this.now});

  late final DateTime today = dateOnly(now);
  late final Future<School> school = db.select(db.schools).getSingle();
  late final Future<Set<String>> _off = school.then(disabledModulesOf);
  late final _exams = ExamRepository(db);
  final _boards = <String, Future<Map<int, StudentResult>>>{};
  final _tables = <int, Future<Object>>{};
  Future<Object>? _calendarPart;
  Future<Object?>? _logo;

  Future<bool> _on(String module) async => !(await _off).contains(module);

  // ═════════════════════════════════════════════════════════
  //  والدین
  // ═════════════════════════════════════════════════════════

  static const _perChild = ['att', 'res', 'fee', 'tt', 'hifz', 'pic'];

  /// هغه برخې چې دا کور يې باید ولري.
  Future<List<String>> parentParts(int guardianId) async {
    final ids = await childrenOf(guardianId);
    return [
      'head',
      'msg',
      'leave',
      'cal',
      for (final id in ids)
        for (final p in _perChild) '$p:$id',
    ];
  }

  Future<List<int>> childrenOf(int guardianId) async => [
    for (final r
        in await db
            .customSelect(
              'SELECT s.id FROM student_guardians sg '
              'JOIN students s ON s.id = sg.student_id AND s.deleted_at IS NULL '
              "WHERE sg.guardian_id = ? AND s.status = 'active' "
              'ORDER BY s.first_name, s.id',
              variables: [Variable<int>(guardianId)],
            )
            .get())
      r.read<int>('id'),
  ];

  Future<Object?> parentPart(int guardianId, String part) async {
    final (name, id) = switch (part.split(':')) {
      [final n, final i] => (n, int.parse(i)),
      _ => (part, 0),
    };
    return switch (name) {
      'head' => _head(guardianId),
      'msg' => _messages(guardianId),
      'leave' => await _on('leave') ? _leaves(guardianId) : null,
      'cal' => _calendarPart ??= _calendar(),
      'att' => await _on('attendance') ? _attendance(id) : null,
      'res' => await _on('exams') ? _results(id) : null,
      'fee' => await _on('fees') ? _fees(id) : null,
      'tt' => await _on('timetable') ? _timetable(id) : null,
      'hifz' => await _on('hifz') ? _hifz(id) : null,
      'pic' => _picture(id),
      _ => null,
    };
  }

  Future<Map<String, Object?>> _schoolHead() async {
    final s = await school;
    return {
      'name': s.name,
      'kind': s.kind,
      'phone': s.phone,
      'address': s.address,
      'cal': calendarKey(activeCalendarSystem ?? CalendarSystem.jalali),
      'weekend': weekendSet(s.weekendDays).toList()..sort(),
      'logo': await (_logo ??= _thumbnail(s.logoPath, 160, png: true)),
    };
  }

  Future<Object?> _head(int guardianId) async {
    final g = await (db.select(
      db.guardians,
    )..where((g) => g.id.equals(guardianId))).getSingleOrNull();
    if (g == null) return null;
    final rows = await db
        .customSelect(
          '''
SELECT s.id, s.admission_no, s.first_name, s.last_name, s.father_name,
       $sectionLabelSql AS class_name
FROM student_guardians sg
JOIN students s ON s.id = sg.student_id AND s.deleted_at IS NULL
LEFT JOIN enrollments e ON e.student_id = s.id AND e.is_active = 1
LEFT JOIN sections sec ON sec.id = e.section_id
LEFT JOIN grades g ON g.id = sec.grade_id
WHERE sg.guardian_id = ? AND s.status = 'active'
ORDER BY s.first_name, s.id
''',
          variables: [Variable<int>(guardianId)],
        )
        .get();
    final off = await _off;
    return {
      'school': await _schoolHead(),
      'me': {'name': g.fullName, 'relation': g.relation, 'phone': g.phone},
      'on': [
        for (final m in [
          'attendance',
          'exams',
          'fees',
          'timetable',
          'hifz',
          'leave',
        ])
          if (!off.contains(m)) m,
      ],
      'children': [
        for (final r in rows)
          {
            'id': r.read<int>('id'),
            'no': r.read<String>('admission_no'),
            'name': _name(r.data),
            'father': r.data['father_name'],
            'class': r.data['class_name'],
          },
      ],
    };
  }

  /// د روان او تېر کال حاضري (تر ۱۳ میاشتو).
  Future<Object?> _attendance(int studentId) async {
    final rows = await db
        .customSelect(
          'SELECT date, status, check_in_at, check_out_at FROM attendances '
          'WHERE student_id = ? AND $officialDay AND date >= ? ORDER BY date',
          variables: [
            Variable<int>(studentId),
            Variable<DateTime>(DateTime(today.year - 1, today.month - 1, 1)),
          ],
        )
        .get();
    return {
      'days': [
        for (final r in rows)
          [
            _iso(sqlDate(r.data['date'])!),
            r.read<String>('status'),
            _clock(sqlDate(r.data['check_in_at'])),
            _clock(sqlDate(r.data['check_out_at'])),
          ],
      ],
    };
  }

  /// یوازې **خپرې شوې** ازموینې: د نیمګړې نمرې لیدل کور اندېښمن کوي.
  Future<Object?> _results(int studentId) async {
    final rows = await db
        .customSelect(
          '''
SELECT DISTINCT e.id, e.academic_year_id AS y, e.exam_type AS t,
  (SELECT en.section_id FROM enrollments en WHERE en.student_id = ?1
     AND en.academic_year_id = e.academic_year_id
     ORDER BY en.is_active DESC, en.id DESC LIMIT 1) AS section_id
FROM exams e
JOIN exam_subjects es ON es.exam_id = e.id
JOIN marks m ON m.exam_subject_id = es.id AND m.student_id = ?1
WHERE e.deleted_at IS NULL AND e.is_published = 1
ORDER BY e.starts_on DESC LIMIT 16
''',
          variables: [Variable<int>(studentId)],
        )
        .get();
    final items = <Object>[];
    // د کال پایله: دواړه رسمي ازموینې خپرې شوې.
    final official = <int, Map<String, int>>{};
    for (final r in rows) {
      final section = r.data['section_id'] as int?;
      if (section == null) continue;
      final id = r.read<int>('id');
      if (const {'midterm', 'final'}.contains(r.data['t'])) {
        (official[r.read<int>('y')] ??= {})[r.read<String>('t')] = id;
      }
      final result = (await _board([id], section))[studentId];
      final exam = await _exams.byId(id);
      if (result == null || exam == null) continue;
      items.add(
        _result(
          result,
          name: exam.name,
          type: exam.examType,
          on: exam.startsOn,
        ),
      );
    }
    for (final e in official.entries) {
      if (e.value.length < 2) continue;
      final ids = [e.value['midterm']!, e.value['final']!];
      final section = rows
          .firstWhere((r) => r.data['id'] == ids.last)
          .read<int>('section_id');
      final result = (await _board(ids, section))[studentId];
      final last = await _exams.byId(ids.last);
      final year = await (db.select(
        db.academicYears,
      )..where((y) => y.id.equals(e.key))).getSingleOrNull();
      if (result == null || last == null) continue;
      items.insert(
        0,
        _result(result, name: year?.label ?? '', type: 'year', on: last.endsOn),
      );
    }
    return {'items': items};
  }

  Future<Map<int, StudentResult>> _board(List<int> exams, int section) =>
      _boards['${exams.join(',')}/$section'] ??= _exams
          .board(exams, filter: ResultFilter(sectionId: section))
          .then((b) => {for (final r in b.rows) r.student.id: r});

  Map<String, Object?> _result(
    StudentResult r, {
    required String name,
    required String type,
    required DateTime on,
  }) => {
    'name': name,
    'type': type,
    'on': _iso(on),
    'got': r.obtainedTotal,
    'full': r.fullTotal,
    'percent': (r.percent * 10).round() / 10,
    'rank': r.rank,
    'of': r.outOf,
    'outcome': r.outcome.name,
    'subjects': [
      for (final s in r.subjects)
        [
          s.subjectName,
          s.isEntered && !s.isAbsent ? s.obtained : null,
          s.fullMark,
          s.passMark,
          if (s.isAbsent) 1 else 0,
        ],
    ],
  };

  Future<Object?> _fees(int studentId) async {
    final bills = await FeeRepository(db).ofStudent(studentId);
    final pays = await db
        .customSelect(
          'SELECT p.paid_on, p.amount, p.receipt_no, t.name '
          'FROM fee_payments p JOIN fee_invoices i ON i.id = p.invoice_id '
          'JOIN fee_types t ON t.id = i.fee_type_id WHERE i.student_id = ? '
          'ORDER BY p.paid_on DESC, p.id DESC LIMIT 40',
          variables: [Variable<int>(studentId)],
        )
        .get();
    return {
      'bills': [
        for (final b in bills.take(60))
          {
            'name': b.feeName,
            'period': b.invoice.period,
            'amount': b.invoice.amount,
            'discount': b.invoice.discount,
            'paid': b.paid,
            'due': _iso(b.invoice.dueDate),
            'status': b.invoice.status,
          },
      ],
      'pays': [
        for (final p in pays)
          {
            'on': _iso(sqlDate(p.data['paid_on'])!),
            'amount': p.read<int>('amount'),
            'no': p.read<String>('receipt_no'),
            'name': p.read<String>('name'),
          },
      ],
    };
  }

  Future<Object?> _timetable(int studentId) async {
    final row = await db
        .customSelect(
          'SELECT section_id FROM enrollments WHERE student_id = ? '
          'AND is_active = 1 ORDER BY id DESC LIMIT 1',
          variables: [Variable<int>(studentId)],
        )
        .getSingleOrNull();
    if (row == null) return null;
    final section = row.read<int>('section_id');
    return _tables[section] ??= _table(section);
  }

  Future<Object> _table(int section) async {
    final slots = await TimetableRepository(db).slots();
    final daily = (await school).timetableMode == 'daily';
    final rows = await db
        .customSelect(
          'SELECT e.day_of_week AS d, e.slot_id AS s, e.room, '
          "COALESCE(NULLIF(TRIM(sub.book), ''), sub.name) AS name, "
          't.full_name AS teacher FROM timetable_entries e '
          'JOIN subjects sub ON sub.id = e.subject_id '
          'LEFT JOIN teachers t ON t.id = e.teacher_id '
          'WHERE e.section_id = ? AND e.day_of_week ${daily ? '= 0' : '<> 0'} '
          'ORDER BY e.day_of_week, e.slot_id',
          variables: [Variable<int>(section)],
        )
        .get();
    return {
      'daily': daily,
      'slots': [
        for (final s in slots)
          [s.id, s.name, s.startTime, s.endTime, if (s.isBreak) 1 else 0],
      ],
      'cells': [
        for (final r in rows)
          [
            r.data['d'],
            r.data['s'],
            r.data['name'],
            r.data['teacher'],
            r.data['room'],
          ],
      ],
    };
  }

  Future<Object?> _hifz(int studentId) async {
    final repo = HifzRepository(db);
    final p = await repo.profile(studentId);
    if (p == null) return null;
    final list = await repo.history(studentId, limit: 40);
    return {
      'done': parseParas(p.doneParas).toList()..sort(),
      'target': p.targetPages,
      'records': [
        for (final r in list)
          {
            'on': _iso(r.date),
            'kind': r.kind,
            'para': r.para,
            'from': r.fromPage,
            'to': r.toPage,
            'surah': r.surah,
            'grade': r.grade,
            'mistakes': r.mistakes,
          },
      ],
    };
  }

  Future<Object?> _messages(int guardianId) async => {
    'items': [
      for (final m in await MessageRepository(db).inboxFor(guardianId))
        {
          'id': m.id,
          'kind': m.kind,
          'body': m.body,
          'at': m.createdAt.toUtc().toIso8601String(),
          'read': m.status == 'read',
          'child': m.studentId,
        },
    ],
  };

  Future<Object?> _leaves(int guardianId) async {
    final rows = await db
        .customSelect(
          'SELECT l.* FROM leave_requests l JOIN student_guardians sg '
          'ON sg.student_id = l.student_id AND sg.guardian_id = ? '
          'ORDER BY l.created_at DESC, l.id DESC LIMIT 40',
          variables: [Variable<int>(guardianId)],
        )
        .get();
    return {
      'items': [
        for (final l in rows.map((r) => db.leaveRequests.map(r.data)))
          {
            'id': l.id,
            'child': l.studentId,
            'type': l.reasonType,
            'text': l.reasonText,
            'from': _iso(l.fromDate),
            'to': _iso(l.toDate),
            'status': l.status,
            'note': l.decisionNote,
            'via': l.requestedVia,
          },
      ],
    };
  }

  /// رخصتۍ او پېښې: له تېرې میاشتې تر راتلونکو شپږو.
  Future<Object> _calendar() async {
    final from = DateTime(today.year, today.month - 1, today.day);
    final to = DateTime(today.year, today.month + 6, today.day);
    final out = <Map<String, Object?>>[];
    for (final h in await HolidayRepository(db).between(from, to)) {
      if (!h.isAnnual) {
        out.add(_day(h.name, h.fromDate, h.toDate, h.kind, off: true));
        continue;
      }
      // کلنۍ رخصتي: یوازې هغه کال چې پکې راځي.
      for (var y = from.year - 1; y <= to.year; y++) {
        final a = DateTime(y, h.fromDate.month, h.fromDate.day);
        var b = DateTime(y, h.toDate.month, h.toDate.day);
        if (b.isBefore(a)) b = DateTime(y + 1, b.month, b.day);
        if (b.isBefore(from) || a.isAfter(to)) continue;
        out.add(_day(h.name, a, b, h.kind, off: true));
      }
    }
    for (final e in await EventRepository(db).between(from, to)) {
      out.add({
        ..._day(e.title, e.date, e.date, e.kind, off: false),
        'time': e.time,
        'place': e.place,
        'note': e.note,
      });
    }
    out.sort((a, b) => '${a['from']}'.compareTo('${b['from']}'));
    return {'items': out};
  }

  Map<String, Object?> _day(
    String name,
    DateTime from,
    DateTime to,
    String kind, {
    required bool off,
  }) => {
    'name': name,
    'from': _iso(from),
    'to': _iso(to),
    'kind': kind,
    'off': off,
  };

  Future<Object?> _picture(int studentId) async {
    final row = await db
        .customSelect(
          'SELECT photo_path AS p FROM students WHERE id = ?',
          variables: [Variable<int>(studentId)],
        )
        .getSingleOrNull();
    final jpg = await _thumbnail(row?.data['p'] as String?, 220);
    return jpg == null ? null : {'jpg': jpg};
  }

  // ═════════════════════════════════════════════════════════
  //  مدیر
  // ═════════════════════════════════════════════════════════

  static const managerParts = [
    'head',
    'cal',
    'day',
    'abs',
    'trend',
    'leave',
    'noti',
    'sent',
    'dir',
    'cash',
  ];

  Future<Object?> managerPart(AppUser user, String part) async {
    final may = Permissions.of(user);
    final att = may.canView('attendance') && await _on('attendance');
    return switch (part) {
      'head' => {
        'school': await _schoolHead(),
        'me': {'name': user.fullName, 'role': user.role},
        'can': [
          if (att) 'attendance',
          if (may.canView('students')) 'students',
          if (may.canView('leave') && await _on('leave')) 'leave',
          if (may.can('leave', Perm.edit)) 'leave.decide',
          if (may.canView('messages')) 'messages',
          if (may.can('messages', Perm.create)) 'messages.send',
          if (may.canView('cash')) 'cash',
        ],
      },
      'cal' => _calendarPart ??= _calendar(),
      'day' => att ? _today() : null,
      'abs' => att ? _absent() : null,
      'trend' => att ? _trend() : null,
      'leave' =>
        may.canView('leave') && await _on('leave') ? _pendingLeaves() : null,
      'noti' => _notifications(),
      'sent' => may.canView('messages') ? _sent() : null,
      'dir' => may.canView('students') ? _directory() : null,
      'cash' => may.canView('cash') && await _on('cash') ? _cash() : null,
      _ => null,
    };
  }

  Future<Object> _today() async {
    final s = await AttendanceRepository(db).summary(today);
    final off = await HolidayRepository(db).on(today);
    final rows = await db
        .customSelect(
          '''
SELECT sec.id, $sectionLabelSql AS name, COUNT(DISTINCT st.id) AS total,
  SUM(a.status IN ('present', 'late')) AS present,
  SUM(a.status = 'absent') AS absent, SUM(a.status = 'leave') AS leave
FROM sections sec
JOIN grades g ON g.id = sec.grade_id
JOIN enrollments e ON e.section_id = sec.id AND e.is_active = 1
JOIN students st ON st.id = e.student_id AND st.deleted_at IS NULL AND st.status = 'active'
LEFT JOIN attendances a ON a.student_id = st.id AND a.date = ? AND a.$officialDay
WHERE ${currentYearSql('sec')}
GROUP BY sec.id ORDER BY g.sort_order, g.id, sec.name
''',
          variables: [Variable<DateTime>(today)],
        )
        .get();
    final staff = await db
        .customSelect(
          "SELECT COUNT(*) AS n, SUM(status IN ('present', 'late')) AS p "
          'FROM $staffDaySql x WHERE x.date = ?',
          variables: [Variable<DateTime>(today)],
        )
        .getSingle();
    return {
      'on': _iso(today),
      'holiday': off?.name,
      'weekend': weekendSet((await school).weekendDays).contains(today.weekday),
      'total': s.total,
      'present': s.present,
      'late': s.late,
      'absent': s.absent,
      'leave': s.onLeave,
      'staff': [staff.data['p'] ?? 0, staff.data['n'] ?? 0],
      'classes': [
        for (final r in rows)
          [
            r.data['id'],
            r.data['name'],
            r.data['total'],
            r.data['present'] ?? 0,
            r.data['absent'] ?? 0,
            r.data['leave'] ?? 0,
          ],
      ],
    };
  }

  Future<Object> _absent() async {
    final rows = await AttendanceRepository(db).absentees(today);
    final told = {
      for (final r
          in await db
              .customSelect(
                'SELECT student_id FROM attendances WHERE date = ? '
                'AND $officialDay AND parent_notified = 1',
                variables: [Variable<DateTime>(today)],
              )
              .get())
        r.read<int>('student_id'),
    };
    final phones = await _phones();
    return {
      'on': _iso(today),
      'items': [
        for (final a in rows)
          {
            'id': a.student.id,
            'name': _full(a.student.firstName, a.student.lastName),
            'father': a.student.fatherName,
            'class': a.className,
            'month': a.monthlyAbsences,
            'phone': phones[a.student.id],
            'told': told.contains(a.student.id),
          },
      ],
    };
  }

  /// د هر شاګرد د اصلي سرپرست شمېره.
  Future<Map<int, String>> _phones() async {
    final out = <int, String>{};
    for (final r
        in await db
            .customSelect(
              'SELECT sg.student_id AS s, g.phone AS p FROM student_guardians sg '
              "JOIN guardians g ON g.id = sg.guardian_id AND TRIM(COALESCE(g.phone, '')) <> '' "
              'ORDER BY sg.is_primary DESC, g.id',
            )
            .get()) {
      out.putIfAbsent(r.read<int>('s'), () => r.read<String>('p'));
    }
    return out;
  }

  Future<Object> _trend() async {
    final rows = await db
        .customSelect(
          'SELECT date, '
          "SUM(status IN ('present', 'late')) AS p, "
          "SUM(status = 'absent') AS a, SUM(status = 'leave') AS l "
          'FROM attendances WHERE $officialDay AND date >= ? '
          'GROUP BY date ORDER BY date DESC LIMIT 14',
          variables: [
            Variable<DateTime>(today.subtract(const Duration(days: 30))),
          ],
        )
        .get();
    return {
      'days': [
        for (final r in rows.reversed)
          [
            _iso(sqlDate(r.data['date'])!),
            r.data['p'],
            r.data['a'],
            r.data['l'],
          ],
      ],
    };
  }

  Future<Object> _pendingLeaves() async {
    final repo = LeaveRepository(db);
    final phones = await _phones();
    final items = [
      ...(await repo.list(status: 'pending', limit: 60)).items,
      ...(await repo.list(status: 'approved', limit: 15)).items,
      ...(await repo.list(status: 'rejected', limit: 15)).items,
    ];
    return {
      'items': [
        for (final l in items)
          {
            'id': l.request.id,
            'student': l.request.studentId,
            'name': _full(l.student.firstName, l.student.lastName),
            'father': l.student.fatherName,
            'class': l.className,
            'phone': phones[l.request.studentId],
            'type': l.request.reasonType,
            'text': l.request.reasonText,
            'from': _iso(l.request.fromDate),
            'to': _iso(l.request.toDate),
            'status': l.request.status,
            'note': l.request.decisionNote,
          },
      ],
    };
  }

  Future<Object> _notifications() async => {
    'items': [
      for (final n in await NotificationRepository(db).inbox(limit: 40))
        {
          'id': n.id,
          'kind': n.kind,
          'title': n.title,
          'body': n.body,
          'at': n.updatedAt.toUtc().toIso8601String(),
          'read': n.readAt != null,
          'done': n.actedAt != null,
        },
    ],
  };

  Future<Object> _sent() async {
    final rows = await db
        .customSelect(
          'SELECT MIN(created_at) AS at, kind, MIN(body) AS body, '
          "COUNT(*) AS n, SUM(status = 'read') AS seen, "
          "SUM(status = 'failed') AS bad, MIN(to_name) AS who FROM messages "
          "GROUP BY COALESCE(batch_id, 'm' || id) ORDER BY at DESC LIMIT 40",
        )
        .get();
    return {
      'items': [
        for (final r in rows)
          {
            'at': sqlDate(r.data['at'])!.toUtc().toIso8601String(),
            'kind': r.data['kind'],
            'body': r.data['body'],
            'n': r.data['n'],
            'read': r.data['seen'] ?? 0,
            'failed': r.data['bad'] ?? 0,
            if (r.data['n'] == 1) 'to': r.data['who'],
          },
      ],
    };
  }

  /// د شاګردانو لیست — مدیر يې په جیب کې لټوي او پلار ته زنګ وهي.
  Future<Object> _directory() async {
    final phones = await _phones();
    final rows = await db.customSelect('''
SELECT s.id, s.admission_no, s.first_name, s.last_name, s.father_name,
       sec.id AS section_id, $sectionLabelSql AS class_name
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.id AND e.is_active = 1
LEFT JOIN sections sec ON sec.id = e.section_id
LEFT JOIN grades g ON g.id = sec.grade_id
WHERE s.deleted_at IS NULL AND s.status = 'active'
ORDER BY g.sort_order, sec.name, s.first_name
''').get();
    return {
      'items': [
        for (final r in rows)
          [
            r.data['id'],
            r.data['admission_no'],
            _name(r.data),
            r.data['father_name'],
            r.data['section_id'],
            r.data['class_name'],
            phones[r.data['id']],
          ],
      ],
    };
  }

  Future<Object> _cash() async {
    final repo = CashRepository(db);
    final m = calendarMonth(today);
    final day = await repo.summary(from: today, to: today);
    final month = await repo.summary(from: m.from, to: m.to);
    return {
      'on': _iso(today),
      'day': [day.income, day.expense],
      'month': [month.income, month.expense],
      'balance': await repo.balance(asOf: today),
    };
  }

  // ═════════════════════════════════════════════════════════

  static String _name(Map<String, Object?> r) =>
      _full('${r['first_name']}', r['last_name'] as String?);
  static String _full(String a, String? b) =>
      [a, b].whereType<String>().where((x) => x.trim().isNotEmpty).join(' ');

  static String _iso(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}'
      '-${t.day.toString().padLeft(2, '0')}';
  static String? _clock(DateTime? t) => t == null
      ? null
      : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static final _thumbs = <String, String?>{};

  /// کوچنی انځور، په بله پروسه کې؛ تر څو فایل بدل نه شي، بیا نه جوړېږي.
  static Future<String?> _thumbnail(
    String? path,
    int side, {
    bool png = false,
  }) async {
    if (path == null || path.isEmpty) return null;
    final f = File(path);
    final FileStat st;
    try {
      st = await f.stat();
    } on FileSystemException {
      return null;
    }
    if (st.type != FileSystemEntityType.file) return null;
    final key = '$path|${st.modified.millisecondsSinceEpoch}|${st.size}|$side';
    if (_thumbs.containsKey(key)) return _thumbs[key];
    if (_thumbs.length > 2000) _thumbs.clear();
    return _thumbs[key] = await Isolate.run(() => _shrink(f, side, png));
  }

  static String? _shrink(File f, int side, bool png) {
    try {
      final raw = img.decodeImage(f.readAsBytesSync());
      if (raw == null) return null;
      final up = img.bakeOrientation(
        raw.hasPalette ? raw.convert(numChannels: raw.numChannels) : raw,
      );
      final img.Image small;
      if (png) {
        final k = math.min(1.0, side / math.max(up.width, up.height));
        small = img.copyResize(
          up,
          width: math.max(1, (up.width * k).round()),
          interpolation: img.Interpolation.average,
        );
        return base64.encode(img.encodePng(small));
      }
      // مخ د عکس په پورته برخه کې وي — مربع له پورته پرې کوو.
      final s = math.min(up.width, up.height);
      final square = img.copyCrop(
        up,
        x: (up.width - s) ~/ 2,
        y: up.height > s ? ((up.height - s) * 0.25).round() : 0,
        width: s,
        height: s,
      );
      small = img.copyResize(
        square,
        width: math.min(side, s),
        interpolation: img.Interpolation.average,
      );
      return base64.encode(img.encodeJpg(small, quality: 72));
    } on Object {
      return null;
    }
  }
}
