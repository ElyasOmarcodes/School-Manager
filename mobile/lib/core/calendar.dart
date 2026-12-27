import 'package:flutter/foundation.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'strings.dart';

/// **د ښوونځي کلیز.** اپ خپل کلیز نه ټاکي — کمپیوټر يې له هر ځواب سره
/// رالېږي (`x-school-calendar`)، نو د مور او پلار په تلیفون کې هماغه
/// نېټه ښکاري چې د ښوونځي په کارت او پاڼه کې ده.
///
/// د میاشتو نومونه او قواعد له ډیسکټاپ سره یو دي
/// (`desktop/lib/core/utils/calendars.dart`).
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

/// د اونۍ ورځې، له شنبې — د جدول د سر لپاره.
const weekdayShort = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

/// شنبه = ۰ … جمعه = ۶.
int weekdayIndex(DateTime g) => (g.weekday + 1) % 7;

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

String _name(int m) => _months[schoolCalendar.value]![m - 1];

/// «۲۲ ثور ۱۴۰۵»
String dateLong(DateTime g, MLocale l) {
  final p = _parts(g);
  return '${num_(p.d, l)} ${_name(p.m)} ${num_(p.y, l)}';
}

/// «۲۲ ثور»
String dateShort(DateTime g, MLocale l) {
  final p = _parts(g);
  return '${num_(p.d, l)} ${_name(p.m)}';
}

/// «۲۲ ثور – ۲۴ ثور ۱۴۰۵»؛ یوه ورځ یو ځل لیکل کېږي.
String dateRange(DateTime a, DateTime b, MLocale l) {
  if (!DateTime(b.year, b.month, b.day).isAfter(a)) return dateLong(a, l);
  return _parts(a).y == _parts(b).y
      ? '${dateShort(a, l)} – ${dateLong(b, l)}'
      : '${dateLong(a, l)} – ${dateLong(b, l)}';
}

/// د سرور ISO نېټه («2026-05-12») د ښوونځي په کلیز. که نه وي لوستل
/// شوې، هماغه متن — هېڅکله تش نه.
String isoLong(String iso, MLocale l) {
  final d = DateTime.tryParse(iso);
  return d == null ? num_(iso, l) : dateLong(d, l);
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

  /// «1405-10» — د سرور لپاره.
  String get key => '$year-${month.toString().padLeft(2, '0')}';

  String label(MLocale l) => '${_name(month)} ${num_(year, l)}';
}
