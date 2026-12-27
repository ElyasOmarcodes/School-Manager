import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/calendars.dart';
import '../../core/utils/pdf_kit.dart';
import '../../data/repositories/certificate_repository.dart';
import '../../core/l10n/tr.dart';

Future<void> printCertificate({
  required CertificateRow row,
  required Letterhead head,
}) async {
  final bytes = await buildCertificate(row: row, head: head);
  await Printing.layoutPdf(onLayout: (_) async => bytes);
}

/// رسمي لیک (تصدیق، تبدیلي، سلوک) عمودي دی؛ د ویاړ سند (فراغت، حفظ)
/// افقي — ځکه هغه پر دېوال ځوړندېږي، دا په دوسیه کې ساتل کېږي.
bool isAward(CertificateKind k) =>
    k == CertificateKind.completion || k == CertificateKind.hifz;

PdfColor certificateColor(CertificateKind k) => switch (k) {
  CertificateKind.hifz => const PdfColor.fromInt(0xFF0B7A55),
  CertificateKind.completion => const PdfColor.fromInt(0xFF4338CA),
  CertificateKind.character => const PdfColor.fromInt(0xFF0E7490),
  CertificateKind.transfer => const PdfColor.fromInt(0xFF9A3412),
  CertificateKind.enrolment => const PdfColor.fromInt(0xFF1E3A8A),
};

Future<Uint8List> buildCertificate({
  required CertificateRow row,
  required Letterhead head,
}) async {
  final doc = pw.Document(theme: await pdfTheme());
  final award = isAward(row.kind);
  final c = certificateColor(row.kind);
  final cert = row.cert;

  final body = [
    for (final para in cert.body.split('\n'))
      if (para.trim().isNotEmpty)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Text(
            pdfNum(para.trim()),
            // سند په خپله ژبه پاتې کېږي، که څه هم پروګرام بله ژبه شي.
            textDirection: pdfTextDirection([para]),
            textAlign: award ? pw.TextAlign.center : pw.TextAlign.justify,
            style: pw.TextStyle(
              fontSize: award ? 15 : 13,
              lineSpacing: award ? 8 : 7,
              color: pdfInk,
            ),
          ),
        ),
  ];

  final meta = pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(
        tr('ګڼه: {0}', [pdfNum(cert.serialNo)]),
        style: const pw.TextStyle(fontSize: 10, color: pdfMuted),
      ),
      pw.Text(
        tr('نېټه: {0}', [pdfNum(calendarDate(cert.issuedOn))]),
        style: const pw.TextStyle(fontSize: 10, color: pdfMuted),
      ),
    ],
  );

  final signs = pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    crossAxisAlignment: pw.CrossAxisAlignment.end,
    children: [
      pdfSign(tr('د تدریس مدیر')),
      pw.Container(
        width: 76,
        height: 76,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          shape: pw.BoxShape.circle,
          border: pw.Border.all(color: pdfLine, width: 1),
        ),
        child: pw.Text(
          tr('مهر'),
          style: const pw.TextStyle(fontSize: 10, color: pdfLine),
        ),
      ),
      pdfSign(tr('د ادارې مشر')),
    ],
  );

  final content = pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Text(
        tr('بسم الله الرحمن الرحیم'),
        textAlign: pw.TextAlign.center,
        style: const pw.TextStyle(fontSize: 12, color: pdfMuted),
      ),
      pw.SizedBox(height: 10),
      pdfLetterhead(head, color: c, size: award ? 22 : 19),
      pw.SizedBox(height: 12),
      pw.Container(height: 1.2, color: c),
      pw.SizedBox(height: 10),
      meta,
      pw.SizedBox(height: award ? 14 : 26),
      pw.Text(
        cert.title,
        textDirection: pdfTextDirection([cert.title]),
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
          fontSize: award ? 28 : 21,
          fontWeight: pw.FontWeight.bold,
          color: c,
        ),
      ),
      pw.SizedBox(height: award ? 14 : 22),
      if ((cert.recipient ?? '').isNotEmpty) ...[
        pw.Text(
          cert.recipient!,
          style: const pw.TextStyle(
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 12),
      ],
      ...body,
      pw.Spacer(),
      signs,
    ],
  );

  doc.addPage(
    pw.Page(
      pageFormat: award ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
      textDirection: pdfDirection,
      build: (_) => pw.Stack(
        children: [
          pw.Positioned.fill(
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: c, width: award ? 3 : 1.4),
              ),
              padding: const pw.EdgeInsets.all(4),
              child: pw.Container(
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: c, width: 0.6),
                ),
                padding: pw.EdgeInsets.symmetric(
                  horizontal: award ? 40 : 30,
                  vertical: 22,
                ),
                child: content,
              ),
            ),
          ),
          // باطل سند بیا هم چاپېږي — خو هېڅوک يې د سم پر ځای نه کاروي.
          if (row.isVoid)
            pw.Positioned.fill(
              child: pw.Center(
                child: pw.Transform.rotate(
                  angle: 0.5,
                  child: pw.Opacity(
                    opacity: 0.22,
                    child: pw.Text(
                      tr('باطل'),
                      style: const pw.TextStyle(
                        fontSize: 150,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.red,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  return doc.save();
}
