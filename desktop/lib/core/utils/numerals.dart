import '../l10n/strings.dart';
import '../l10n/tr.dart';

/// د شمېرو ښودنه د ژبې له مخې.
///
/// پښتو او دري ختیځ-عربي شمېرې کاروي (۰۱۲۳۴۵۶۷۸۹). که په RTL پاڼه
/// کې لاتیني شمېرې ښکاره شي، سترګه ورباندې نښلي — نو د UI ټولې
/// شمېرې له همدې لارې تېرېږي.
///
/// **پام:** دا یوازې د *ښودنې* لپاره ده. په ډیټابیس، د ID نمبرونو،
/// او د QR کوډونو کې تل لاتیني شمېرې پاتې کېږي — که نه، لټون او
/// سکینر به ماتېږي.
class Numerals {
  const Numerals._();

  static const List<String> _eastern = [
    '۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹', //
  ];

  /// لاتیني شمېرې ختیځو ته اړوي. نور توري نه بدلېږي.
  static String toEastern(String input) => _shift(input, 0x6f0);

  /// عربي هم ختیځې شمېرې لري، خو ۴، ۵ او ۶ يې بل ډول دي (٤ ٥ ٦).
  static String toArabic(String input) => _shift(input, 0x660);

  static String _shift(String input, int zero) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0x30 && rune <= 0x39) {
        buffer.writeCharCode(rune - 0x30 + zero);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// د تلیفون، نمبر او نورو کوډونو د ساتلو بڼه: لاتیني شمېرې، بې څنډو
  /// فاصلو؛ تش = `null`. **هر ځای چې نمبر ډیټابیس ته ځي، همدا.**
  static String? stored(String? input) {
    final t = input?.trim() ?? '';
    return t.isEmpty ? null : toLatin(t);
  }

  /// ختیځې شمېرې بېرته لاتینو ته — د لټون د خانې لپاره، چې کارن
  /// د آی‌ډي نمبر په هره بڼه ولیکلی شي.
  static String toLatin(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final idx = _eastern.indexOf(String.fromCharCode(rune));
      if (idx >= 0) {
        buffer.write(idx);
      } else if (rune >= 0x0660 && rune <= 0x0669) {
        // عربي-هندي شمېرې (٠..٩) هم منو.
        buffer.write(rune - 0x0660);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// په روانه ژبه — د هغو ځایونو لپاره چې `BuildContext` نه لري (PDF،
  /// د فورمې د خانې پیل ارزښت).
  static String local(Object value) => forLocale(value, appLocale);

  /// د ژبې له مخې بڼه ورکوي — انګلیسي لاتیني ساتي.
  static String forLocale(Object value, AppLocale locale) {
    final text = value.toString();
    return switch (locale) {
      AppLocale.en => text,
      AppLocale.ar => toArabic(text),
      _ => toEastern(text),
    };
  }

  /// د زرګونو جلا کوونکي سره — «۱۲,۴۵۰».
  static String grouped(int value, AppLocale locale) {
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return forLocale('${value < 0 ? '-' : ''}$buffer', locale);
  }
}

extension NumeralsX on AppLocale {
  String num(Object value) => Numerals.forLocale(value, this);
  String grouped(int value) => Numerals.grouped(value, this);

  /// «۱ ورځ»، «۲ ورځې».
  String days(int n) => trIn(this, '{0} {0|ورځ|ورځې}', [num(n)]);

  /// **د پښتو کرښې په منځ کې کوډ** (`1405-0012`، `C-1405-0004`).
  ///
  /// د پښتو توري وروسته یونیکوډ د شمېرو ډلې سرچپه کوي او «۱۴۰۵-۰۰۱۲»
  /// د «۰۰۱۲-۱۴۰۵» په بڼه ښکاري. د لوري نښې يې سموي.
  String serial(Object value) => '\u200E${num(value)}\u200E';
}

/// **د فایل مسیر د پښتو جملې په منځ کې** — پرته له دې «/home/school.db»
/// د «home/school.db/» په بڼه ښکاري. یوازې د ښودنې لپاره.
String ltrText(String value) => '\u2066$value\u2069';

/// «د دارالعلوم نور مدرسه» ← همداسې؛ «نور لېسه» ← «د نور لېسه».
///
/// د ادارو نومونه اکثره پخپله «د …» دي — نو «د + نوم» به «د د
/// دارالعلوم» لیکلی، او پر رسمي سند دا ښکاره تېروتنه ده.
///
/// یوازې په پښتو کې؛ نورې ژبې اضافت پخپله په جمله کې لري.
String ownerForm(String name) =>
    appLocale != AppLocale.ps || name.trimLeft().startsWith('د ')
    ? name.trimLeft()
    : 'د $name';
