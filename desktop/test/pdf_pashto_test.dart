import 'dart:io';

import 'package:bidi/bidi.dart' as bidi;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

/// **د PDF د پښتو تورو ازموینه.**
///
/// د `pdf` کتابتون عربي شکل‌ورکوونکی د پښتو توري (ټ ځ څ ښ ګ ڼ ډ ړ ږ ۍ)
/// نه پېژندل، او Vazirmatn د «ې» منځنۍ بڼه نه لرله — نو په هر PDF کې
/// (رپوټونه، مهالویش، کارتونه، د نومرو پاڼه) دا توري نانښتي یا ګډوډ
/// چاپېدل. دا ازموینه هغه وصله ساتي:
///
///  ۱. `third_party/bidi` هر توري ته سمه بڼه (لومړۍ/منځنۍ/وروستۍ) ورکوي؛
///  ۲. `Vazirmatn-Pdf-*.ttf` د هرې بڼې کوډ ته یو ریښتینی ګلیف لري.
void main() {
  /// د منطقي متن بصري کوډونه — هغه څه چې PDF يې رسموي.
  List<int> visual(String s) =>
      bidi.BidiString.fromLogical(s).paragraphs.first.bidiText.toList();

  // د PUA کوډونه — له tool/make_pdf_fonts.py سره برابر.
  const forms = {
    0x067C: [0xF500, 0xF501, 0xF502], // ټ: fina, init, medi
    0x0681: [0xF503, 0xF504, 0xF505], // ځ
    0x0685: [0xF506, 0xF507, 0xF508], // څ
    0x069A: [0xF509, 0xF50A, 0xF50B], // ښ
    0x06AB: [0xF50C, 0xF50D, 0xF50E], // ګ
    0x06BC: [0xF50F, 0xF510, 0xF511], // ڼ
    0x0689: [0xF512], // ډ
    0x0693: [0xF515], // ړ
    0x0696: [0xF518], // ږ
    0x06CD: [0xF51B], // ۍ
  };

  group('شکل‌ورکول', () {
    test('ښوونځی — ښ لومړۍ بڼه، ځ منځنۍ', () {
      final v = visual('ښوونځی');
      expect(v, contains(0xF50A), reason: 'ښ لومړۍ (init)');
      expect(v, contains(0xF505), reason: 'ځ منځنۍ (medi)');
      expect(v, isNot(contains(0x069A)), reason: 'جلا ښ پاتې نه شي');
    });

    test('ټولګی — ټ لومړۍ، ګ منځنۍ', () {
      final v = visual('ټولګی');
      expect(v, contains(0xF501));
      expect(v, contains(0xF50E));
    });

    test('پښتو — ښ منځنۍ؛ کرښه — له ر وروسته ښ لومړۍ', () {
      expect(visual('پښتو'), contains(0xF50B));
      // ر کیڼ لوري ته نه نښلي — نو ورپسې ښ له سره پیلېږي.
      expect(visual('کرښه'), contains(0xF50A));
    });

    test('ښي ته نښلېدونکي: ډېر، ستړۍ، اوږد، ګډوډ', () {
      expect(visual('ګډوډ'), contains(0xF512), reason: 'ډ وروستۍ');
      // ړ وروستۍ؛ ورپسې ۍ جلا ده (ړ کیڼ ته نه نښلي) — سمه ده.
      expect(visual('ستړۍ'), containsAll([0xF515, 0x06CD]));
      // د یوه نښلېدونکي توري وروسته ۍ وروستۍ بڼه اخلي.
      expect(visual('سپینۍ'), contains(0xF51B));
      // «لږ»: ل نښلي، نو ږ وروستۍ بڼه اخلي. («اوږد» کې و نه نښلي.)
      expect(visual('لږ'), contains(0xF518));
      expect(visual('اوږد'), contains(0x0696));
    });

    test('مېنه — ې منځنۍ (FBE7)، پېژند', () {
      expect(visual('مېنه'), contains(0xFBE7));
      expect(visual('پېژند'), contains(0xFBE7));
    });

    test('جلا توری خپله بڼه ساتي', () {
      expect(visual('ښ'), [0x069A]);
    });
  });

  group('فونټ', () {
    for (final w in ['Regular', 'Bold']) {
      test('Vazirmatn-Pdf-$w د هرې بڼې ګلیف لري', () {
        final bytes = File('assets/fonts/Vazirmatn-Pdf-$w.ttf').readAsBytesSync();
        final ttf = TtfParser(bytes.buffer.asByteData());
        final missing = <String>[];
        for (final e in forms.entries) {
          for (final code in [e.key, ...e.value]) {
            final g = ttf.charToGlyphIndexMap[code];
            if (g == null || g == 0) missing.add(code.toRadixString(16));
          }
        }
        for (final code in [0xFBE4, 0xFBE5, 0xFBE6, 0xFBE7]) {
          final g = ttf.charToGlyphIndexMap[code];
          if (g == null || g == 0) missing.add(code.toRadixString(16));
        }
        expect(missing, isEmpty, reason: 'ورک ګلیفونه: $missing');
      });
    }
  });
}
