/// **پیسې په تورو** — «دوه زره او پنځه سوه».
///
/// په رسید کې یوازې شمېره بس نه ده: «۲۵۰۰» په یوه صفر «۲۵۰۰۰» کېږي،
/// خو «دوه زره او پنځه سوه» څوک نه شي بدلولی. له همدې امله هر بانکي
/// او رسمي سند اندازه دوه ځله لیکي.
library;

import '../l10n/strings.dart';
import '../l10n/tr.dart';

const _ones = [
  'صفر', 'یو', 'دوه', 'درې', 'څلور', 'پنځه', 'شپږ', 'اووه', 'اته', 'نهه', //
  'لس', 'یوولس', 'دوولس', 'دیارلس', 'څوارلس', 'پنځلس', 'شپاړس', 'اوولس',
  'اتلس', 'نولس',
];
const _twenties = [
  'شل', 'یوویشت', 'دوه‌ویشت', 'درویشت', 'څلېرویشت', 'پنځه‌ویشت', 'شپږویشت', //
  'اوه‌ویشت', 'اته‌ویشت', 'نهه‌ویشت',
];
const _tens = [
  '', '', '', 'دېرش', 'څلوېښت', 'پنځوس', 'شپېته', 'اویا', 'اتیا', 'نوي', //
];

String _below100(int n) {
  if (n < 20) return _ones[n];
  if (n < 30) return _twenties[n - 20];
  final t = _tens[n ~/ 10], o = n % 10;
  return o == 0 ? t : '${_ones[o]} $t';
}

String _below1000(int n) {
  final h = n ~/ 100, r = n % 100;
  return [
    if (h == 1) 'سل' else if (h > 1) '${_ones[h]} سوه',
    if (r > 0) _below100(r),
  ].join(' او ');
}

/// اندازه په روانه ژبه، په تورو — ۰ تر ۹۹۹٬۹۹۹٬۹۹۹.
String moneyWords(int value, [AppLocale? locale]) =>
    switch (locale ?? appLocale) {
      AppLocale.ps => pashtoWords(value),
      AppLocale.fa => dariWords(value),
      AppLocale.en => englishWords(value),
      AppLocale.ar => arabicWords(value),
    };

String pashtoWords(int value) {
  if (value < 0) return 'منفي ${pashtoWords(-value)}';
  if (value == 0) return _ones[0];
  final m = value ~/ 1000000, k = (value ~/ 1000) % 1000, r = value % 1000;
  return [
    if (m == 1) 'یو میلیون' else if (m > 1) '${_below1000(m)} میلیونه',
    if (k == 1) 'زر' else if (k > 1) '${_below1000(k)} زره',
    if (r > 0) _below1000(r),
  ].join(' او ');
}

// ── دري ──────────────────────────────────────────────────

const _faOnes = [
  'صفر', 'یک', 'دو', 'سه', 'چهار', 'پنج', 'شش', 'هفت', 'هشت', 'نه', //
  'ده', 'یازده', 'دوازده', 'سیزده', 'چهارده', 'پانزده', 'شانزده', 'هفده',
  'هجده', 'نوزده',
];
const _faTens = [
  '', '', 'بیست', 'سی', 'چهل', 'پنجاه', 'شصت', 'هفتاد', 'هشتاد', 'نود', //
];
const _faHundreds = [
  '', 'یک‌صد', 'دوصد', 'سه‌صد', 'چهارصد', 'پنج‌صد', 'شش‌صد', 'هفت‌صد', //
  'هشت‌صد', 'نه‌صد',
];

String _fa1000(int n) {
  final h = n ~/ 100, r = n % 100;
  return [
    if (h > 0) _faHundreds[h],
    if (r > 0 && r < 20) _faOnes[r],
    if (r >= 20) _faTens[r ~/ 10],
    if (r >= 20 && r % 10 > 0) _faOnes[r % 10],
  ].join(' و ');
}

String dariWords(int value) {
  if (value < 0) return 'منفی ${dariWords(-value)}';
  if (value == 0) return _faOnes[0];
  final m = value ~/ 1000000, k = (value ~/ 1000) % 1000, r = value % 1000;
  return [
    if (m > 0) '${_fa1000(m)} میلیون',
    if (k == 1) 'یک هزار' else if (k > 1) '${_fa1000(k)} هزار',
    if (r > 0) _fa1000(r),
  ].join(' و ');
}

// ── انګلیسي ───────────────────────────────────────────────

const _enOnes = [
  'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', //
  'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
  'sixteen', 'seventeen', 'eighteen', 'nineteen',
];
const _enTens = [
  '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', //
  'eighty', 'ninety',
];

String _en1000(int n) {
  final h = n ~/ 100, r = n % 100;
  final rest = r < 20
      ? _enOnes[r]
      : r % 10 == 0
      ? _enTens[r ~/ 10]
      : '${_enTens[r ~/ 10]}-${_enOnes[r % 10]}';
  if (h == 0) return rest;
  return r == 0 ? '${_enOnes[h]} hundred' : '${_enOnes[h]} hundred and $rest';
}

String englishWords(int value) {
  if (value < 0) return 'minus ${englishWords(-value)}';
  if (value == 0) return _enOnes[0];
  final m = value ~/ 1000000, k = (value ~/ 1000) % 1000, r = value % 1000;
  return [
    if (m > 0) '${_en1000(m)} million',
    if (k > 0) '${_en1000(k)} thousand',
    // «two thousand and five» — «and» یوازې تر سلو کم پاتې سره.
    if (r > 0 && r < 100 && value > 1000) 'and',
    if (r > 0) _en1000(r),
  ].join(' ');
}

// ── عربي ─────────────────────────────────────────────────
//
// «أفغاني» مذکر دی، نو ۳–۱۰ د «ة» بڼه اخلي (ثلاثة، عشرة).

const _arOnes = [
  'صفر', 'واحد', 'اثنان', 'ثلاثة', 'أربعة', 'خمسة', 'ستة', 'سبعة', //
  'ثمانية', 'تسعة', 'عشرة', 'أحد عشر', 'اثنا عشر', 'ثلاثة عشر', 'أربعة عشر',
  'خمسة عشر', 'ستة عشر', 'سبعة عشر', 'ثمانية عشر', 'تسعة عشر',
];
const _arTens = [
  '', '', 'عشرون', 'ثلاثون', 'أربعون', 'خمسون', 'ستون', 'سبعون', //
  'ثمانون', 'تسعون',
];
const _arHundreds = [
  '', 'مائة', 'مائتان', 'ثلاثمائة', 'أربعمائة', 'خمسمائة', 'ستمائة', //
  'سبعمائة', 'ثمانمائة', 'تسعمائة',
];

String _ar1000(int n) {
  final h = n ~/ 100, r = n % 100;
  return [
    if (h > 0) _arHundreds[h],
    if (r > 0 && r < 20) _arOnes[r],
    if (r >= 20 && r % 10 > 0) _arOnes[r % 10],
    if (r >= 20) _arTens[r ~/ 10],
  ].join(' و');
}

/// «ألف، ألفان، ثلاثة آلاف، أحد عشر ألفًا، مائة ألف».
String _arGroup(int n, String one, String two, String few, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  final r = n % 100;
  final word = r >= 3 && r <= 10
      ? few
      : r >= 11
      ? many
      : one;
  return '${_ar1000(n)} $word';
}

String arabicWords(int value) {
  if (value < 0) return 'ناقص ${arabicWords(-value)}';
  if (value == 0) return _arOnes[0];
  final m = value ~/ 1000000, k = (value ~/ 1000) % 1000, r = value % 1000;
  return [
    if (m > 0) _arGroup(m, 'مليون', 'مليونان', 'ملايين', 'مليونًا'),
    if (k > 0) _arGroup(k, 'ألف', 'ألفان', 'آلاف', 'ألفًا'),
    if (r > 0) _ar1000(r),
  ].join(' و');
}
