import 'package:flutter/widgets.dart';

import 'words.dart';

/// د اپ ژبه. کارن يې پخپله ټاکي؛ د ښوونځي د کمپیوټر له ژبې سره تړاو نه لري.
enum AppLang {
  ps('پښتو'),
  fa('دری'),
  en('English'),
  ar('العربية');

  final String label;
  const AppLang(this.label);
  TextDirection get direction =>
      this == en ? TextDirection.ltr : TextDirection.rtl;
  static AppLang? of(String? code) => values.asNameMap()[code];
}

/// روانه ژبه — د خبرتیاوو کوډ `BuildContext` نه لري، نو ټول‌ځایي ده.
final ValueNotifier<AppLang> appLang = ValueNotifier(AppLang.ps);

/// پښتو متن پخپله کیلي ده؛ ژباړې په `words.dart` کې — هماغه دود لکه په
/// ډیسکټاپ کې. `tr('{0} ورځې', [n])`، مفرد/جمع: `{0} {0|day|days}`.
String tr(String ps, [List<Object?> args = const []]) {
  final w = words[ps];
  final text = switch (appLang.value) {
    AppLang.ps => ps,
    AppLang.fa => w?.$1 ?? ps,
    AppLang.en => w?.$2 ?? ps,
    AppLang.ar => w?.$3 ?? ps,
  };
  return args.isEmpty ? text : fillArgs(text, args);
}

final _slot = RegExp(r'\{(\d+)(?:\|([^{}]*))?\}');

String fillArgs(String text, List<Object?> args) =>
    text.replaceAllMapped(_slot, (m) {
      final v = args[int.parse(m[1]!)];
      final forms = m[2]?.split('|');
      if (forms == null) return v is int ? num_(v) : '$v';
      final n = v is int ? v : int.tryParse(latinDigits('$v')) ?? 0;
      if (forms.length < 3) return n == 1 ? forms.first : forms.last;
      return n == 1
          ? forms[0]
          : n >= 2 && n <= 10
          ? forms[1]
          : forms[2];
    });

/// د ښودنې شمېرې: پښتو/دري ۰–۹، عربي ٠–٩، انګلیسي 0–9.
String num_(Object? v) {
  final zero = switch (appLang.value) {
    AppLang.en => 0x30,
    AppLang.ar => 0x660,
    _ => 0x6f0,
  };
  final s = '$v';
  if (zero == 0x30) return s;
  return String.fromCharCodes([
    for (final c in s.codeUnits) c >= 0x30 && c <= 0x39 ? zero + c - 0x30 : c,
  ]);
}

/// «۱٬۲۵۰»
String money(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer(v < 0 ? '\u200e-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) {
      b.write(appLang.value == AppLang.en ? ',' : '٬');
    }
    b.write(s[i]);
  }
  return num_(b);
}

/// ۸۷٫۵ → «۸۷٫۵»؛ بشپړه شمېره بې له اعشاریې.
String decimal(num v) {
  final t = v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  return num_(appLang.value == AppLang.en ? t : t.replaceAll('.', '٫'));
}

String percent(num v) => tr('{0}٪', [decimal(v)]);

String latinDigits(String s) => String.fromCharCodes([
  for (final c in s.codeUnits)
    c >= 0x6f0 && c <= 0x6f9
        ? c - 0x6f0 + 0x30
        : c >= 0x660 && c <= 0x669
        ? c - 0x660 + 0x30
        : c,
]);

/// لاتیني کوډ یا شمېره د پښتو جملې په منځ کې: لوری يې نه ګډوډېږي.
String ltr(String s) => '\u2066$s\u2069';

/// د متن لوری له خپلو تورو ټاکل کېږي — پښتو نوم په انګلیسي اپ کې هم سم وي.
TextDirection directionOf(String s) {
  for (final c in s.runes) {
    if ((c >= 0x590 && c <= 0x8ff) || (c >= 0xfb50 && c <= 0xfefc)) {
      return TextDirection.rtl;
    }
    if ((c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a)) {
      return TextDirection.ltr;
    }
  }
  return appLang.value.direction;
}
