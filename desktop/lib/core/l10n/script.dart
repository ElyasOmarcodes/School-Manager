import 'strings.dart';

/// **د پښتو توري په نورو ژبو کې** — د هغو نومونو لپاره چې ژباړه نه
/// لري (ولسوالۍ): «کوټ» په دري «کوت»، په عربي «كوت».
///
/// یوازې د پردې لپاره. په ډیټابیس کې اصلي نوم پاتې کېږي.
String lettersFor(String text, AppLocale locale) => switch (locale) {
  AppLocale.fa => _map(text, _dari),
  AppLocale.ar => _map(text, _arabic),
  _ => text,
};

String _map(String text, Map<String, String> table) {
  final out = StringBuffer();
  for (final r in text.runes) {
    final c = String.fromCharCode(r);
    out.write(table[c] ?? c);
  }
  return out.toString();
}

const _dari = {
  'ټ': 'ت', 'ډ': 'د', 'ړ': 'ر', 'ږ': 'ژ', 'ښ': 'ش', 'ځ': 'ز', 'څ': 'س', //
  'ڼ': 'ن', 'ګ': 'گ', 'ې': 'ی', 'ۍ': 'ی', 'ي': 'ی', 'ئ': 'ی', 'ك': 'ک',
};

const _arabic = {
  'ټ': 'ت', 'ډ': 'د', 'ړ': 'ر', 'ږ': 'ج', 'ښ': 'ش', 'ځ': 'ز', 'څ': 'س', //
  'ڼ': 'ن', 'ګ': 'غ', 'گ': 'غ', 'ې': 'ي', 'ۍ': 'ي', 'ی': 'ي', 'ک': 'ك',
  'پ': 'ب', 'چ': 'تش', 'ژ': 'ج', 'ۀ': 'ه', '\u200c': ' ',
};

/// متن له ښي لوري لوستل کېږي که له کیڼه — **د خپلو تورو له مخې**، نه د
/// پروګرام د ژبې. «Admission no.» په RTL کې «.Admission no» ښکاري، او
/// «15 marks» په «marks 15» بدلېږي. که توري ونه لري (یوازې شمېرې): `null`.
bool? readsRtl(Iterable<String> texts) {
  var latin = 0, arabic = 0;
  for (final t in texts) {
    for (final r in t.runes) {
      if (r >= 0x0620 && r <= 0x06ff && !(r >= 0x0660 && r <= 0x0669)) {
        if (r < 0x06f0 || r > 0x06f9) arabic++;
      } else if ((r | 0x20) >= 0x61 && (r | 0x20) <= 0x7a) {
        latin++;
      }
    }
  }
  if (latin == 0 && arabic == 0) return null;
  return arabic >= latin;
}
