import 'catalog.dart';
import 'strings.dart';

/// ═══════════════════════════════════════════════════════════
///  **ژباړه — پښتو متن پخپله کیلي ده.**
///
///  `tr('د شاګرد نوم')` په پښتو کې همدا متن ورکوي، او په نورو ژبو کې
///  د `catalog/` له جدولونو ژباړه. ولې همدا بڼه؟ ځکه چې کوډ لوستونکی
///  پاتې کېږي (نه `S.of(context).studentNameLabel`)، او یوه هېره شوې
///  ژباړه **هېڅکله تش ځای نه ښیي** — پښتو متن ښکاري، او
///  `test/l10n_test.dart` يې نښه کوي.
///
///  بدلېدونکې برخې: `tr('{0} شاګردان', [n])`. مفرد/جمع په ژباړه کې:
///  `{0} {0|student|students}` — دوه بڼې (۱ / نور)، یا درې بڼې د
///  عربي لپاره (۱ / ۲–۱۰ / ۱۱+).
/// ═══════════════════════════════════════════════════════════

/// روانه ژبه. **یوازې د اپ چوکاټ يې ټاکي** (`useLocale`)؛ دا ټول‌ځایي
/// ده ځکه چې PDF، رپوټونه او د محلي سرور ځوابونه `BuildContext` نه لري.
AppLocale appLocale = AppLocale.ps;

String tr(String ps, [List<Object?> args = const []]) =>
    trIn(appLocale, ps, args);

/// هغه کلیمه چې په پښتو کې دوه معناوې لري: «کرښې» د جدول هم دي (rows)
/// او د ځواب هم (lines). کیلي يې `معنا¦متن` ده؛ پښتو نه بدلېږي.
String trAs(String sense, String ps, [List<Object?> args = const []]) =>
    appLocale == AppLocale.ps
    ? trIn(AppLocale.ps, ps, args)
    : trIn(appLocale, '$sense¦$ps', args);

/// د SQL دننه یو ثابت متن: `SELECT ${trSql('فیس')} AS cat`.
String trSql(String ps) => "'${tr(ps).replaceAll("'", "''")}'";

/// په ټاکلې ژبه — د موبایل اپ کارن خپله ژبه لري، نه د کمپیوټر.
String trIn(AppLocale locale, String ps, [List<Object?> args = const []]) {
  final text = switch (locale) {
    AppLocale.ps => ps,
    AppLocale.fa => catalog[ps]?.$1 ?? ps,
    AppLocale.en => catalog[ps]?.$2 ?? ps,
    AppLocale.ar => catalog[ps]?.$3 ?? ps,
  };
  return args.isEmpty ? text : fillArgs(text, args);
}

final _slot = RegExp(r'\{(\d+)(?:\|([^{}]*))?\}');

/// `{0}` او `{0|student|students}` ډکوي.
String fillArgs(String text, List<Object?> args) =>
    text.replaceAllMapped(_slot, (m) {
      final i = int.parse(m[1]!);
      if (i >= args.length) return m[0]!;
      final forms = m[2]?.split('|');
      if (forms == null) return '${args[i]}';
      final n = _numberOf(args[i]);
      if (forms.length >= 3) {
        return n == 1
            ? forms[0]
            : (n >= 2 && n <= 10)
            ? forms[1]
            : forms[2];
      }
      return n == 1 ? forms.first : forms.last;
    });

/// شمېره له «۱۲» یا «1,250» څخه — کله چې متن دمخه بڼه لري.
int _numberOf(Object? v) {
  if (v is int) return v;
  final latin = StringBuffer();
  for (final r in '$v'.runes) {
    if (r >= 0x30 && r <= 0x39) latin.writeCharCode(r);
    if (r >= 0x6f0 && r <= 0x6f9) latin.write(r - 0x6f0);
    if (r >= 0x660 && r <= 0x669) latin.write(r - 0x660);
  }
  return int.tryParse(latin.toString()) ?? 0;
}

Map<String, String>? _reverse;

/// **په ډیټابیس کې پروت تلواله نوم** (د فیس ډول، د ازموینې ډول، ناسته…)
/// په روانه ژبه. که دا ارزښت د پروګرام خپل متن وي — په هره ژبه چې ثبت
/// شوی وي — ژباړل کېږي؛ د کارن خپل لیکلی نوم همداسې پاتې کېږي.
String trData(String value) => tr(sourceOf(value));

/// د یوې ژباړې پښتو کیلي؛ که ونه پېژندل شي، هماغه متن.
String sourceOf(String value) {
  if (catalog.containsKey(value)) return value;
  final r = _reverse ??= {
    for (final e in catalog.entries) ...{
      e.value.$3: e.key,
      e.value.$2: e.key,
      e.value.$1: e.key,
    },
  };
  return r[value] ?? value;
}
