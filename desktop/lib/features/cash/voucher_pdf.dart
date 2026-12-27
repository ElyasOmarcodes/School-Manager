import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/l10n/strings.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pashto_words.dart';
import '../../core/utils/pdf_kit.dart';
import '../../data/repositories/cash_repository.dart';

Future<void> printVoucher({
  required LedgerRow row,
  required Letterhead head,
}) async {
  final bytes = await buildVoucher(row: row, head: head);
  await Printing.layoutPdf(onLayout: (_) async => bytes);
}

/// **د پیسو سند** — یوه A4 پاڼه، دوه ټوټې: یوه مشتري ته، یوه دفتر ته.
///
/// منځنۍ کرښه د پرې کولو ځای دی. دواړه ټوټې یو شان دي، نو هېڅ وخت
/// دفتر او مشتري بېلې شمېرې نه لري.
Future<Uint8List> buildVoucher({
  required LedgerRow row,
  required Letterhead head,
}) async {
  final doc = pw.Document(theme: await pdfTheme());
  final cut = pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 12),
    child: pw.Row(
      children: [
        for (var i = 0; i < 48; i++) ...[
          pw.Expanded(child: pw.Container(height: 0.6, color: pdfMuted)),
          pw.SizedBox(width: 4),
        ],
      ],
    ),
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(14 * PdfPageFormat.mm),
      textDirection: pw.TextDirection.rtl,
      build: (_) => pw.Column(
        children: [
          pw.Expanded(child: _half(row, head, 'د مشتري کاپي')),
          cut,
          pw.Expanded(child: _half(row, head, 'د دفتر کاپي')),
        ],
      ),
    ),
  );
  return doc.save();
}

pw.Widget _half(LedgerRow r, Letterhead head, String copy) {
  final color = PdfColor.fromInt(r.isIn ? 0xFF0F9F6E : 0xFFB45309);
  final fund = r.fund == null || r.fund == 'general'
      ? ''
      : ' (${fundLabels[r.fund] ?? r.fund})';

  pw.Widget line(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 82,
          child: pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 10.5, color: pdfMuted),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            style: const pw.TextStyle(
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
              color: pdfInk,
            ),
          ),
        ),
      ],
    ),
  );

  return pw.Container(
    padding: const pw.EdgeInsets.all(16),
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
              child: pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pdfLetterhead(head, size: 14),
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  r.isIn ? 'د پیسو رسید' : 'د لګښت سند',
                  style: pw.TextStyle(
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                    color: color,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  '${r.voucherNo == null ? '' : '${pdfNum(r.voucherNo!)}  ·  '}'
                  '$copy',
                  style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Container(height: 1.4, color: color),
        pw.SizedBox(height: 8),
        line('نېټه', pdfNum(calendarDate(r.date))),
        line(r.isIn ? 'له چا' : 'چا ته', r.party ?? '—'),
        line('نوعه', '${r.category}$fund'),
        line('طریقه', payMethods[r.method] ?? r.method),
        if ((r.note ?? '').isNotEmpty) line('یادونه', pdfNum(r.note!)),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: pw.BoxDecoration(
            color: pdfHeadBg,
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(
            children: [
              pw.Text(
                '${AppLocale.ps.grouped(r.amount)} افغانۍ',
                style: pw.TextStyle(
                  fontSize: 17,
                  fontWeight: pw.FontWeight.bold,
                  color: color,
                ),
              ),
              pw.SizedBox(width: 18),
              pw.Expanded(
                child: pw.Text(
                  '${pashtoWords(r.amount)} افغانۍ',
                  style: const pw.TextStyle(fontSize: 10.5, color: pdfInk),
                ),
              ),
            ],
          ),
        ),
        pw.Spacer(),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pdfSign(r.isIn ? 'د ورکوونکي لاسلیک' : 'د ترلاسه کوونکي لاسلیک'),
            pdfSign('د صندوق مسوول'),
            pdfSign('د مدیر لاسلیک او مهر'),
          ],
        ),
      ],
    ),
  );
}
