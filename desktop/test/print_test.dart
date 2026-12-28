import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/features/auth/recovery_dialog.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/core/widgets/panel.dart';
import 'package:school_manager/core/utils/pdf_kit.dart';
import 'package:school_manager/features/exams/exam_filters.dart';
import 'package:school_manager/features/link/invite_slips.dart';

import 'support/demo.dart';
import 'support/pages.dart';
import 'support/printer.dart';

/// **هره د چاپ تڼۍ، په رښتیا کېکاږل شوې.**
///
/// چاپګر نشته، نو `PrintingPlatform` د هغه پر ځای PDF نیسي. ازموینه
/// ګوري چې تڼۍ سند جوړوي، پاڼې يې سمې اندازې دي، او فونټ پکې دی.
/// د سترګو کتنې لپاره: `--dart-define=PDF_OUT=/path` — بیا `pdftoppm`.
///
/// `--dart-define=PDF_LANG=en` (یا ar، fa) هماغه تڼۍ په بله ژبه کېکاږي.
const _out = String.fromEnvironment('PDF_OUT');
const _lang = String.fromEnvironment('PDF_LANG', defaultValue: 'ps');

/// د هرې پاڼې اندازه، په ملي‌متر.
List<(int, int)> _pages(Uint8List pdf) => [
  for (final m in RegExp(
    r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)\s*\]',
  ).allMatches(latin1.decode(pdf)))
    (
      (double.parse(m[1]!) / PdfPageFormat.mm).round(),
      (double.parse(m[2]!) / PdfPageFormat.mm).round(),
    ),
];

const _a4 = (210, 297);
const _a4Wide = (297, 210);
const _a3Wide = (420, 297);
const _a5Wide = (210, 148);

void main() {
  late FakePrinter printer;
  final locale = AppLocale.values.firstWhere((l) => l.code == _lang);
  setUpAll(() async {
    await prepareDemo();
    if (locale != AppLocale.ps) await translateDemo(locale);
  });
  tearDownAll(disposeDemo);
  setUp(() => printer = FakePrinter.install());

  Future<Uint8List> caught(WidgetTester t) async {
    for (var i = 0; i < 500 && printer.last == null; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(printer.last, isNotNull, reason: 'د چاپ تڼۍ هېڅ PDF جوړ نه کړ');
    return printer.last!;
  }

  void doc(
    String name,
    String route,
    Future<void> Function(WidgetTester) act, {
    required (int, int) size,
    int? pages,
  }) => testWidgets('$name — $route', (t) async {
    await openRoute(t, route);
    await act(t);
    final pdf = await caught(t);
    if (_out.isNotEmpty) File('$_out/$name.pdf').writeAsBytesSync(pdf);
    final got = _pages(pdf);
    expect(got, isNotEmpty);
    // د پاڼې اندازه د ستنو له پلنوالي ټاکل کېږي؛ په نورو ژبو کې سرلیکونه
    // اوږده یا لنډ وي، نو هلته یوازې دا مهمه ده چې معیاري پاڼه وي.
    locale == AppLocale.ps
        ? expect(got.toSet(), {size})
        : expect(
            got.toSet().difference({_a4, _a4Wide, _a3Wide, _a5Wide}),
            isEmpty,
          );
    if (pages != null) expect(got.length, pages);
    expect(t.takeException(), isNull);
  });

  Future<void> press(WidgetTester t, String label) =>
      t.hit(find.text(ui(label)).first);
  Future<void> menu(WidgetTester t, String item) async {
    await t.hit(find.byType(RowMenu));
    await t.hit(find.text(ui(item)));
  }

  /// ازموینې › ازموینه › ټولګی › مضمون.
  Future<void> into(WidgetTester t, List<String> path) async {
    await t.rest(4);
    for (final x in path) {
      await t.hit(find.text(ui(x)));
    }
  }

  // ── جدولي لیستونه ─────────────────────────────────────────
  doc('cash', '/cash', (t) => press(t, 'چاپ'), size: _a4);
  doc('hostel', '/hostel', (t) => press(t, 'لیست'), size: _a4);
  doc('inventory', '/inventory', (t) => press(t, 'لیست'), size: _a4);
  doc('report', '/reports', (t) => press(t, 'چاپ'), size: _a4);
  doc('people', '/reports/students', (t) => press(t, 'چاپ'), size: _a4);

  // ── سندونه ────────────────────────────────────────────────
  doc('voucher', '/cash', (t) => menu(t, 'سند چاپول'), size: _a4, pages: 1);
  doc(
    'certificate',
    '/students/certificates',
    (t) => press(t, 'چاپ'),
    size: _a4,
    pages: 1,
  );
  doc(
    'recovery',
    '/users',
    (t) async {
      await press(t, 'د ژغورنې کوډ');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await t.rest(3);
      await press(t, 'جوړ يې کړه');
      for (
        var i = 0;
        i < 500 && find.byType(RecoveryCodeBox).evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.rest(1);
      }
      await press(t, 'چاپ');
    },
    size: _a5Wide,
    pages: 1,
  );
  // سوالیه پاڼه: کړکۍ پرانیزه، څه غواړې وټاکه، چاپ يې کړه.
  for (final (n, taps, pages) in const [
    ('paper', <String>['ځوابیه ورقه'], null),
    ('paper-sheet', ['سوالیه پاڼه'], 1),
    ('paper-key', ['سوالیه پاڼه', 'ځوابیه ورقه', 'د ځوابونو کیلي'], 1),
  ]) {
    doc(
      n,
      '/exams/papers',
      (t) async {
        await t.hit(find.text(ui('چاپ')).at(1)); // «د نحوې لومړۍ ازموینه»
        for (final x in taps) {
          await t.hit(find.text(ui(x)));
        }
        final go = find.descendant(
          of: find.byType(AppDialog),
          matching: find.byType(FilledButton),
        );
        for (var i = 0; i < 1500; i++) {
          if (find.text(ui('چاپ يې کړه')).evaluate().isNotEmpty &&
              t.widget<FilledButton>(go).onPressed != null) {
            break;
          }
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump(const Duration(milliseconds: 20));
        }
        await t.hit(go);
      },
      size: _a4,
      pages: pages,
    );
  }
  for (final (n, label) in const [
    ('payroll-sheet', 'د لاسلیک لیست چاپول'),
    ('payslips', 'د معاش پرچې چاپول'),
  ]) {
    doc(n, '/payroll', (t) async {
      await press(t, 'ورکړل شوی');
      await menu(t, label);
    }, size: n == 'payslips' ? _a4 : _a4Wide);
  }

  // ── مهالویش او ازموینې ────────────────────────────────────
  doc('timetable', '/timetable', (t) async {
    await t.rest(6);
    await t.hit(find.byIcon(Icons.picture_as_pdf_rounded));
  }, size: _a4Wide);
  Future<void> export(WidgetTester t, String item) async {
    await t.hit(find.byType(ExportButton));
    await press(t, item);
  }

  const list = 'دا لیست چاپ کړه';
  const mid = 'څلورنیم‌میاشتنۍ';
  const cls = 'ابتدائیه — ب';
  const results = 'د شاګردانو پایلې';
  const cards = 'د هر شاګرد کارنامه چاپ کړه';
  // یوه ازموینه، ټول ټولګي.
  doc('results', '/exams', (t) async {
    await into(t, [mid, results]);
    await export(t, list);
  }, size: _a4);
  // یو ټولګی — هر مضمون خپله ستنه.
  doc('results-class', '/exams', (t) async {
    await into(t, [mid, cls, results]);
    await export(t, list);
  }, size: _a4Wide);
  doc(
    'report-cards',
    '/exams',
    (t) async {
      await into(t, [mid, cls, results]);
      await export(t, cards);
    },
    size: _a4,
    pages: 18,
  );
  doc('marks', '/exams', (t) async {
    await into(t, [mid, cls, 'وګوره']);
    await export(t, list);
  }, size: _a4);
  // څلورنیم‌میاشتنۍ + کلنۍ = ۱۰۰.
  Future<void> yearClass(WidgetTester t) async {
    await t.rest(6);
    await t.hit(find.text(ui('ټولې درجې')));
    await t.hit(find.text(ui(cls)).last);
  }

  doc('year', '/exams/results', (t) async {
    await yearClass(t);
    await export(t, list);
  }, size: _a3Wide);
  doc(
    'year-cards',
    '/exams/results',
    (t) async {
      await yearClass(t);
      await export(t, cards);
    },
    size: _a4,
    pages: 18,
  );
  test('د بلنې پاڼه: اوږد نومونه هېڅ ګام نه پټوي', () async {
    final pdf = await buildInviteSlips([
      for (final n in [1, 5])
        InviteSlip(
          link: n == 1
              ? 'https://post.example/j#0789682110344837'
              : 'https://school-postbox.noor-madrasa.workers.dev/j#0789682110344837',
          code: '0789682110344837',
          title: List.filled(n, 'عبدالرحمن محمدزی').join('، '),
          detail: List.filled(
            n,
            'درجه ثامنه · سرپرست: حاجي عبدالرازق',
          ).join('، '),
          until: DateTime(2026, 7, 9),
        ),
    ], head: const Letterhead(name: 'د دارالعلوم نور مدرسه', logo: null));
    if (_out.isNotEmpty) File('$_out/invite-long.pdf').writeAsBytesSync(pdf);
    expect(_pages(pdf), [_a4]);
  });

  // د کورونو بلنې: هره پاڼه اته، او د یوه کور یوازې خپله.
  doc('invites', '/messages/phones', (t) async {
    await press(t, 'لا نه دي بلل شوي');
    await press(t, 'د بلنې پاڼې');
    await press(t, 'چاپ يې کړه');
  }, size: _a4);
  doc(
    'invite-one',
    '/messages/phones',
    (t) async {
      await press(t, 'لا نه دي بلل شوي');
      await press(t, 'بلنه');
      for (
        var i = 0;
        i < 100 && find.byType(QrImageView).evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.rest(1);
      }
      await press(t, 'پاڼه چاپ کړه');
    },
    size: _a4,
    pages: 1,
  );
  doc('leaders', '/exams/results', (t) async {
    await t.rest(6);
    await t.hit(find.text(ui('لومړي نمرې')));
    await export(t, list);
  }, size: _a4);
  doc(
    'student-card',
    '/students',
    (t) async {
      await press(t, 'ابراهیم کندهاري');
      await t.rest(10);
      await t.hit(
        find.descendant(
          of: find.byType(SegmentedChoice<String>),
          matching: find.text(ui('ازموینې')),
        ),
      );
      await t.rest(4);
      await press(t, 'کارنامه');
    },
    size: _a4,
    pages: 1,
  );

  // ── کارتونه ───────────────────────────────────────────────
  for (final (n, route) in const [
    ('cards-student', '/id-cards'),
    ('cards-teacher', '/id-cards/teachers'),
    ('cards-staff', '/id-cards/staff'),
  ]) {
    doc(n, route, (t) async {
      await press(t, 'ټول وټاکه');
      await press(t, 'چاپ');
    }, size: _a4);
  }
}
