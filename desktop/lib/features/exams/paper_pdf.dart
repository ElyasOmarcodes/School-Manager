import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/pdf_kit.dart';
import '../../data/repositories/paper_repository.dart';

Future<void> printPaper({
  required PaperRow row,
  required Letterhead head,
}) async {
  final bytes = await buildPaper(row: row, head: head);
  await Printing.layoutPdf(onLayout: (_) async => bytes);
}

const _abjad = ['الف', 'ب', 'ج', 'د', 'هـ', 'و'];

/// **سوالیه پاڼه** — د شاګرد نوم ته ځای، پوښتنې، نمرې، د ځواب کرښې.
Future<Uint8List> buildPaper({
  required PaperRow row,
  required Letterhead head,
}) async {
  final doc = pw.Document(theme: await pdfTheme());
  final p = row.paper;

  pw.Widget info(String label, String? value, {int flex = 1}) => pw.Expanded(
    flex: flex,
    child: pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            '$label: ',
            style: const pw.TextStyle(fontSize: 10, color: pdfMuted),
          ),
          pw.Expanded(
            child: value == null
                ? pw.Container(
                    height: 12,
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(
                        bottom: pw.BorderSide(color: pdfMuted, width: 0.6),
                      ),
                    ),
                  )
                : pw.Text(
                    value,
                    style: const pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
          ),
        ],
      ),
    ),
  );

  pw.Widget answerLines(int n) => pw.Column(
    children: [
      for (var i = 0; i < n; i++)
        pw.Container(
          height: 21,
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: pdfLine, width: 0.7),
            ),
          ),
        ),
    ],
  );

  pw.Widget box(String text) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Container(
        width: 10,
        height: 10,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: pdfInk, width: 0.7),
        ),
      ),
      pw.SizedBox(width: 6),
      pw.Text(text, style: const pw.TextStyle(fontSize: 11)),
    ],
  );

  pw.Widget question(int i, PaperQuestion q) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 15),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 24,
              child: pw.Text(
                '${pdfNum(i + 1)}.',
                style: const pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Expanded(
              child: pw.Text(
                pdfNum(q.text),
                style: const pw.TextStyle(fontSize: 12, lineSpacing: 4),
              ),
            ),
            pw.SizedBox(width: 10),
            pw.Text(
              '(${pdfNum(q.marks)} نمرې)',
              style: const pw.TextStyle(fontSize: 9.5, color: pdfMuted),
            ),
          ],
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(right: 24, top: 6),
          child: switch (q.type) {
            QuestionType.choice => pw.Wrap(
              spacing: 26,
              runSpacing: 7,
              children: [
                for (final (k, o) in q.options.indexed)
                  if (o.trim().isNotEmpty)
                    box('${_abjad[k % _abjad.length]}) ${pdfNum(o)}'),
              ],
            ),
            QuestionType.truefalse => pw.Row(
              children: [box('سم'), pw.SizedBox(width: 30), box('غلط')],
            ),
            QuestionType.blank => pw.SizedBox(),
            _ => answerLines(q.lines),
          },
        ),
      ],
    ),
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(14 * PdfPageFormat.mm),
      textDirection: pw.TextDirection.rtl,
      footer: (c) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'بریالي اوسئ!',
              style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
            ),
            pw.Text(
              'مخ ${pdfNum(c.pageNumber)} له ${pdfNum(c.pagesCount)}',
              style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
            ),
          ],
        ),
      ),
      build: (_) => [
        pw.Center(
          child: pw.Text(
            'بسم الله الرحمن الرحیم',
            style: const pw.TextStyle(fontSize: 11, color: pdfMuted),
          ),
        ),
        pw.SizedBox(height: 6),
        pdfLetterhead(head, size: 17),
        pw.SizedBox(height: 8),
        pw.Center(
          child: pw.Text(
            pdfNum(p.title),
            style: const pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 10),
        pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: pdfInk, width: 0.8),
          ),
          child: pw.Column(
            children: [
              pw.Row(
                children: [
                  info('ټولګی', row.gradeName ?? '—'),
                  info('کتاب', row.subjectName ?? '—', flex: 2),
                  info('وخت', '${pdfNum(p.minutes)} دقیقې'),
                  info('ټولې نمرې', pdfNum(p.fullMark)),
                ],
              ),
              pw.Container(height: 0.6, color: pdfInk),
              pw.Row(
                children: [
                  info('نوم', null, flex: 2),
                  info('د پلار نوم', null, flex: 2),
                  info('نمبر', null),
                  info('اخیستې نمرې', null),
                ],
              ),
            ],
          ),
        ),
        if ((p.instructions ?? '').isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 9),
            child: pw.Text(
              'لارښوونه: ${pdfNum(p.instructions!)}',
              style: const pw.TextStyle(fontSize: 10.5, color: pdfMuted),
            ),
          ),
        pw.SizedBox(height: 16),
        for (final (i, q) in row.questions.indexed) question(i, q),
      ],
    ),
  );
  return doc.save();
}
