import 'package:flutter/foundation.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'tr.dart';

/// **د ښوونځي کلیز.** اپ خپل کلیز نه ټاکي — ښوونځی يې وايي (`head`)، نو د
/// مور او پلار په تلیفون کې هماغه نېټه ښکاري چې د ښوونځي پر کارت او پاڼه ده.
/// نومونه او قواعد له ډیسکټاپ سره یو دي (`core/utils/calendars.dart`).
enum SchoolCalendar { jalali, hijri, gregorian }

final ValueNotifier<SchoolCalendar> schoolCalendar = ValueNotifier(
  SchoolCalendar.jalali,
);

void setSchoolCalendar(String? key) {
  final c = SchoolCalendar.values.asNameMap()[key];
  if (c != null) schoolCalendar.value = c;
}

const _months = {
  SchoolCalendar.jalali: [
    'حمل', 'ثور', 'جوزا', 'سرطان', 'اسد', 'سنبله', //
    'میزان', 'عقرب', 'قوس', 'جدي', 'دلوه', 'حوت',
  ],
  SchoolCalendar.hijri: [
    'محرم', 'صفر', 'ربیع الاول', 'ربیع الثاني', //
    'جمادی الاول', 'جمادی الثاني', 'رجب', 'شعبان', //
    'رمضان', 'شوال', 'ذوالقعده', 'ذوالحجه',
  ],
  SchoolCalendar.gregorian: [
    'جنوري', 'فبروري', 'مارچ', 'اپریل', 'می', 'جون', //
    'جولای', 'اګست', 'سپتمبر', 'اکتوبر', 'نومبر', 'دسمبر',
  ],
};

const weekdayNames = [
  'شنبه', 'یکشنبه', 'دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه', //
];

/// شنبه = ۰ … جمعه = ۶.
int weekdayIndex(DateTime g) => (g.weekday + 1) % 7;

String weekdayName(DateTime g) => tr(weekdayNames[weekdayIndex(g)]);

/// د اونۍ د ورځې لنډ نوم د میاشتې د جدول لپاره.
String weekdayShort(int i) => tr(
  const ['ش¦ورځ', 'ی¦ورځ', 'د¦ورځ', 'س¦ورځ', 'چ¦ورځ', 'پ¦ورځ', 'ج¦ورځ'][i],
).split('¦').first;

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
String isoOf(DateTime t) =>
    '${t.year}-${'${t.month}'.padLeft(2, '0')}-${'${t.day}'.padLeft(2, '0')}';

({int y, int m, int d}) _parts(DateTime g) {
  switch (schoolCalendar.value) {
    case SchoolCalendar.jalali:
      final j = Jalali.fromDateTime(g);
      return (y: j.year, m: j.month, d: j.day);
    case SchoolCalendar.hijri:
      final h = HijriCalendar.fromDate(g);
      return (y: h.hYear, m: h.hMonth, d: h.hDay);
    case SchoolCalendar.gregorian:
      return (y: g.year, m: g.month, d: g.day);
  }
}

String _name(int m) => tr(_months[schoolCalendar.value]![m - 1]);

/// «۲۲ ثور ۱۴۰۵»
String dateLong(DateTime g) {
  final p = _parts(g);
  return '${num_(p.d)} ${_name(p.m)} ${num_(p.y)}';
}

/// «۲۲ ثور»
String dateShort(DateTime g) {
  final p = _parts(g);
  return '${num_(p.d)} ${_name(p.m)}';
}

int dayNumber(DateTime g) => _parts(g).d;

/// «۲۲ ثور – ۲۴ ثور ۱۴۰۵»؛ یوه ورځ یو ځل لیکل کېږي.
String dateRange(DateTime a, DateTime b) {
  if (!dayOf(b).isAfter(dayOf(a))) return dateLong(a);
  return _parts(a).y == _parts(b).y
      ? '${dateShort(a)} – ${dateLong(b)}'
      : '${dateLong(a)} – ${dateLong(b)}';
}

/// «نن»، «پرون»، «سبا»؛ نور «شنبه، ۲۲ ثور».
String dayWord(DateTime d, DateTime now) {
  final n = dayOf(d).difference(dayOf(now)).inHours / 24;
  return switch (n.round()) {
    0 => tr('نن'),
    -1 => tr('پرون'),
    1 => tr('سبا'),
    _ => tr('{0}، {1}', [weekdayName(d), dateShort(d)]),
  };
}

/// «همدا اوس»، «۵ دقیقې مخکې»، «پرون»…
String agoWord(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inMinutes < 1) return tr('همدا اوس');
  if (d.inMinutes < 60) return tr('{0} دقیقې مخکې', [d.inMinutes]);
  if (d.inHours < 24 && dayOf(t) == dayOf(now)) {
    return tr('{0} {0|ساعت|ساعته} مخکې', [d.inHours]);
  }
  return dayWord(t, now);
}

/// «1405-03» (د فیس موده) → «جوزا ۱۴۰۵»؛ بل ډول متن هماغسې.
String periodWord(String period) {
  final m = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(period);
  if (m == null) return num_(period);
  final y = int.parse(m[1]!), n = int.parse(m[2]!);
  if (n < 1 || n > 12) return num_(period);
  final cal = y > 1700
      ? SchoolCalendar.gregorian
      : y > 1420
      ? SchoolCalendar.hijri
      : SchoolCalendar.jalali;
  return '${tr(_months[cal]![n - 1])} ${num_(y)}';
}

/// د کلیز یوه میاشت: پیل، د ورځو شمېر او نوم.
class CalMonth {
  final DateTime first;
  final int days;
  final int year;
  final int month;
  const CalMonth._(this.first, this.days, this.year, this.month);

  factory CalMonth.of(DateTime g) {
    final p = _parts(g);
    return CalMonth._at(p.y, p.m);
  }

  factory CalMonth._at(int y, int m) => switch (schoolCalendar.value) {
    SchoolCalendar.jalali => CalMonth._(
      Jalali(y, m).toDateTime(),
      Jalali(y, m).monthLength,
      y,
      m,
    ),
    SchoolCalendar.hijri => CalMonth._(
      HijriCalendar().hijriToGregorian(y, m, 1),
      HijriCalendar().getDaysInMonth(y, m),
      y,
      m,
    ),
    SchoolCalendar.gregorian => CalMonth._(
      DateTime(y, m),
      DateTime(y, m + 1, 0).day,
      y,
      m,
    ),
  };

  CalMonth shift(int by) {
    final i = year * 12 + month - 1 + by;
    return CalMonth._at(i ~/ 12, i % 12 + 1);
  }

  DateTime day(int d) => DateTime(first.year, first.month, first.day + d - 1);
  DateTime get last => day(days);
  bool contains(DateTime d) {
    final x = dayOf(d);
    return !x.isBefore(dayOf(first)) && !x.isAfter(dayOf(last));
  }

  String get key => '$year-${'$month'.padLeft(2, '0')}';
  String get label => '${_name(month)} ${num_(year)}';
}
