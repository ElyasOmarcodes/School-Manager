import 'dart:convert';
import 'dart:typed_data';

import 'package:school_link/school_link.dart';

import 'calendar.dart';

// ── د ښوونځي پاکټونه، په لوستونکې بڼه ──────────────────────
//
// هره ساحه ښايي نشته وي (زوړ کمپیوټر، بند برخه) — نو هېڅ لوستل باید اپ
// ونه غورځوي: ناسمه کرښه پرېښودل کېږي، پاتې ښودل کېږي.

typedef Json = Map<String, dynamic>;

int asInt(Object? v) => v is num ? v.round() : int.tryParse('$v') ?? 0;
num asNum(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
String asText(Object? v) => v == null ? '' : '$v';
DateTime? asDate(Object? v) => v == null ? null : DateTime.tryParse('$v');
List<List<Object?>> _rows(Object? v) => [
  for (final r in v is List ? v : const [])
    if (r is List) r.cast<Object?>(),
];

/// هره کرښه په خپل خطر: یوه ماته کرښه ټول لیست نه ورکوي.
List<T> _each<R, T>(Iterable<R> rows, T? Function(R) f) {
  final out = <T>[];
  for (final r in rows) {
    try {
      final v = f(r);
      if (v != null) out.add(v);
    } on Object {
      continue;
    }
  }
  return out;
}

final _pictures = <String, Uint8List>{};

/// انځور یو ځل خلاصېږي — په هر رسم کې نه.
Uint8List? picture(Object? base64Text) {
  if (base64Text is! String || base64Text.isEmpty) return null;
  if (_pictures.length > 40) _pictures.clear();
  try {
    return _pictures[base64Text] ??= base64.decode(base64Text);
  } on FormatException {
    return null;
  }
}

class SchoolInfo {
  final String name, kind;
  final String? phone, address;
  final Set<int> weekend;
  final Uint8List? logo;
  SchoolInfo._(Json j, String fallback)
    : name = asText(j['name']).isEmpty ? fallback : asText(j['name']),
      kind = asText(j['kind']),
      phone = _some(j['phone']),
      address = _some(j['address']),
      weekend = {
        for (final d in j['weekend'] as List? ?? const [5]) asInt(d),
      },
      logo = picture(j['logo']);
  bool get madrasa => kind == 'madrasa';
}

String? _some(Object? v) =>
    v == null || '$v'.trim().isEmpty ? null : '$v'.trim();

class Child {
  final int id;
  final String no, name;
  final String? father, klass;
  final Uint8List? photo;
  const Child(
    this.id,
    this.name, {
    this.no = '',
    this.father,
    this.klass,
    this.photo,
  });
}

/// د یوې ورځې حاضري: `present` | `late` | `absent` | `leave`.
class AttDay {
  final DateTime on;
  final String status;
  final String? inAt, outAt;
  const AttDay(this.on, this.status, [this.inAt, this.outAt]);
  bool get here => status == 'present' || status == 'late';
}

class Attendance {
  final List<AttDay> days;
  late final Map<String, AttDay> _by = {for (final d in days) isoOf(d.on): d};
  Attendance(this.days);
  AttDay? on(DateTime d) => _by[isoOf(d)];
  Iterable<AttDay> within(CalMonth m) => days.where((d) => m.contains(d.on));

  static Map<String, int> count(Iterable<AttDay> days) {
    final out = {'present': 0, 'late': 0, 'absent': 0, 'leave': 0};
    for (final d in days) {
      out[d.status] = (out[d.status] ?? 0) + 1;
    }
    return out;
  }

  /// د حاضرو ورځو سلنه؛ `null` = لا هېڅ ورځ نشته.
  static double? rate(Iterable<AttDay> days) {
    final n = days.length;
    return n == 0 ? null : days.where((d) => d.here).length * 100 / n;
  }
}

class Mark {
  final String name;
  final num? got;
  final num full, pass;
  final bool absent;
  const Mark(this.name, this.got, this.full, this.pass, this.absent);
  bool get failed => absent || (got != null && got! < pass);
}

class ExamResult {
  final String name, type, outcome;
  final DateTime on;
  final num got, full, percent;
  final int? rank, of;
  final List<Mark> marks;
  ExamResult(Json j)
    : name = asText(j['name']),
      type = asText(j['type']),
      outcome = asText(j['outcome']),
      on = asDate(j['on'])!,
      got = asNum(j['got']),
      full = asNum(j['full']),
      percent = asNum(j['percent']),
      rank = j['rank'] == null ? null : asInt(j['rank']),
      of = j['of'] == null ? null : asInt(j['of']),
      marks = _each(
        _rows(j['subjects']),
        (r) => Mark(
          asText(r[0]),
          r[1] as num?,
          asNum(r[2]),
          asNum(r[3]),
          asInt(r.elementAtOrNull(4)) == 1,
        ),
      );
  bool get passed => outcome == 'passed';
  bool get failed => outcome == 'failed';

  /// د کال ټولیزه پایله ورو ورو بشپړېږي — نېټه يې بدلېږي، خپله هماغه ده.
  String get id => type == 'year' ? 'year/$name' : '$type/$name/${isoOf(on)}';
}

class Bill {
  final String name, period, status;
  final int amount, discount, paid;
  final DateTime due;
  Bill(Json j)
    : name = asText(j['name']),
      period = asText(j['period']),
      status = asText(j['status']),
      amount = asInt(j['amount']),
      discount = asInt(j['discount']),
      paid = asInt(j['paid']),
      due = asDate(j['due'])!;
  int get left => status == 'waived' || status == 'paid'
      ? 0
      : (amount - discount - paid).clamp(0, amount);
}

class Pay {
  final DateTime on;
  final int amount;
  final String no, name;
  Pay(Json j)
    : on = asDate(j['on'])!,
      amount = asInt(j['amount']),
      no = asText(j['no']),
      name = asText(j['name']);
}

class Slot {
  final int id;
  final String name, from, to;
  final bool rest;
  const Slot(this.id, this.name, this.from, this.to, this.rest);
}

class Lesson {
  final Slot slot;
  final String subject;
  final String? teacher, room;
  const Lesson(this.slot, this.subject, this.teacher, this.room);
}

class Timetable {
  final bool daily;
  final List<Slot> slots;
  final List<List<Object?>> _cells;
  Timetable(Json j)
    : daily = j['daily'] == true,
      slots = _each(
        _rows(j['slots']),
        (r) => Slot(
          asInt(r[0]),
          asText(r[1]),
          asText(r[2]),
          asText(r[3]),
          asInt(r.elementAtOrNull(4)) == 1,
        ),
      ),
      _cells = _rows(j['cells']);

  bool get isEmpty => _cells.isEmpty;

  /// د یوې ورځې درسونه (`weekday`: دوشنبه = ۱ … یکشنبه = ۷)، د تفریح سره.
  List<Lesson> of(int weekday) {
    final by = {
      for (final c in _cells)
        if (asInt(c[0]) == (daily ? 0 : weekday)) asInt(c[1]): c,
    };
    if (by.isEmpty) return const [];
    final out = <Lesson>[
      for (final s in slots)
        if (by[s.id] case final c?)
          Lesson(s, asText(c[2]), _some(c[3]), _some(c.elementAtOrNull(4)))
        else if (s.rest)
          Lesson(s, s.name, null, null),
    ];
    while (out.isNotEmpty && out.last.slot.rest) {
      out.removeLast();
    }
    return out;
  }
}

class HifzRecord {
  final DateTime on;
  final String kind, grade;
  final int? para, from, to;
  final String? surah;
  final int mistakes;
  HifzRecord(Json j)
    : on = asDate(j['on'])!,
      kind = asText(j['kind']),
      grade = asText(j['grade']),
      para = j['para'] as int?,
      from = j['from'] as int?,
      to = j['to'] as int?,
      surah = _some(j['surah']),
      mistakes = asInt(j['mistakes']);
}

class Hifz {
  final Set<int> done;
  final num target;
  final List<HifzRecord> records;
  Hifz(Json j)
    : done = {for (final p in j['done'] as List? ?? const []) asInt(p)},
      target = asNum(j['target']),
      records = _each(j['records'] as List? ?? const [], (r) {
        return HifzRecord((r as Map).cast());
      });
}

class Msg {
  final int id;
  final String kind, body;
  final DateTime at;
  final bool read;
  final int? child;
  Msg(Json j)
    : id = asInt(j['id']),
      kind = asText(j['kind']),
      body = asText(j['body']),
      at = asDate(j['at'])!.toLocal(),
      read = j['read'] == true,
      child = j['child'] as int?;
}

/// د رخصتۍ غوښتنه — د کور له خوا، یا د مدیر په لیست کې.
class Leave {
  final int id;
  final int? child;
  final String type, status;
  final String? text, note, via;
  final DateTime from, to;

  /// یوازې د مدیر په لیست کې.
  final String? name, father, klass, phone;
  Leave(Json j)
    : id = asInt(j['id']),
      child = (j['child'] ?? j['student']) as int?,
      type = asText(j['type']),
      status = asText(j['status']),
      text = _some(j['text']),
      note = _some(j['note']),
      via = _some(j['via']),
      from = asDate(j['from'])!,
      to = asDate(j['to'])!,
      name = _some(j['name']),
      father = _some(j['father']),
      klass = _some(j['class']),
      phone = _some(j['phone']);
  int get days => dayOf(to).difference(dayOf(from)).inHours ~/ 24 + 1;
}

/// رخصتي (`off`) یا پېښه.
class CalDay {
  final String name, kind;
  final DateTime from, to;
  final bool off;
  final String? time, place, note;
  CalDay(Json j)
    : name = asText(j['name']),
      kind = asText(j['kind']),
      from = asDate(j['from'])!,
      to = asDate(j['to'])!,
      off = j['off'] == true,
      time = _some(j['time']),
      place = _some(j['place']),
      note = _some(j['note']);
  bool has(DateTime d) =>
      !dayOf(d).isBefore(dayOf(from)) && !dayOf(d).isAfter(dayOf(to));
}

/// ګډ: ښوونځی، زه، کلیز.
extension LinkView on PhoneLink {
  bool get ready => part('head').isNotEmpty;
  SchoolInfo get info =>
      SchoolInfo._((part('head')['school'] as Map?)?.cast() ?? {}, schoolName);
  List<CalDay> get calendar => _each(items('cal'), CalDay.new);
  CalDay? holiday(DateTime d) =>
      calendar.where((c) => c.off && c.has(d)).firstOrNull;
  bool weekend(DateTime d) => info.weekend.contains(d.weekday);

  // ── کور ─────────────────────────────────────────────────

  bool has(String feature) =>
      (part('head')['on'] as List? ?? const []).contains(feature);

  List<Child> get children =>
      _each(part('head')['children'] as List? ?? const [], (c) {
        final j = (c as Map).cast<String, dynamic>();
        return Child(
          asInt(j['id']),
          asText(j['name']),
          no: asText(j['no']),
          father: _some(j['father']),
          klass: _some(j['class']),
          photo: picture(part('pic:${j['id']}')['jpg']),
        );
      });

  Attendance attendance(int child) => Attendance(
    _each(_rows(part('att:$child')['days']), (r) {
      return AttDay(
        asDate(r[0])!,
        asText(r[1]),
        _some(r.elementAtOrNull(2)),
        _some(r.elementAtOrNull(3)),
      );
    }),
  );

  List<ExamResult> results(int child) =>
      _each(items('res:$child'), ExamResult.new);
  List<Bill> bills(int child) => _each(
    part('fee:$child')['bills'] as List? ?? const [],
    (j) => Bill((j as Map).cast()),
  );
  List<Pay> pays(int child) => _each(
    part('fee:$child')['pays'] as List? ?? const [],
    (j) => Pay((j as Map).cast()),
  );
  Timetable timetable(int child) => Timetable(part('tt:$child'));
  Hifz? hifz(int child) =>
      part('hifz:$child').isEmpty ? null : Hifz(part('hifz:$child'));
  List<Msg> get messages => _each(items('msg'), Msg.new);
  List<Leave> get leaves => _each(items('leave'), Leave.new);

  // ── مدیر ────────────────────────────────────────────────

  bool can(String what) =>
      (part('head')['can'] as List? ?? const []).contains(what);
  Today? get today => part('day').isEmpty ? null : Today(part('day'));
  List<Absent> get absent => _each(items('abs'), Absent.new);
  List<Student> get directory =>
      _each(_rows(part('dir')['items']), Student.new);
  List<Alert> get alerts => _each(items('noti'), Alert.new);
  List<Sent> get sent => _each(items('sent'), Sent.new);
  List<TrendDay> get trend => _each(
    _rows(part('trend')['days']),
    (r) => TrendDay(asDate(r[0])!, asInt(r[1]), asInt(r[2]), asInt(r[3])),
  );
  Cash? get cash => part('cash').isEmpty ? null : Cash(part('cash'));
}

class ClassToday {
  final int id, total, present, absent, leave;
  final String name;
  ClassToday(List<Object?> r)
    : id = asInt(r[0]),
      name = asText(r[1]),
      total = asInt(r[2]),
      present = asInt(r[3]),
      absent = asInt(r[4]),
      leave = asInt(r[5]);
  int get marked => present + absent + leave;
}

class Today {
  final DateTime on;
  final String? holiday;
  final bool weekend;
  final int total, present, late, absent, leave, staffHere, staffAll;
  final List<ClassToday> classes;
  Today(Json j)
    : on = asDate(j['on'])!,
      holiday = _some(j['holiday']),
      weekend = j['weekend'] == true,
      total = asInt(j['total']),
      present = asInt(j['present']),
      late = asInt(j['late']),
      absent = asInt(j['absent']),
      leave = asInt(j['leave']),
      staffHere = asInt((j['staff'] as List?)?.firstOrNull),
      staffAll = asInt((j['staff'] as List?)?.lastOrNull),
      classes = _each(_rows(j['classes']), ClassToday.new);
  int get here => present + late;
  int get marked => here + absent + leave;
}

class Absent {
  final int id, month;
  final String name;
  final String? father, klass, phone;
  final bool told;
  Absent(Json j)
    : id = asInt(j['id']),
      name = asText(j['name']),
      father = _some(j['father']),
      klass = _some(j['class']),
      phone = _some(j['phone']),
      month = asInt(j['month']),
      told = j['told'] == true;
}

class Student {
  final int id;
  final String no, name;
  final String? father, klass, phone;
  final int? section;
  Student(List<Object?> r)
    : id = asInt(r[0]),
      no = asText(r[1]),
      name = asText(r[2]),
      father = _some(r[3]),
      section = r[4] as int?,
      klass = _some(r[5]),
      phone = _some(r[6]);
}

class Alert {
  final int id;
  final String kind, title, body;
  final DateTime at;
  final bool read;
  Alert(Json j)
    : id = asInt(j['id']),
      kind = asText(j['kind']),
      title = asText(j['title']),
      body = asText(j['body']),
      at = asDate(j['at'])!.toLocal(),
      read = j['read'] == true;
}

class Sent {
  final DateTime at;
  final String kind, body;
  final int n, read, failed;
  final String? to;
  Sent(Json j)
    : at = asDate(j['at'])!.toLocal(),
      kind = asText(j['kind']),
      body = asText(j['body']),
      n = asInt(j['n']),
      read = asInt(j['read']),
      failed = asInt(j['failed']),
      to = _some(j['to']);
}

class TrendDay {
  final DateTime on;
  final int here, absent, leave;
  const TrendDay(this.on, this.here, this.absent, this.leave);
  double get rate {
    final n = here + absent + leave;
    return n == 0 ? 0 : here * 100 / n;
  }
}

class Cash {
  final int dayIn, dayOut, monthIn, monthOut, balance;
  Cash(Json j)
    : dayIn = asInt((j['day'] as List).first),
      dayOut = asInt((j['day'] as List).last),
      monthIn = asInt((j['month'] as List).first),
      monthOut = asInt((j['month'] as List).last),
      balance = asInt(j['balance']);
}
