import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pashto_words.dart';
import '../../core/utils/pdf_kit.dart';
import '../../data/db/database.dart';
import '../../core/l10n/tr.dart';

String _n(int v) => appLocale.grouped(v);

/// **د معاشاتو لیست** — ټول کارکوونکي په یوه جدول، د لاسلیک خانې سره.
///
/// دا هغه پاڼه ده چې هر څوک پرې د معاش د اخیستو لاسلیک کوي.
Future<Uint8List> buildPayrollSheet({
  required String period,
  required List<PayrollItem> items,
  required Letterhead head,
}) {
  int sum(int Function(PayrollItem) f) => items.fold(0, (a, i) => a + f(i));
  return buildPdfDocument(
    schoolName: head.name,
    title: tr('د معاشاتو لیست — {0}', [periodLabel(period, appLocale)]),
    subtitle: tr('{0} کارکوونکي', [pdfNum(items.length)]),
    format: PdfPageFormat.a4.landscape,
    body: (_) => [
      pdfTable(
        columns: [
          '#',
          tr('نوم'),
          tr('دنده'),
          tr('اصلي معاش'),
          tr('اضافي'),
          tr('کسرونه'),
          tr('غیرحاضر'),
          tr('خالص'),
          tr('لاسلیک'),
        ],
        rows: [
          for (final (n, i) in items.indexed)
            [
              pdfNum(n + 1),
              i.employeeName,
              i.jobTitle ?? '',
              _n(i.baseSalary),
              i.allowances == 0 ? '—' : _n(i.allowances),
              i.deductions + i.absenceDeduction == 0
                  ? '—'
                  : _n(i.deductions + i.absenceDeduction),
              i.absentDays == 0 ? '—' : pdfDays(i.absentDays),
              _n(i.netPay),
              '',
            ],
        ],
        totals: [
          '',
          tr('ټولټال'),
          '',
          _n(sum((i) => i.baseSalary)),
          _n(sum((i) => i.allowances)),
          _n(sum((i) => i.deductions + i.absenceDeduction)),
          '',
          _n(sum((i) => i.netPay)),
          '',
        ],
        weights: const {8: 2.6},
        numericColumns: const [0, 3, 4, 5, 6, 7],
      ),
      pw.SizedBox(height: 10),
      pw.Text(
        tr('خالص ورکړه: {0} افغانۍ', [pashtoWords(sum((i) => i.netPay))]),
        style: const pw.TextStyle(fontSize: 10, color: pdfInk),
      ),
      pw.SizedBox(height: 34),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
        children: [
          pdfSign(tr('د محاسب لاسلیک')),
          pdfSign(tr('د مدیر لاسلیک او مهر')),
        ],
      ),
    ],
  );
}

/// **د معاش پرچې** — د هر کارکوونکي لپاره یوه، پر یوه A4 درې.
Future<Uint8List> buildPayslips({
  required String period,
  required List<PayrollItem> items,
  required Letterhead head,
}) async {
  final doc = pw.Document(theme: await pdfTheme());
  for (var i = 0; i < items.length; i += 3) {
    final part = items.skip(i).take(3).toList();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(12 * PdfPageFormat.mm),
        textDirection: pw.TextDirection.rtl,
        build: (_) => pw.Column(
          children: [
            for (var k = 0; k < 3; k++) ...[
              if (k > 0) pw.SizedBox(height: 14),
              pw.Expanded(
                child: k < part.length
                    ? _slip(part[k], period, head)
                    : pw.SizedBox(),
              ),
            ],
          ],
        ),
      ),
    );
  }
  return doc.save();
}

pw.Widget _slip(PayrollItem i, String period, Letterhead head) {
  pw.Widget cell(String label, String value, {bool strong = false}) =>
      pw.Expanded(
        child: pw.Column(
          children: [
            pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 8.5, color: pdfMuted),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: strong ? 14 : 11.5,
                fontWeight: pw.FontWeight.bold,
                color: pdfInk,
              ),
            ),
          ],
        ),
      );

  return pw.Container(
    padding: const pw.EdgeInsets.all(14),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: pdfLine, width: 0.8),
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                head.name,
                style: const pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: pdfInk,
                ),
              ),
            ),
            pw.Text(
              tr('د معاش پرچه — {0}', [periodLabel(period, appLocale)]),
              style: const pw.TextStyle(fontSize: 11, color: pdfMuted),
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Container(height: 0.8, color: pdfLine),
        pw.SizedBox(height: 10),
        pw.Text(
          i.employeeName,
          style: const pw.TextStyle(
            fontSize: 14,
            fontWeight: pw.FontWeight.bold,
            color: pdfInk,
          ),
        ),
        pw.Text(
          i.jobTitle ??
              (i.employeeKind == 'teacher' ? tr('استاد') : tr('کارمند')),
          style: const pw.TextStyle(fontSize: 10, color: pdfMuted),
        ),
        pw.SizedBox(height: 12),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 10),
          decoration: pw.BoxDecoration(
            color: pdfHeadBg,
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(
            children: [
              cell(tr('اصلي معاش'), _n(i.baseSalary)),
              cell(tr('اضافي'), _n(i.allowances)),
              cell(tr('کسر'), _n(i.deductions)),
              cell(
                tr('غیرحاضري ({0})', [pdfDays(i.absentDays)]),
                _n(i.absenceDeduction),
              ),
              cell(tr('خالص'), tr('{0} افغانۍ', [_n(i.netPay)]), strong: true),
            ],
          ),
        ),
        pw.SizedBox(height: 7),
        pw.Text(
          tr('{0} افغانۍ{1}', [
            pashtoWords(i.netPay),
            i.note == null ? '' : '  ·  ${pdfNum(i.note!)}',
          ]),
          style: const pw.TextStyle(fontSize: 9.5, color: pdfInk),
        ),
        pw.Spacer(),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              i.paidAt == null
                  ? tr('لا نه دی ورکړل شوی')
                  : tr('ورکړل شوی: {0}', [pdfNum(calendarDate(i.paidAt!))]),
              style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
            ),
            pdfSign(tr('د ترلاسه کوونکي لاسلیک')),
          ],
        ),
      ],
    ),
  );
}

Future<void> printPayrollSheet({
  required String period,
  required List<PayrollItem> items,
  required Letterhead head,
}) async {
  final b = await buildPayrollSheet(period: period, items: items, head: head);
  await Printing.layoutPdf(onLayout: (_) async => b);
}

Future<void> printPayslips({
  required String period,
  required List<PayrollItem> items,
  required Letterhead head,
}) async {
  final b = await buildPayslips(period: period, items: items, head: head);
  await Printing.layoutPdf(onLayout: (_) async => b);
}
