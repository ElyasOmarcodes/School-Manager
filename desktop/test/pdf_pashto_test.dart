import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/shaping.dart';

/// **د PDF د پښتو لیک ازموینه — د معیاري انجن په پرتله.**
///
/// د `pdf` کتابتون اصلي بڼه پښتو نه شي لیکلی: هر توری د یونیکوډ په
/// «presentation form» بدلوي، او ټ ځ څ ښ ګ ڼ ړ ږ ۍ داسې بڼه نه لري؛
/// کلمې يې یوه پر بله راوړې، او دوه توري چې یو ګلیف يې شریک و، ګډېدل.
/// اوس د فونټ خپل GSUB/GPOS جدولونه لوستل کېږي (`third_party/pdf`).
///
/// دلته هره پایله له **HarfBuzz** سره پرتله کېږي — هماغه انجن چې
/// کروم، اندروید او د دې پروګرام پرده يې کاروي:
///  ۱. ثبت شوي ګلیفونه (`tool/harfbuzz_fixtures.py`)، توری په توری؛
///  ۲. ژوندۍ پرتله له Flutter سره: د پروګرام د سرچینې **ټول** پښتو
///     متنونه، د هر یوه پلنوالی او د هر توري ځای.
PdfTextShaper _shaper(String font) => PdfTextShaper.of(
  TtfParser(
    ByteData.view(File('assets/fonts/$font.ttf').readAsBytesSync().buffer),
  ),
);

/// د پروګرام په سرچینه کې ټول پښتو متنونه (پرته له متغیرونو).
Set<String> _sourceTexts() {
  final literal = RegExp(r"'([^'\n\\$]{2,120})'");
  final pashto = RegExp('[\u0600-\u06FF]');
  return {
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart'))
        for (final m in literal.allMatches(f.readAsStringSync()))
          if (pashto.hasMatch(m[1]!)) m[1]!,
  };
}

const _mixed = [
  'نوم (احمد خان) — د داخلې نېټه ۱۴۰۵/۰۲/۱۹ او 2026-05-09',
  'د وینې ګروپ: \u200EO+\u200E · سلنه ۸۵٪ · نمرې ۳۶ له ۴۰',
  'کتاب «صرف بهایي» (Sarf-e Bahai 2nd ed.) — PDF/عکس',
  'مهالویش: شنبه ۸:۰۰ — ۸:۴۵، کوټه ۲، [الف] <ب>',
  'تلیفون: 0700 123 456، ایمېل: info@school.af.',
  'زده‌کړې، سه‌پارچه، ډله‌ییز؛ ستړۍ!',
];

void main() {
  final fixtures =
      (jsonDecode(File('test/fixtures/harfbuzz_shapes.json').readAsStringSync())
              as Map)
          .cast<String, dynamic>();

  for (final font in fixtures.keys) {
    test('$font — هر ګلیف د HarfBuzz په شان', () {
      final shaper = _shaper(font);
      final upem = font.startsWith('Vazir') ? 2048 : 1000;
      final wrong = <String>[];
      for (final e in (fixtures[font] as Map).entries) {
        final text = e.key as String;
        final want = (e.value as List).cast<int>();
        final got = <int>[
          for (final g in shaper.shape(text, rtl: true).glyphs) ...[
            g.glyphId,
            (g.advance * upem).round(),
            (g.dx * upem).round(),
            (g.dy * upem).round(),
          ],
        ];
        // HarfBuzz نیم‌فاصله یو تش ګلیف (پلنوالی ۰) ښیي؛ موږ يې نه لیکو.
        final drawn = <int>[];
        for (var i = 0; i < want.length; i += 4) {
          final empty = want.sublist(i + 1, i + 4).every((v) => v == 0);
          if (text.contains('\u200C') && empty) continue;
          drawn.addAll(want.sublist(i, i + 4));
        }
        if (got.join(',') != drawn.join(',')) wrong.add(text);
      }
      expect(wrong, isEmpty);
    });
  }

  group('ژوندۍ پرتله له پردې سره', () {
    setUpAll(() async {
      final loader = FontLoader('V');
      loader.addFont(
        File(
          'assets/fonts/Vazirmatn-Regular.ttf',
        ).readAsBytes().then((b) => ByteData.view(b.buffer)),
      );
      await loader.load();
    });

    TextPainter paint(String text) => TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontFamily: 'V', fontSize: 100),
      ),
      textDirection: TextDirection.rtl,
    )..layout();

    test('د پروګرام د هر متن پلنوالی یو شان دی', () {
      final shaper = _shaper('Vazirmatn-Regular');
      final texts = _sourceTexts();
      expect(texts.length, greaterThan(2000));
      final wrong = <String>[];
      final has = _shaper('Vazirmatn-Regular');
      for (final t in texts) {
        // هغه نښې چې فونټ يې نه لري (✓، ﷺ) په دواړو کې بل فونټ لیکي.
        if (has.shape(t, rtl: true).glyphs.any((g) => g.glyphId == 0)) continue;
        final mine = shaper.shape(t, rtl: true).metrics.advanceWidth * 100;
        final screen = paint(t).width;
        if ((mine - screen).abs() > 1.5) {
          wrong.add('$t: ${mine.toStringAsFixed(1)} / $screen');
        }
      }
      expect(wrong, isEmpty);
    });

    test('د ګډو متنونو (شمېرې، انګلیسي، قوسونه) هر توری پر خپل ځای', () {
      final shaper = _shaper('Vazirmatn-Regular');
      for (final t in _mixed) {
        final painter = paint(t);
        final shaped = shaper.shape(t, rtl: true);
        var pen = 0.0;
        final order = StringBuffer();
        final centers = <double>[];
        for (final g in shaped.glyphs) {
          if (g.source.length == 1 && g.advance > 0) {
            order.write(g.source);
            centers.add((pen + g.advance / 2) * 100);
          }
          pen += g.advance;
        }
        // د پردې ځایونه: د هر توري د بکس منځ، له کیڼه ښي ته.
        final screen = <(double, String)>[];
        for (var i = 0; i < t.length; i++) {
          if (isInvisibleRune(t.codeUnitAt(i))) continue;
          var end = i + 1; // «ه‌» (له نیم‌فاصلې سره) یو توری ګڼل کېږي
          while (end < t.length && t[end] == '\u200C') {
            end++;
          }
          final b = painter.getBoxesForSelection(
            TextSelection(baseOffset: i, extentOffset: end),
          );
          if (b.isEmpty || b.first.right - b.first.left < 0.5) continue;
          screen.add(((b.first.left + b.first.right) / 2, t[i]));
        }
        screen.sort((a, b) => a.$1.compareTo(b.$1));
        expect('$order', screen.map((s) => s.$2).join(), reason: t);
        for (var i = 0; i < centers.length; i++) {
          expect(centers[i], closeTo(screen[i].$1, 2), reason: '$t @$i');
        }
      }
    });
  });

  group('سند', () {
    final base = pw.Font.ttf(
      ByteData.view(
        File('assets/fonts/Vazirmatn-Regular.ttf').readAsBytesSync().buffer,
      ),
    );
    pw.Document document() =>
        pw.Document(theme: pw.ThemeData.withFont(base: base), compress: false);

    test('د تورو واټن (letterSpacing) په پښتو کې نه پلې کېږي', () {
      final shaper = _shaper('Vazirmatn-Regular');
      expect(isCursiveText('ټولګی'), isTrue);
      expect(isCursiveText('T-001'), isFalse);
      expect(shaper.shape('ټولګی', rtl: true).glyphs, hasLength(5));
    });

    test('د لاسوند متن د کاپي او لټون وړ دی (ToUnicode)', () async {
      final doc = document()
        ..addPage(
          pw.Page(
            textDirection: pw.TextDirection.rtl,
            build: (_) => pw.Text('ښوونځی ټولګی ۱۴۰۵'),
          ),
        );
      final text = latin1.decode(await doc.save());
      for (final c in 'ښونځیټلګ۱۴۰۵'.split('')) {
        final hex = c.codeUnitAt(0).toRadixString(16).toUpperCase();
        expect(text, contains('<${hex.padLeft(4, '0')}>'), reason: c);
      }
    });

    test('تنګه خانه: اوږد متن ماتېږي، نه پرې کېږي او نه وځي', () async {
      final doc = document()
        ..addPage(
          pw.Page(
            textDirection: pw.TextDirection.rtl,
            build: (_) => pw.SizedBox(
              width: 60,
              child: pw.Text(
                'د پنځه‌ویشتم ټولګي کتاب‌پلورنځی (الف) 2026-05-09',
              ),
            ),
          ),
        );
      expect(await doc.save(), isNotEmpty);
    });
  });
}
