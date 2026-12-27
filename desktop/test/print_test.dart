import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
// د چاپګر پر ځای یو نیوونکی — د اصلي تڼۍ اصلي PDF.
// ignore: implementation_imports
import 'package:printing/src/interface.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/core/widgets/panel.dart';
import 'package:school_manager/features/exams/exam_filters.dart';

import 'support/demo.dart';

/// **هره د چاپ تڼۍ، په رښتیا کېکاږل شوې.**
///
/// چاپګر نشته، نو `PrintingPlatform` د هغه پر ځای PDF نیسي. ازموینه
/// ګوري چې تڼۍ سند جوړوي، پاڼې يې سمې اندازې دي، او فونټ پکې دی.
/// د سترګو کتنې لپاره: `--dart-define=PDF_OUT=/path` — بیا `pdftoppm`.
const _out = String.fromEnvironment('PDF_OUT');

class _Catcher extends PrintingPlatform {
  Uint8List? last;
  bool accept = true;

  @override
  Future<bool> layoutPdf(
    Printer? printer,
    LayoutCallback onLayout,
    String name,
    PdfPageFormat format,
    bool dynamicLayout,
    bool usePrinterSettings,
    OutputType outputType,
    bool forceCustomPrintPaper,
    bool windowsModernDialog,
  ) async {
    last = await onLayout(format);
    return accept;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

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

void main() {
  late _Catcher printer;
  setUpAll(prepareDemo);
  tearDownAll(disposeDemo);
  setUp(() => PrintingPlatform.instance = printer = _Catcher());

  Future<Uint8List> caught(WidgetTester t) async {
    for (var i = 0; i < 100 && printer.last == null; i++) {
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
    expect(got.toSet(), {size});
    if (pages != null) expect(got.length, pages);
    expect(t.takeException(), isNull);
  });

  Future<void> press(WidgetTester t, String label) =>
      t.hit(find.text(label).first);
  Future<void> menu(WidgetTester t, String item) async {
    await t.hit(find.byType(RowMenu));
    await t.hit(find.text(item));
  }

  /// دویمه ازموینه نمرې لري (لومړۍ — کلنۍ — لا پیل ده).
  Future<void> exam(WidgetTester t, String button, {int at = 1}) async {
    await t.rest(4);
    final f = find.text(button);
    await t.hit(f.at(f.evaluate().length > at ? at : 0));
    await t.rest(6);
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
  doc('paper', '/exams/papers', (t) => press(t, 'چاپ'), size: _a4);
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
  doc('results', '/exams', (t) async {
    await exam(t, 'پایلې');
    await export(t, list);
  }, size: _a4Wide);
  doc('report-cards', '/exams', (t) async {
    await exam(t, 'پایلې');
    await export(t, 'د هر شاګرد کارنامه چاپ کړه');
  }, size: _a4);
  doc('marks', '/exams', (t) async {
    await exam(t, 'د نمرو ثبت');
    await export(t, list);
  }, size: _a4);
  doc('combined', '/exams', (t) async {
    await exam(t, 'راټولې پایلې');
    await export(t, list);
  }, size: (420, 297));
  doc('top', '/exams', (t) async {
    await t.rest(4);
    await t.hit(find.byIcon(Icons.emoji_events_rounded).at(1));
    await t.rest(4);
    await export(t, list);
  }, size: _a4Wide);
  doc(
    'student-card',
    '/students',
    (t) async {
      await press(t, 'ابراهیم کندهاري');
      await t.rest(10);
      await t.hit(
        find.descendant(
          of: find.byType(SegmentedChoice<String>),
          matching: find.text('ازموینې'),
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
