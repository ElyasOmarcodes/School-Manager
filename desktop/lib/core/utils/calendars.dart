import 'package:flutter/widgets.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'numerals.dart';
import '../l10n/strings.dart';
import '../l10n/tr.dart';

/// ═══════════════════════════════════════════════════════════
///  **نېټه — هجري شمسي، هجري قمري، یا میلادي.**
///
///  **ولې دا برخه پکار وه؟** ځکه چې ویزارډ کې «تقویم» ټاکنه شته
///  وه، خو **هېڅ ځای يې نه کاروله**. کارن به «هجري شمسي» ټاکله او
///  بیا به يې هرځای «2026/5/14» لیده. یو تنظیم چې هېڅ نه کوي، له
///  نشتوالي بدتر دی: هغه ژمنه کوي او بیا يې ماتوي.
///
///  **کوم کتابتونونه؟**
///
///    • **`shamsi_date`** — د هجري شمسي (جلالي) لپاره. دا په
///      Dart کې تر ټولو کارېدونکی او آزمویل شوی دی؛ د `Jalali`
///      ټولګی يې د کبیسه کلونو پېژندنه له رسمي الګوریتم سره سمه
///      کوي (نه یو ساده ۳۳-کلن اټکل).
///    • **`hijri`** — د هجري قمري لپاره. د ام‌القرا تقویم پر
///      بنسټ، چې د اسلامي نړۍ رسمي معیار دی.
///
///  دواړه سوچه Dart دي — نو د وینډوز build ته هېڅ native اضافه
///  نه راوړي، او د بې‌انټرنټه ښوونځي لپاره کار کوي.
/// ═══════════════════════════════════════════════════════════

enum CalendarSystem { jalali, hijri, gregorian }

CalendarSystem calendarOf(String? key) => switch (key) {
  'hijri' => CalendarSystem.hijri,
  'gregorian' => CalendarSystem.gregorian,
  _ => CalendarSystem.jalali,
};

String calendarKey(CalendarSystem c) => switch (c) {
  CalendarSystem.hijri => 'hijri',
  CalendarSystem.gregorian => 'gregorian',
  CalendarSystem.jalali => 'jalali',
};

/// د هجري شمسي میاشتې — افغاني نومونه (نه ایراني).
///
/// **دا توپیر مهم دی:** ایران «فروردین» وايي، افغانستان «حمل».
/// د افغان کارن لپاره «فروردین» هماغسې پردی دی لکه «April».
const List<String> jalaliMonths = [
  'حمل',
  'ثور',
  'جوزا',
  'سرطان',
  'اسد',
  'سنبله',
  'میزان',
  'عقرب',
  'قوس',
  'جدي',
  'دلوه',
  'حوت',
];

/// «قوس» د میاشتې نوم هم دی او لیندۍ (قوسین) هم؛ «جدي» میاشت هم او
/// «سخت» هم — نو په ژباړه کې خپلې کیلي لري.
String jalaliMonthName(int month, AppLocale locale) {
  final name = jalaliMonths[month - 1];
  if (locale == AppLocale.ps) return name;
  return trIn(locale, switch (month) {
    9 => 'د قوس میاشت',
    10 => 'د جدي میاشت',
    _ => name,
  });
}

/// د یوه کلیز دوولس میاشتې په ټاکلې ژبه.
List<String> monthNames(CalendarSystem system, AppLocale locale) =>
    switch (system) {
      CalendarSystem.jalali => [
        for (var m = 1; m <= 12; m++) jalaliMonthName(m, locale),
      ],
      CalendarSystem.hijri => [for (final m in hijriMonths) trIn(locale, m)],
      CalendarSystem.gregorian => [
        for (final m in gregorianMonths) trIn(locale, m),
      ],
    };

/// د کلیز د سرلیک لنډې بڼې، له شنبې پیل. جلا جدول دی، ځکه چې «ج» او
/// «د» په سوالیه پاڼه کې د ځواب توري هم دي.
List<String> weekdayLetters(AppLocale locale) => switch (locale) {
  AppLocale.en => const ['Sa', 'Su', 'Mo', 'Tu', 'We', 'Th', 'Fr'],
  AppLocale.ar => const ['س', 'ح', 'ن', 'ث', 'ر', 'خ', 'ج'],
  _ => const ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'],
};

const List<String> hijriMonths = [
  'محرم',
  'صفر',
  'ربیع الاول',
  'ربیع الثاني',
  'جمادی الاول',
  'جمادی الثاني',
  'رجب',
  'شعبان',
  'رمضان',
  'شوال',
  'ذوالقعده',
  'ذوالحجه',
];

const List<String> gregorianMonths = [
  'جنوري',
  'فبروري',
  'مارچ',
  'اپریل',
  'می',
  'جون',
  'جولای',
  'اګست',
  'سپتمبر',
  'اکتوبر',
  'نومبر',
  'دسمبر',
];

/// د اونۍ ورځې — له شنبې پیل، لکه افغانستان کې.
const List<String> weekdayNames = [
  'شنبه',
  'یکشنبه',
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنجشنبه',
  'جمعه',
];

/// یوه نېټه په درېیو برخو — د هر تقویم لپاره یو شان بڼه.
class DateParts {
  final int year;
  final int month;
  final int day;
  final String monthName;

  const DateParts({
    required this.year,
    required this.month,
    required this.day,
    required this.monthName,
  });
}

/// **د اپ نېټې** — یو ځای، یوه قاعده.
class AppCalendar {
  final CalendarSystem system;
  final AppLocale locale;

  const AppCalendar({required this.system, required this.locale});

  /// یوه میلادي نېټه د ټاکل شوي تقویم برخو ته اړوي.
  DateParts parts(DateTime g) {
    switch (system) {
      case CalendarSystem.jalali:
        final j = Jalali.fromDateTime(g);
        return DateParts(
          year: j.year,
          month: j.month,
          day: j.day,
          monthName: jalaliMonthName(j.month, locale),
        );
      case CalendarSystem.hijri:
        final h = HijriCalendar.fromDate(g);
        return DateParts(
          year: h.hYear,
          month: h.hMonth,
          day: h.hDay,
          monthName: trIn(locale, hijriMonths[(h.hMonth - 1).clamp(0, 11)]),
        );
      case CalendarSystem.gregorian:
        return DateParts(
          year: g.year,
          month: g.month,
          day: g.day,
          monthName: trIn(locale, gregorianMonths[g.month - 1]),
        );
    }
  }

  /// له برخو بېرته میلادي — د کلیز د پاڼو لپاره.
  DateTime toGregorian(int year, int month, int day) {
    switch (system) {
      case CalendarSystem.jalali:
        return Jalali(year, month, day).toDateTime();
      case CalendarSystem.hijri:
        final h = HijriCalendar()
          ..hYear = year
          ..hMonth = month
          ..hDay = day;
        return h.hijriToGregorian(year, month, day);
      case CalendarSystem.gregorian:
        return DateTime(year, month, day);
    }
  }

  /// په یوه میاشت کې څو ورځې دي.
  int daysInMonth(int year, int month) {
    switch (system) {
      case CalendarSystem.jalali:
        return Jalali(year, month).monthLength;
      case CalendarSystem.hijri:
        return HijriCalendar().getDaysInMonth(year, month);
      case CalendarSystem.gregorian:
        return DateTime(year, month + 1, 0).day;
    }
  }

  // ── بڼې ─────────────────────────────────────────────────

  /// «۱۴ ثور ۱۴۰۵» — د لوستلو لپاره.
  String long(DateTime g) {
    final p = parts(g);
    return '${locale.num(p.day)} ${p.monthName} ${locale.num(p.year)}';
  }

  /// «۱۴۰۵/۰۲/۱۴» — د جدولونو لپاره، برابر پلنوالی.
  String short(DateTime g) {
    final p = parts(g);
    final m = p.month.toString().padLeft(2, '0');
    final d = p.day.toString().padLeft(2, '0');
    return locale.num('${p.year}/$m/$d');
  }

  /// «۱۴ ثور» — کله چې کال معلوم وي.
  String dayMonth(DateTime g) {
    final p = parts(g);
    return '${locale.num(p.day)} ${p.monthName}';
  }

  /// «ثور ۱۴۰۵» — د میاشتني رپوټ سرلیک.
  String monthYear(DateTime g) {
    final p = parts(g);
    return '${p.monthName} ${locale.num(p.year)}';
  }

  /// د اونۍ ورځ — «دوشنبه».
  String weekday(DateTime g) => trIn(locale, weekdayNames[(g.weekday + 1) % 7]);

  /// «۱۴ ثور، دوشنبه»
  String full(DateTime g) => trIn(locale, '{0}، {1}', [long(g), weekday(g)]);

  /// د یوې مودې بڼه — «۱ ثور – ۳۱ ثور ۱۴۰۵».
  String range(DateTime from, DateTime to) {
    final a = parts(from);
    final b = parts(to);
    if (a.year == b.year && a.month == b.month && a.day == b.day) {
      return long(from);
    }
    if (a.year == b.year) {
      return '${locale.num(a.day)} ${a.monthName} – '
          '${locale.num(b.day)} ${b.monthName} ${locale.num(b.year)}';
    }
    return '${long(from)} – ${long(to)}';
  }

  /// د تقویم نوم — د تنظیماتو لپاره.
  String get label => trIn(locale, switch (system) {
    CalendarSystem.jalali => 'هجري شمسي',
    CalendarSystem.hijri => 'هجري قمري',
    CalendarSystem.gregorian => 'میلادي',
  });
}

/// ═══════════════════════════════════════════════════════════
///  د ونې دننه لاسرسی — لکه `LocaleScope`.
/// ═══════════════════════════════════════════════════════════

/// **د پروګرام روان کلیز — د هغو برخو لپاره چې `BuildContext` نه لري.**
///
/// رپوټونه په ذخیره (repository) کې جوړېږي، او هلته نېټې پخوا تل
/// میلادي ISO وې («۲۰۲۶-۱۰-۲۲»)، که څه هم پروګرام پر هجري شمسي و —
/// ریښتینې وینډو ازموینې وموندل. د اپ چوکاټ دا هر ځل ټاکي.
CalendarSystem? activeCalendarSystem;

/// د روان کلیز لنډه نېټه، لاتیني شمېرې (`1405/08/01`) — یا ISO
/// که کلیز نه وي ټاکل شوی (ازموینې).
String calendarDate(DateTime t) {
  final sys = activeCalendarSystem;
  if (sys == null) {
    return '${t.year}-${t.month.toString().padLeft(2, '0')}'
        '-${t.day.toString().padLeft(2, '0')}';
  }
  return AppCalendar(system: sys, locale: AppLocale.fromCode('en')).short(t);
}

// ═══════════════════════════════════════════════════════════
//  **دوره (میاشت)** — «1405-08»
//
//  فیس او معاش د میاشتې پر بنسټ دي، او میاشت د ادارې د کلیز ده. یوه
//  دوره د `کال-میاشت` په بڼه ساتل کېږي (لاتیني شمېرې، چې سمه ترتیب
//  شي) او د کال له اندازې پخپله ویل کېږي چې د کوم کلیز ده:
//
//     ۱۹۰۰+ ← میلادي  ·  ۱۴۳۰+ ← قمري  ·  تر ۱۴۳۰ کم ← شمسي
//
//  (دا وېش تر ۲۰۵۱ میلادي پورې بې‌شکه سم دی.)
// ═══════════════════════════════════════════════════════════

/// د یوې نېټې دوره په ټاکل شوي کلیز کې.
String periodOf(DateTime d, [CalendarSystem? system]) {
  final p = AppCalendar(
    system: system ?? activeCalendarSystem ?? CalendarSystem.jalali,
    locale: AppLocale.ps,
  ).parts(d);
  return '${p.year}-${p.month.toString().padLeft(2, '0')}';
}

CalendarSystem periodSystem(int year) => year >= 1900
    ? CalendarSystem.gregorian
    : year >= 1430
    ? CalendarSystem.hijri
    : CalendarSystem.jalali;

({int year, int month})? _parsePeriod(String period) {
  final m = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(period.trim());
  if (m == null) return null;
  final month = int.parse(m[2]!);
  if (month < 1 || month > 12) return null;
  return (year: int.parse(m[1]!), month: month);
}

/// «عقرب ۱۴۰۵». که دوره میاشت نه وي (لکه «1405-t1»)، هماغه متن.
String periodLabel(String period, AppLocale locale) {
  final x = _parsePeriod(period);
  if (x == null) return locale.num(period);
  final names = switch (periodSystem(x.year)) {
    CalendarSystem.jalali => jalaliMonths,
    CalendarSystem.hijri => hijriMonths,
    CalendarSystem.gregorian => gregorianMonths,
  };
  final name = names[x.month - 1];
  return '${names == jalaliMonths ? jalaliMonthName(x.month, locale) : trIn(locale, name)} '
      '${locale.num(x.year)}';
}

/// د دورې لومړۍ او وروستۍ ورځ (میلادي نېټې).
({DateTime from, DateTime to})? periodRange(String period) {
  final x = _parsePeriod(period);
  if (x == null) return null;
  final cal = AppCalendar(system: periodSystem(x.year), locale: AppLocale.ps);
  return (
    from: cal.toGregorian(x.year, x.month, 1),
    to: cal.toGregorian(x.year, x.month, cal.daysInMonth(x.year, x.month)),
  );
}

/// **د یوې ورځې میاشت — د ادارې په کلیز.** «په دې میاشت کې ۳ ورځې
/// غیرحاضر» باید له ۱ جدي وشمېرل شي، نه له ۱ دسمبر. که کلیز نه وي
/// ټاکل شوی (ازموینې)، میلادي میاشت.
({DateTime from, DateTime to}) calendarMonth(DateTime d) =>
    periodRange(periodOf(d, activeCalendarSystem ?? CalendarSystem.gregorian))!;

/// څو میاشتې مخکې/وروسته دوره.
String shiftPeriod(String period, int by) {
  final x = _parsePeriod(period);
  if (x == null) return period;
  final idx = x.year * 12 + (x.month - 1) + by;
  return '${idx ~/ 12}-${(idx % 12 + 1).toString().padLeft(2, '0')}';
}

class CalendarScope extends InheritedWidget {
  final CalendarSystem system;

  const CalendarScope({super.key, required this.system, required super.child});

  static CalendarSystem of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CalendarScope>()?.system ??
      CalendarSystem.jalali;

  @override
  bool updateShouldNotify(CalendarScope old) => old.system != system;
}

extension CalendarX on BuildContext {
  /// د اوسني تقویم نېټه‌جوړوونکی — `context.cal.long(date)`.
  AppCalendar get cal =>
      AppCalendar(system: CalendarScope.of(this), locale: S.of(this).locale);
}
