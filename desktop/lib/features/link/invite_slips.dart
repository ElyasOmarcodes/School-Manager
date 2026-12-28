import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:school_link/school_link.dart';

import '../../core/l10n/tr.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/pdf_kit.dart';

/// د یوه کور پاڼه.
class InviteSlip {
  final String link, code;

  /// د ماشومانو نومونه، او لاندې ټولګی او پلار.
  final String title, detail;
  final DateTime until;
  const InviteSlip({
    required this.link,
    required this.code,
    required this.title,
    required this.detail,
    required this.until,
  });
}

/// **د بلنې پاڼې** — په A4 کې اته، د غوڅولو له کرښو سره. هره یوه شاګرد
/// کور ته وړي: QR، شپاړس شمېرې، درې ګامونه.
Future<Uint8List> buildInviteSlips(
  List<InviteSlip> slips, {
  required Letterhead head,
}) async {
  const perPage = 8;
  final doc = pw.Document(theme: await pdfTheme());
  for (var i = 0; i < slips.length; i += perPage) {
    final page = slips.sublist(i, (i + perPage).clamp(0, slips.length));
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(8 * PdfPageFormat.mm),
        textDirection: pdfDirection,
        build: (_) => pw.Column(
          children: [
            for (var row = 0; row < perPage / 2; row++) ...[
              if (row > 0) _cut(),
              pw.Expanded(
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < 2; col++) ...[
                      if (col > 0) _cut(vertical: true),
                      pw.Expanded(
                        child: row * 2 + col < page.length
                            ? _slip(page[row * 2 + col], head)
                            : pw.SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
  return doc.save();
}

Future<void> printInviteSlips(
  List<InviteSlip> slips, {
  required Letterhead head,
}) async {
  final bytes = await buildInviteSlips(slips, head: head);
  await Printing.layoutPdf(onLayout: (_) async => bytes);
}

pw.Widget _cut({bool vertical = false}) => pw.Container(
  width: vertical ? 1 : null,
  height: vertical ? null : 1,
  margin: vertical
      ? const pw.EdgeInsets.symmetric(horizontal: 6)
      : const pw.EdgeInsets.symmetric(vertical: 6),
  decoration: pw.BoxDecoration(
    border: pw.Border(
      left: vertical
          ? const pw.BorderSide(
              color: pdfLine,
              width: 0.8,
              style: pw.BorderStyle.dashed,
            )
          : pw.BorderSide.none,
      top: vertical
          ? pw.BorderSide.none
          : const pw.BorderSide(
              color: pdfLine,
              width: 0.8,
              style: pw.BorderStyle.dashed,
            ),
    ),
  ),
);

pw.Widget _slip(InviteSlip s, Letterhead head) => pw.Padding(
  padding: const pw.EdgeInsets.all(5),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Row(
        children: [
          if (head.logo != null)
            pw.Padding(
              padding: const pw.EdgeInsetsDirectional.only(end: 6),
              child: pw.Image(
                pw.MemoryImage(head.logo!),
                width: 20,
                height: 20,
                fit: pw.BoxFit.contain,
              ),
            ),
          pw.Expanded(
            child: pw.Text(
              head.name,
              maxLines: 1,
              style: const pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: pdfMuted,
              ),
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 5),
      pw.Expanded(
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // اوږد نومونه لیک کوچنی کوي — هېڅ ګام نه ورکېږي.
            pw.Expanded(
              child: pw.LayoutBuilder(
                builder: (_, box) => pw.FittedBox(
                  fit: pw.BoxFit.scaleDown,
                  alignment: pdfDirection == pw.TextDirection.rtl
                      ? pw.Alignment.topRight
                      : pw.Alignment.topLeft,
                  child: pw.SizedBox(
                    width: box!.maxWidth,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          s.title,
                          maxLines: 2,
                          style: const pw.TextStyle(
                            fontSize: 14.5,
                            fontWeight: pw.FontWeight.bold,
                            color: pdfInk,
                          ),
                        ),
                        pw.Text(
                          pdfNum(s.detail),
                          maxLines: 2,
                          style: const pw.TextStyle(
                            fontSize: 9.5,
                            color: pdfMuted,
                          ),
                        ),
                        pw.SizedBox(height: 9),
                        for (final (n, t) in [
                          tr('د تلیفون په کمره دا نښه وګورئ.'),
                          tr('اپ نصب کړئ او پرانیزئ.'),
                          tr('د ماشوم حاضري او نمرې به له کوره وینئ.'),
                        ].indexed)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(bottom: 4),
                            child: pw.Text(
                              '${pdfNum(n + 1)}. $t',
                              style: const pw.TextStyle(
                                fontSize: 10,
                                color: pdfInk,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            pw.SizedBox(width: 6),
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: s.link,
              width: 39 * PdfPageFormat.mm,
              height: 39 * PdfPageFormat.mm,
              color: pdfInk,
              drawText: false,
            ),
          ],
        ),
      ),
      pw.Row(
        children: [
          pw.Text(
            tr('یا کوډ:'),
            style: const pw.TextStyle(fontSize: 8.5, color: pdfMuted),
          ),
          pw.SizedBox(width: 5),
          pw.Text(
            InviteCode.pretty(s.code),
            textDirection: pw.TextDirection.ltr,
            style: const pw.TextStyle(
              fontSize: 13.5,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.8,
              color: pdfInk,
            ),
          ),
          pw.Spacer(),
          pw.Text(
            tr('تر {0}', [pdfNum(calendarDate(s.until))]),
            style: const pw.TextStyle(fontSize: 8.5, color: pdfMuted),
          ),
        ],
      ),
      // د هغه چا لپاره چې کمره نه لري: له کوډ سره دا پته هم لیکي.
      if (!PhoneLink.isLan(Uri.parse(s.link)))
        pw.Row(
          children: [
            pw.Text(
              tr('پته:'),
              style: const pw.TextStyle(fontSize: 8.5, color: pdfMuted),
            ),
            pw.SizedBox(width: 5),
            pw.Text(
              Uri.parse(s.link).authority,
              textDirection: pw.TextDirection.ltr,
              style: const pw.TextStyle(fontSize: 8.5, color: pdfInk),
            ),
          ],
        ),
    ],
  ),
);
