import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/features/id_cards/card_art.dart'
    show CardArtPainter;
import 'package:school_manager/features/id_cards/card_canvas.dart';
import 'package:school_manager/features/id_cards/card_glyphs.dart';
import 'package:school_manager/features/id_cards/card_layout.dart';
import 'package:school_manager/features/id_cards/card_pdf.dart';

/// **د نویو کارت ډیزاینونو ازموینه — هره برخه، تر کوچني جزئیاته.**
///
///  ۱. هره ډله یوه (او یوازې یوه) دوه مخیزه تلواله کینډۍ لري.
///  ۲. JSON ته لېږد او بېرته — بڼې، شا مخ او نوې ځانګړتیاوې نه ورکېږي.
///  ۳. هره ساحه د کارت دننه ده (له څنډې نه وځي).
///  ۴. د هرې ساحې متن له ریښتیني ارزښته راځي (نښه‌لرونکې کرښې).
///  ۵. PDF: د هرې مخکنۍ پاڼې وروسته د شا پاڼه، او هنداره شوې.
///  ۶. د هرې کینډۍ مخ او شا عکس (golden) — چې بصري بدلون ونه تښتي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFonts();
    activeCalendarSystem = CalendarSystem.jalali;
  });
  tearDownAll(() => activeCalendarSystem = null);

  const audiences = ['student', 'teacher', 'staff'];

  /// هره تیاره کینډۍ — روښانه (تلواله) او تیاره دواړه.
  final all = [for (final a in audiences) ...builtInCardTemplates(a)];

  group('تلوالې کینډۍ', () {
    test('هره ډله درې بېلې بڼې لري: نرم نقش، ساده، ډک رنګ', () {
      expect(
        [
          for (final a in audiences)
            builtInCardTemplates(a).first.layout.art!.style,
        ],
        ['diploma', 'banknote', 'passport'],
      );
      expect({for (final t in all) t.key}, hasLength(9));
      expect({for (final t in all) t.name}, hasLength(9));
      expect(
        [
          for (final a in audiences)
            builtInCardTemplates(a)[1].layout.art!.style,
        ],
        ['plainTop', 'plainSide', 'plainBase'],
      );
      for (final t in all) {
        final a = t.key;
        expect(
          builtInCardTemplates(t.audience),
          contains(predicate((BuiltInTemplate x) => x.key == t.key)),
        );
        expect(t.isPortrait, isTrue, reason: '$a عمودي دی');
        expect(t.widthMm, cr80HeightMm);
        expect(t.heightMm, cr80WidthMm);
        expect(t.layout.hasBack, isTrue, reason: '$a شا مخ لري');
        expect(t.layout.art, isNotNull, reason: '$a هنري شالید لري');
        expect(t.layout.art!.back, isFalse);
        expect(t.layout.back!.art!.back, isTrue);
        expect(t.layout.back!.art!.style, t.layout.art!.style);
      }
    });

    test('پخواني نومونه نور نشته', () {
      for (final t in all) {
        expect(legacyCardTemplateNames, isNot(contains(t.name)));
      }
    });

    test('هره کینډۍ اړینې ساحې لري (نوم، انځور، نمبر، QR)', () {
      for (final t in all) {
        final a = t.key;
        final l = t.layout;
        final kinds = {
          ...l.fields.map((f) => f.kind),
          ...l.back!.fields.map((f) => f.kind),
        };
        for (final k in [
          CardFieldKind.fullName,
          CardFieldKind.photo,
          CardFieldKind.idNo,
          CardFieldKind.qr,
          CardFieldKind.expiry,
          CardFieldKind.schoolName,
        ]) {
          expect(kinds, contains(k), reason: '$a باید $k ولري');
        }
      }
    });

    test('هره ساحه د کارت دننه ده — له څنډې نه وځي', () {
      for (final t in all) {
        final a = t.key;
        final l = t.layout;
        for (final side in [l, l.back!]) {
          for (final f in side.fields) {
            final w = f.w > 0 ? f.w : (1 - f.x - 0.04);
            expect(f.x, inInclusiveRange(0, 1), reason: '$a ${f.kind} x');
            expect(f.y, inInclusiveRange(0, 1), reason: '$a ${f.kind} y');
            expect(
              f.x + w,
              lessThanOrEqualTo(1.0001),
              reason: '$a ${f.kind} w',
            );
            if (f.kind.isBox) {
              expect(
                f.y + f.h,
                lessThanOrEqualTo(1.0001),
                reason: '$a ${f.kind} h',
              );
            } else {
              // متن: لوړوالی ≈ اندازه × کرښې × ۱.۳
              final textH = f.fontScale * f.maxLines * 1.3;
              expect(
                f.y + textH,
                lessThanOrEqualTo(1.0),
                reason: '$a ${f.kind} له ښکته وتلی',
              );
            }
          }
        }
      }
    });

    test('QR د سکین لپاره کافي لوی دی (لږ تر لږه ۱۵ ملي‌متره)', () {
      for (final t in all) {
        final a = t.key;
        final l = t.layout;
        final qrs = [
          ...l.fields,
          ...l.back!.fields,
        ].where((f) => f.kind == CardFieldKind.qr);
        expect(qrs, isNotEmpty);
        final biggest = qrs
            .map((f) => f.w * cr80HeightMm)
            .reduce((x, y) => x > y ? x : y);
        expect(biggest, greaterThanOrEqualTo(15), reason: a);
      }
    });
  });

  group('JSON', () {
    test('بڼې، شا مخ او نوې ځانګړتیاوې له لېږده روغې راوځي', () {
      for (final t in all) {
        final a = t.key;
        final l = t.layout;
        final back = CardLayout.decode(l.encode());
        expect(back.encode(), l.encode(), reason: a);
        expect(back.art!.style, l.art!.style);
        expect(back.back!.art!.back, isTrue);
        expect(back.back!.fields.length, l.back!.fields.length);
        final photo = back.fields.firstWhere(
          (f) => f.kind == CardFieldKind.photo,
        );
        final orig = l.fields.firstWhere((f) => f.kind == CardFieldKind.photo);
        expect(photo.radius, orig.radius);
        expect(photo.shape, orig.shape);
        final cell = back.fields.firstWhere((f) => f.icon != null);
        expect(cell.fits, isTrue);
        expect(cardIcons, contains(cell.icon));
        expect(photo.borderColor, orig.borderColor);
      }
    });

    test('زوړ JSON (پرته له نویو کلیو) لا هم لوستل کېږي', () {
      const old =
          '{"bg":4294967295,"band":4283195349,"bandH":0.26,'
          '"bandSide":"top","radius":0.07,"fields":[{"kind":"fullName",'
          '"x":0.29,"y":0.34,"w":0.44,"h":0,"fs":0.11,"b":true,'
          '"c":4279968554,"a":"start","v":true}]}';
      final l = CardLayout.decode(old);
      expect(l.fields.single.kind, CardFieldKind.fullName);
      expect(l.fields.single.radius, -1);
      expect(l.fields.single.label, isNull);
      expect(l.fields.single.maxLines, 1);
      expect(l.shapes, isEmpty);
      expect(l.hasBack, isFalse);
    });

    test('خراب JSON تش کارت جوړوي، نه استثنا', () {
      expect(CardLayout.decode('{not json').fields, isEmpty);
      expect(CardLayout.decode(null).fields, isEmpty);
    });

    test('SVG د هرې بڼې لپاره یو عنصر لري', () {
      // د کارن زاړه ډیزاینونه لا هم په بڼو (shapes) رسمېږي.
      const shapes = [
        CardShape.poly(
          [0, 0, 1, 0, 1, 0.4, 0, 0.3],
          color: 0xFF1E3A8A,
          color2: 0xFF2563EB,
        ),
        CardShape.ellipse(x: 0.1, y: 0.1, w: 0.4, h: 0.3, color: 0x22FFFFFF),
      ];
      final svg = shapesToSvg(shapes, 153, 242);
      final count = RegExp('<(path|ellipse) ').allMatches(svg).length;
      expect(count, shapes.length);
      expect(svg, contains('linearGradient'));
    });
  });

  group('متن', () {
    final v = _sample('student');
    const ps = AppLocale.ps;

    test('نښه‌لرونکې کرښه «ولد» نه زیاتوي', () {
      expect(
        v.textFor(CardFieldKind.fatherName, ps, labelled: true),
        'عبدالرحمن',
      );
      expect(v.textFor(CardFieldKind.fatherName, ps), 'ولد عبدالرحمن');
    });

    test('نېټې په شمسي کلیز او ختیځو شمېرو', () {
      final t = v.textFor(CardFieldKind.expiry, ps, labelled: true);
      expect(t, '۱۴۰۵/۰۹/۳۰');
      expect(v.textFor(CardFieldKind.expiry, ps), 'تر ۱۴۰۵/۰۹/۳۰ پورې');
      expect(v.textFor(CardFieldKind.issued, ps), '۱۴۰۵/۰۸/۱۲');
    });

    test('د ښوونځي پته، تلیفون او د وینې ګروپ', () {
      expect(v.textFor(CardFieldKind.address, ps), contains('کابل'));
      expect(
        v.textFor(CardFieldKind.schoolPhone, ps),
        '\u200E۰۷۸۸۱۲۳۴۵۶\u200E',
      );
      expect(v.textFor(CardFieldKind.bloodGroup, ps), 'O+\u200E');
    });
  });

  // ═══════════════════════════════════════════════════════
  group('هېڅ متن پر بل نه ورځي', () {
    final long = CardValues(
      schoolName: 'د حضرت عمر فاروق رضی الله عنه عالي لیسه او دارالحفاظ',
      fullName: 'عبدالرحمن سلیمان‌خېل ابن مولوي عبدالواحد',
      fatherName: 'مولوي عبدالواحد سلیمان‌خېل',
      idNo: '1447-000042',
      className: 'درجه سادسه (عالیه دوم) — ب',
      jobTitle: 'د حدیثو او تفسیر لوی استاد',
      yearLabel: '1405-1406',
      phone: '+93 700 123 456',
      schoolAddress:
          'د ننګرهار ولایت، د بهسودو ولسوالۍ، د سره کلي عمومي سړک، دویم پوړ',
      schoolPhone: '+93 788 123 456',
      bloodGroup: 'AB-',
      expiresOn: DateTime(2026, 12, 21),
      issuedOn: DateTime(2026, 11, 3),
    );

    test('هر اوږد متن په خپله خانه کې بشپړ ځایېږي', () {
      for (final t in all) {
        final a = t.key;
        final l = t.layout;
        for (final f in [...l.fields, ...l.back!.fields]) {
          if (!f.fits) continue;
          final text = long.textFor(
            f.kind,
            AppLocale.ps,
            staticText: f.text,
            labelled: f.icon != null,
          );
          expect(text, isNotEmpty, reason: f.kind.label);
          // د کارت پلنوالی ۵۴۰ پکسله ګڼو.
          var w = f.w * 540;
          var h = f.h * 856;
          if (f.icon != null) {
            w = cellGeometry(f, w, h, 856).textW;
            h *= 0.54;
          }
          final fs = fitCardText(
            f,
            text,
            size: f.fontScale * 856,
            width: w,
            height: h,
          );
          final tp = TextPainter(
            text: TextSpan(
              text: text,
              style: TextStyle(
                fontFamily: cardFontFamily(f),
                fontFamilyFallback: const ['Vazirmatn', 'NotoNaskhArabic'],
                fontWeight: f.bold ? FontWeight.w700 : FontWeight.w500,
                fontSize: fs,
              ),
            ),
            textDirection: TextDirection.rtl,
          )..layout(maxWidth: f.maxLines == 1 ? double.infinity : w);
          expect(tp.width, lessThanOrEqualTo(w + 0.5), reason: '$a $text');
          expect(
            tp.computeLineMetrics().length,
            lessThanOrEqualTo(f.maxLines),
            reason: '$a $text',
          );
          // په چاپ کې لږ تر لږه ۱.۲ ملي‌متره توری — لا هم لوستل کېږي.
          expect(fs, greaterThan(12), reason: '$a نالوستونکی وړوکی: $text');
        }
      }
    });

    test('د یوه مخ هېڅ دوه ساحې یوه پر بله نه دي', () {
      for (final t in all) {
        final a = t.key;
        final l = t.layout;
        for (final side in [l, l.back!]) {
          Rect rect(CardField f) => Rect.fromLTWH(
            f.x,
            f.y,
            f.w,
            // لاسلیک: د کرښې ځای + یوه کرښه متن.
            f.h > 0 ? f.h : 0.045 + f.fontScale * 1.3,
          ).deflate(0.0005);
          for (var i = 0; i < side.fields.length; i++) {
            for (var j = i + 1; j < side.fields.length; j++) {
              final x = side.fields[i];
              final y = side.fields[j];
              expect(
                rect(x).overlaps(rect(y)),
                isFalse,
                reason: '$a: ${x.kind.label} او ${y.kind.label}',
              );
            }
          }
        }
      }
    });
  });

  group('رنګونه', () {
    test('هر ترکیب مخ او شا دواړه بدلوي، او بېرته هماغسې راګرځي', () {
      for (final t in all) {
        final l = t.layout;
        final colours = cardPalettes(l.art!.style);
        expect(colours, hasLength(4));
        for (final p in colours.skip(1)) {
          final next = repaletteCard(l, p);
          expect(paletteOf(next.art!).key, p.key);
          expect(paletteOf(next.back!.art!).key, p.key);
          expect(next.back!.art!.back, isTrue);
          expect(next.encode(), isNot(l.encode()));
          // ځایونه نه بدلېږي.
          expect(
            [for (final f in next.fields) (f.x, f.y, f.w, f.h)],
            [for (final f in l.fields) (f.x, f.y, f.w, f.h)],
          );
          expect(repaletteCard(next, colours.first).encode(), l.encode());
        }
      }
    });

    test('د کارن خپل رنګ نه بدلېږي', () {
      final l = builtInCardTemplates('student').first.layout;
      final mine = l.copyWith(
        fields: [l.fields.first.copyWith(color: 0xFFABCDEF)],
      );
      final next = repaletteCard(mine, cardPalettes('diploma').last);
      expect(next.fields.single.color, 0xFFABCDEF);
    });

    test('روښانه کینډۍ په رښتیا روښانه دي — او متن يې لوستونکی', () async {
      double lum(int r, int g, int b) => (0.2126 * r + 0.7152 * g + 0.0722 * b);
      for (final t in [
        for (final a in audiences) ...builtInCardTemplates(a).take(2),
      ]) {
        final a = t.key;
        final l = t.layout;
        for (final side in [l, l.back!]) {
          final r = await CardArtPainter.rasterize(
            side,
            emblem: false,
            micro: 'دارالعلوم',
            width: 540,
          );
          var sum = 0.0;
          for (var i = 0; i < r.rgba.length; i += 4) {
            sum += lum(r.rgba[i], r.rgba[i + 1], r.rgba[i + 2]);
          }
          final mean = sum / (r.rgba.length / 4);
          // ساده کینډۍ یوه ډکه رنګه برخه لري؛ د نقش والا ټوله روښانه ده.
          final floor = l.art!.style.startsWith('plain') ? 165 : 215;
          expect(mean, greaterThan(floor), reason: '$a منځنۍ روښنايي $mean');

          // د هر متن خانه: د شالید او توري تر منځ لږ تر لږه ۴ ځله توپیر
          // (WCAG)، د خپلې خانې په ۹۰٪ ټکو کې.
          for (final f in side.fields) {
            if (f.kind.isBox || !f.fits || f.fill != null) continue;
            final ink = lum(
              f.color >> 16 & 255,
              f.color >> 8 & 255,
              f.color & 255,
            );
            double rel(double v) =>
                v <= 10 ? v / 3294 : _pow((v / 255 + .055) / 1.055);
            var ok = 0;
            var n = 0;
            final x1 = ((1 - f.x) * r.width).round();
            final x0 = ((1 - f.x - f.w) * r.width).round();
            for (
              var y = (f.y * r.height).round();
              y < (f.y + f.h) * r.height;
              y += 2
            ) {
              for (var x = x0; x < x1; x += 2) {
                final i = (y * r.width + x) * 4;
                final bg = rel(lum(r.rgba[i], r.rgba[i + 1], r.rgba[i + 2]));
                final fg = rel(ink);
                final hi = bg > fg ? bg : fg;
                final lo = bg > fg ? fg : bg;
                if ((hi + 0.05) / (lo + 0.05) >= 3) ok++;
                n++;
              }
            }
            expect(ok / n, greaterThan(0.9), reason: '$a ${f.kind.label}');
          }
        }
      }
    });

    test('ساده کینډۍ نقش نه لري: رنګه برخې نرمې دي، سپینې پاکې', () async {
      // د نقش نښه: نږدې ټکي چې روښنايي يې ناڅاپي بدلېږي. په سپینه پاڼه
      // کې يې یوازې د برخو څنډې لري.
      Future<double> busy(CardLayout l) async {
        final r = await CardArtPainter.rasterize(l, emblem: false, width: 1080);
        var n = 0;
        for (var y = 0; y < r.height; y += 3) {
          for (var x = 1; x < r.width; x++) {
            final i = (y * r.width + x) * 4;
            if ((r.rgba[i] - r.rgba[i - 4]).abs() > 3) n++;
          }
        }
        return n / (r.width * r.height / 3);
      }

      for (final a in audiences) {
        final [soft, plain, ...] = builtInCardTemplates(a);
        final p = await busy(plain.layout.back!);
        final s = await busy(soft.layout.back!);
        expect(p, lessThan(0.012), reason: '${plain.key} $p');
        // او نقش هم ارام دی: د پاڼې له ۳۰٪ لږ.
        expect(s, inInclusiveRange(p * 1.5, 0.30), reason: '${soft.key} $s');
      }
    });

    test('مایکرو لیک د ښوونځي نوم دی — بل نوم بل رسم جوړوي', () async {
      final l = builtInCardTemplates('student').first.layout;
      Future<List<int>> art(String micro) async =>
          (await CardArtPainter.rasterize(
            l,
            emblem: false,
            micro: micro,
            width: 800,
          )).rgba;
      final one = await art('دارالعلوم نور');
      expect(await art('دارالعلوم نور'), one);
      expect(await art('لیسه احمد شاه بابا'), isNot(one));
    });

    test('د چاپ شالید ۶۰۰ DPI دی او تش نه دی', () async {
      final l = builtInCardTemplates('teacher').first.layout;
      final r = await CardArtPainter.rasterize(l, emblem: true);
      expect(r.width / (54 / 25.4), greaterThan(599));
      expect(r.rgba.length, r.width * r.height * 4);
      final colors = <int>{};
      for (var i = 0; i < r.rgba.length; i += 4 * 9973) {
        colors.add(r.rgba[i] << 16 | r.rgba[i + 1] << 8 | r.rgba[i + 2]);
      }
      expect(colors.length, greaterThan(40));
    });
  });

  group('PDF', () {
    test('عمودي کارت په خپله اندازه چاپېږي — نه ۱.۶ ځله لوی', () {
      final s = printSize(widthMm: cr80HeightMm, heightMm: cr80WidthMm);
      expect(s.width, closeTo(cr80HeightMm, 0.001));
      expect(s.height, closeTo(cr80WidthMm, 0.001));
      // کوچنی عمودي کارت بیا هم تر عمودي CR80 پورې لوېږي.
      final small = printSize(widthMm: 27, heightMm: 42.8);
      expect(small.width, closeTo(cr80HeightMm, 0.001));
    });

    test('دوه مخیز: هره مخکنۍ پاڼه او ورپسې د شا پاڼه', () async {
      final l = builtInCardTemplates('student').first.layout;
      final bytes = await CardPdf.build(
        cards: List.generate(14, (_) => _sample('student')),
        layout: l,
        locale: AppLocale.ps,
        widthMm: cr80HeightMm,
        heightMm: cr80WidthMm,
      );
      final dir = Directory('build/card-test')..createSync(recursive: true);
      final f = File('${dir.path}/student.pdf')..writeAsBytesSync(bytes);
      final info = await Process.run('pdfinfo', [f.path]);
      final pages = int.parse(
        RegExp(r'Pages:\s+(\d+)').firstMatch('${info.stdout}')![1]!,
      );
      // په A4 کې ۳ × ۳ = ۹ عمودي کارتونه ځایېږي → ۱۴ کارت = ۲ مخه،
      // هر یو له شا سره = ۴ پاڼې.
      expect(pages, 4);
    }, skip: !_hasPdfInfo());

    test('د تلیفون لوی عکس چاپ نه دروند کوي', () async {
      final big = img.Image(width: 4000, height: 3000);
      final random = math.Random(1);
      for (final px in big) {
        px.setRgb(random.nextInt(256), px.x % 256, px.y % 256);
      }
      final f = File('build/card-test/phone.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync(img.encodeJpg(big, quality: 95));
      expect(f.lengthSync(), greaterThan(4 * 1024 * 1024));

      Future<int> size(String photo) async => (await CardPdf.build(
        cards: [_sample('student', photo: photo)],
        layout: builtInCardTemplates('student').first.layout,
        locale: AppLocale.ps,
      )).length;
      final extra = await size(f.path) - await size('test/fixtures/none.png');
      expect(extra, lessThan(1024 * 1024));
      expect(extra, greaterThan(20 * 1024), reason: 'انځور باید پکې وي');
    });

    test('یو مخیز ډیزاین (زوړ) یوازې مخکنۍ پاڼې جوړوي', () async {
      final l = builtInCardTemplates(
        'student',
      ).first.layout.copyWith(clearBack: true);
      final bytes = await CardPdf.build(
        cards: [_sample('student')],
        layout: l,
        locale: AppLocale.ps,
      );
      final f = File('build/card-test/single.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
      final info = await Process.run('pdfinfo', [f.path]);
      expect('${info.stdout}', matches(RegExp(r'Pages:\s+1\n')));
    }, skip: !_hasPdfInfo());
  });

  group('عکسونه', () {
    for (final t in all) {
      testWidgets('${t.key} — مخ او شا', (tester) async {
        final values = _sample(t.audience, withImages: false);
        await tester.binding.setSurfaceSize(const Size(820, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: 'Vazirmatn',
              fontFamilyFallback: const ['NotoNaskhArabic'],
            ),
            home: Scaffold(
              backgroundColor: const Color(0xFFE9EDF3),
              body: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final side in [t.layout, t.layout.back!]) ...[
                      CardCanvas(
                        layout: side,
                        values: values,
                        locale: AppLocale.ps,
                        width: 340,
                        aspect: t.widthMm / t.heightMm,
                      ),
                      const SizedBox(width: 40),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
        // انځورونه دلته نه لوستل کېږي (د ازموینې چاپېریال کې FileImage
        // نه ختمېږي) — هغه په ریښتیني وینډو ازموینه کې کتل کېږي.
        debugDisableShadows = false; // ریښتینی نرم سیوری، نه یوه خړه پټه
        addTearDown(() => debugDisableShadows = true);
        await tester.pump();
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('screenshots/card-${t.key}.png'),
        );
        debugDisableShadows = true;
      });
    }
  });
}

double _pow(double v) => math.pow(v, 2.4).toDouble();

bool _hasPdfInfo() {
  try {
    return Process.runSync('which', ['pdfinfo']).exitCode == 0;
  } on Object {
    return false;
  }
}

CardValues _sample(
  String audience, {
  bool withImages = true,
  String photo = 'test/fixtures/sample_photo.png',
}) => CardValues(
  schoolName: 'دارالعلوم نور مدرسه',
  fullName: switch (audience) {
    'teacher' => 'مولوي محمد نعیم صافي',
    'staff' => 'عبدالغفار احمدزی',
    _ => 'احمد ولي کریمي',
  },
  fatherName: 'عبدالرحمن',
  idNo: switch (audience) {
    'teacher' => 'T-0007',
    'staff' => 'S-0012',
    _ => '1447-0042',
  },
  className: 'درجه ثالثه — الف',
  jobTitle: switch (audience) {
    'teacher' => 'د فقهې استاد',
    'staff' => 'محاسب',
    _ => '',
  },
  yearLabel: '1405',
  phone: '0700123456',
  photoPath: withImages ? photo : null,
  logoPath: withImages ? 'test/fixtures/sample_logo.png' : null,
  expiresOn: DateTime(2026, 12, 21),
  issuedOn: DateTime(2026, 11, 3),
  qrPayload: 'SM1.1447-0042.1.preview-signature',
  schoolAddress: 'کابل، د خیرخانې مېنه، دریمه برخه',
  schoolPhone: '0788123456',
  bloodGroup: 'O+',
);

Future<void> _loadFonts() async {
  final loader = FontLoader('Vazirmatn');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final f = File('assets/fonts/Vazirmatn-$w.ttf');
    if (!f.existsSync()) continue;
    final bytes = await f.readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
  final naskh = FontLoader('NotoNaskhArabic');
  for (final w in ['Regular', 'Bold']) {
    final bytes = await File(
      'assets/fonts/NotoNaskhArabic-$w.ttf',
    ).readAsBytes();
    naskh.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await naskh.load();

  // د Material نښې (د انځور د ځای نښه) د Flutter SDK له کیش څخه.
  const tail = 'artifacts/material_fonts/MaterialIcons-Regular.otf';
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final c = File('${dir.path}/$tail');
    if (c.existsSync()) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view((await c.readAsBytes()).buffer)));
      await icons.load();
      break;
    }
    if (dir.parent.path == dir.path) break;
    dir = dir.parent;
  }
}
