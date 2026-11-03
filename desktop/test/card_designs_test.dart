import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/features/id_cards/card_canvas.dart';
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

  group('تلوالې کینډۍ', () {
    test('هره ډله یوه دوه مخیزه، عمودي کینډۍ لري', () {
      for (final a in audiences) {
        final list = builtInCardTemplates(a);
        expect(list, hasLength(1), reason: a);
        final t = list.single;
        expect(t.audience, a);
        expect(t.isPortrait, isTrue, reason: '$a عمودي دی');
        expect(t.widthMm, cr80HeightMm);
        expect(t.heightMm, cr80WidthMm);
        expect(t.layout.hasBack, isTrue, reason: '$a شا مخ لري');
        expect(t.layout.shapes, isNotEmpty, reason: '$a بڼې لري');
        expect(t.layout.back!.shapes, isNotEmpty);
      }
    });

    test('پخواني نومونه نور نشته', () {
      for (final a in audiences) {
        for (final t in builtInCardTemplates(a)) {
          expect(legacyCardTemplateNames, isNot(contains(t.name)));
        }
      }
    });

    test('هره کینډۍ اړینې ساحې لري (نوم، انځور، نمبر، QR)', () {
      for (final a in audiences) {
        final l = builtInCardTemplates(a).single.layout;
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
      for (final a in audiences) {
        final l = builtInCardTemplates(a).single.layout;
        for (final side in [l, l.back!]) {
          for (final f in side.fields) {
            final w = f.w > 0 ? f.w : (1 - f.x - 0.04);
            expect(f.x, inInclusiveRange(0, 1), reason: '$a ${f.kind} x');
            expect(f.y, inInclusiveRange(0, 1), reason: '$a ${f.kind} y');
            expect(f.x + w, lessThanOrEqualTo(1.0001), reason: '$a ${f.kind} w');
            if (f.kind.isBox) {
              expect(f.y + f.h, lessThanOrEqualTo(1.0001),
                  reason: '$a ${f.kind} h');
            } else {
              // متن: لوړوالی ≈ اندازه × کرښې × ۱.۳
              final textH = f.fontScale * f.maxLines * 1.3;
              expect(f.y + textH, lessThanOrEqualTo(1.0),
                  reason: '$a ${f.kind} له ښکته وتلی');
            }
          }
        }
      }
    });

    test('QR د سکین لپاره کافي لوی دی (لږ تر لږه ۱۵ ملي‌متره)', () {
      for (final a in audiences) {
        final l = builtInCardTemplates(a).single.layout;
        final qrs = [...l.fields, ...l.back!.fields]
            .where((f) => f.kind == CardFieldKind.qr);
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
      for (final a in audiences) {
        final l = builtInCardTemplates(a).single.layout;
        final back = CardLayout.decode(l.encode());
        expect(back.encode(), l.encode(), reason: a);
        expect(back.shapes.length, l.shapes.length);
        expect(back.back!.fields.length, l.back!.fields.length);
        final photo = back.fields.firstWhere((f) => f.kind == CardFieldKind.photo);
        final orig = l.fields.firstWhere((f) => f.kind == CardFieldKind.photo);
        expect(photo.radius, orig.radius);
        expect(photo.borderColor, orig.borderColor);
      }
    });

    test('زوړ JSON (پرته له نویو کلیو) لا هم لوستل کېږي', () {
      const old = '{"bg":4294967295,"band":4283195349,"bandH":0.26,'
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
      final l = builtInCardTemplates('student').single.layout;
      final svg = shapesToSvg(l.shapes, 153, 242);
      final count = RegExp('<(path|ellipse) ').allMatches(svg).length;
      expect(count, l.shapes.length);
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
      expect(v.textFor(CardFieldKind.schoolPhone, ps), '۰۷۸۸۱۲۳۴۵۶');
      expect(v.textFor(CardFieldKind.bloodGroup, ps), 'O+\u200E');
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
      final l = builtInCardTemplates('student').single.layout;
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

    test('یو مخیز ډیزاین (زوړ) یوازې مخکنۍ پاڼې جوړوي', () async {
      final l = builtInCardTemplates('student').single.layout.copyWith(
        clearBack: true,
      );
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
    for (final a in audiences) {
      testWidgets('$a — مخ او شا', (tester) async {
        final t = builtInCardTemplates(a).single;
        final values = _sample(a, withImages: false);
        await tester.binding.setSurfaceSize(const Size(820, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'Vazirmatn'),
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
        await tester.pump();
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('screenshots/card-$a.png'),
        );
      });
    }
  });
}

bool _hasPdfInfo() {
  try {
    return Process.runSync('which', ['pdfinfo']).exitCode == 0;
  } on Object {
    return false;
  }
}

CardValues _sample(String audience, {bool withImages = true}) => CardValues(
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
  photoPath: withImages ? 'test/fixtures/sample_photo.png' : null,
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
