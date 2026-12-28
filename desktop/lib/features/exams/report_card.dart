import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/calendars.dart';
import '../../core/utils/pdf_kit.dart';
import '../../data/repositories/exam_repository.dart';
import '../../core/l10n/tr.dart';

/// د شاګرد کارنامه — چاپي بڼه.
///
/// **ولې هر شاګرد یوه بشپړه پاڼه؟** ځکه چې کارنامه کور ته ځي او د
/// پلار په لاس کې پاتې کېږي. که دوه په یوه پاڼه وای، هغه به يې
/// پرې کولو ته اړ و — او د یوه بل کور د ماشوم نمرې به يې لیدلې.
///
/// څو ازموینې (څلورنیم‌میاشتنۍ + کلنۍ) = **د کال کارنامه**: د هرې ازموینې
/// ستنه، بیا مجموعه له ۱۰۰.
Future<void> printReportCards({
  required ExamRepository exams,
  required List<int> examIds,
  required List<int> studentIds,
}) async {
  final cards = await exams.reportCards(
    examIds: examIds,
    studentIds: studentIds,
  );
  if (cards.isEmpty) return;
  final yearId = cards.first.exams.first.academicYearId;
  final year = await (exams.db.select(
    exams.db.academicYears,
  )..where((y) => y.id.equals(yearId))).getSingleOrNull();
  final bytes = await buildReportCards(
    cards: cards,
    head: await Letterhead.of(exams.db),
    yearLabel: year?.label ?? '',
  );
  await Printing.layoutPdf(onLayout: (_) async => bytes);
}

Future<Uint8List> buildReportCards({
  required List<ReportCard> cards,
  required Letterhead head,
  required String yearLabel,
}) async {
  final doc = pw.Document(theme: await pdfTheme());
  for (final c in cards) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(14 * PdfPageFormat.mm),
        textDirection: pdfDirection,
        build: (_) => _card(c, head: head, yearLabel: yearLabel),
      ),
    );
  }
  return doc.save();
}

const PdfColor _ink = PdfColor.fromInt(0xFF141726);
const PdfColor _muted = PdfColor.fromInt(0xFF6B7189);
const PdfColor _line = PdfColor.fromInt(0xFFD8DCE8);
const PdfColor _brand = PdfColor.fromInt(0xFF5B4BE8);
const PdfColor _ok = PdfColor.fromInt(0xFF10B981);
const PdfColor _bad = PdfColor.fromInt(0xFFF43F5E);

pw.Widget _card(
  ReportCard card, {
  required Letterhead head,
  required String yearLabel,
}) {
  final r = card.result;
  final exams = card.exams;
  final multi = exams.length > 1;
  // نیمګړې پایله نه شنه ده او نه سره — د مور/پلار لاس ته یوه پاڼه چې
  // «ناکام» پرې لیکلي وي، پداسې حال کې چې نمرې لا نه دي ثبت، ظلم دی.
  final tone = !r.isComplete
      ? _muted
      : r.passedAll
      ? _ok
      : _bad;
  final tint = !r.isComplete
      ? const PdfColor.fromInt(0xFFF1F3F8)
      : r.passedAll
      ? const PdfColor.fromInt(0xFFE7F8F1)
      : const PdfColor.fromInt(0xFFFEECEF);
  // ډېر مضامین = لږ ټیټې کرښې، چې لاسلیکونه له پاڼې ونه وځي.
  final pad = r.subjects.length > 14 ? 4.0 : 7.0;
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      // ── سرلیک ──────────────────────────────────────────
      pdfLetterhead(head, color: _brand, size: 19),
      pw.SizedBox(height: 12),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 9, horizontal: 14),
        decoration: pw.BoxDecoration(
          color: const PdfColor.fromInt(0xFFF0EFFD),
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            // د څو ازموینو نومونه اوږدېږي — بیا دوه کرښې، نه د نېټې پر سر.
            pw.Expanded(
              child: pw.Text(
                multi
                    ? tr('د کال کارنامه — {0}', [
                        exams.map((e) => e.name).join(' + '),
                      ])
                    : tr('د زده‌کړې کارنامه — {0}', [exams.first.name]),
                style: const pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: _brand,
                ),
              ),
            ),
            pw.SizedBox(width: 16),
            pw.Text(
              tr('درسي کال {0}  ·  {1}', [
                pdfNum(yearLabel),
                pdfNum(calendarDate(exams.last.endsOn)),
              ]),
              style: const pw.TextStyle(fontSize: 10, color: _muted),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 14),

      // ── د شاګرد پېژندنه ────────────────────────────────
      pw.Row(
        children: [
          _field(
            tr('نوم'),
            [
              r.student.firstName,
              if (r.student.lastName?.isNotEmpty ?? false) r.student.lastName!,
            ].join(' '),
          ),
          _field(tr('د پلار نوم'), r.student.fatherName),
          _field(tr('ټولګی'), card.className),
          _field(tr('د داخلې نمبر'), pdfNum(r.student.admissionNo)),
        ],
      ),
      pw.SizedBox(height: 18),

      // ── د مضمونونو جدول ────────────────────────────────
      pdfRtlTable(
        border: pw.TableBorder.all(color: _line, width: 0.6),
        widths: {
          0: const pw.FlexColumnWidth(2.6),
          for (var i = 1; i <= (multi ? exams.length + 2 : 4); i++)
            i: const pw.FlexColumnWidth(1.3),
        },
        rows: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF1F3F9),
            ),
            verticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: [
              _th(tr('مضمون')),
              if (multi) ...[
                for (var i = 0; i < exams.length; i++) _th(_partHead(card, i)),
                _th(
                  tr('مجموعه\n(له {0})', [pdfNum(r.subjects.first.fullMark)]),
                ),
              ] else ...[
                _th(tr('بشپړه')),
                _th(tr('لاسته راغلې')),
                _th(tr('سلنه')),
              ],
              _th(tr('پایله')),
            ],
          ),
          for (final s in r.subjects)
            pw.TableRow(
              children: [
                _td(
                  pad: pad,
                  s.subjectName,
                  align: pw.TextAlign.start,
                  bold: true,
                ),
                if (multi) ...[
                  for (final q in s.parts)
                    _td(
                      pad: pad,
                      q == null ? '' : _mark(q),
                      color: q?.isAbsent ?? false ? _bad : _ink,
                    ),
                  _td(pad: pad, _mark(s), bold: true),
                ] else ...[
                  _td(pad: pad, pdfNum(s.fullMark)),
                  _td(pad: pad, _mark(s), color: s.isAbsent ? _bad : _ink),
                  _td(
                    pad: pad,
                    s.isAbsent || s.obtained == null
                        ? '—'
                        : tr('{0}٪', [pdfNum(s.percent.round())]),
                  ),
                ],
                _td(
                  pad: pad,
                  !s.isEntered
                      ? tr('لا نشته')
                      : s.passed
                      ? tr('کامیاب')
                      : tr('ناکام'),
                  color: !s.isEntered
                      ? _ink
                      : s.passed
                      ? _ok
                      : _bad,
                  bold: true,
                ),
              ],
            ),
        ],
      ),
      pw.SizedBox(height: 18),

      // ── لنډیز ──────────────────────────────────────────
      pw.Row(
        children: [
          _summary(
            tr('مجموعه'),
            tr('{0} له {1}', [_fmt(r.obtainedTotal), pdfNum(r.enteredFull)]),
          ),
          _summary(tr('سلنه'), tr('{0}٪', [pdfNum(r.percent.round())])),
          _summary(tr('ارزونه'), r.hasMarks ? r.band.label : '—'),
          _summary(
            tr('مقام'),
            r.rank == 0
                ? '—'
                : tr('{0}م له {1}', [pdfNum(r.rank), pdfNum(r.outOf)]),
          ),
          _summary(
            tr('حاضري'),
            card.marked == 0
                ? '—'
                : tr('{0}٪', [
                    pdfNum((card.present * 100 / card.marked).round()),
                  ]),
          ),
        ],
      ),
      pw.SizedBox(height: 14),

      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(vertical: 11, horizontal: 16),
        decoration: pw.BoxDecoration(
          color: tint,
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: pw.Text(
          !r.isComplete
              ? tr('پایله: لا نیمګړې ده — ټولې نمرې نه دي ثبت شوې')
              : r.passedAll
              ? tr('پایله: کامیاب')
              : tr('پایله: په {0} مضمون کې ناکام — {1}', [
                  pdfNum(r.failed.length),
                  r.failed.map((f) => f.subjectName).join(tr('، ')),
                ]),
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: tone,
          ),
        ),
      ),

      if (card.marked > 0) ...[
        pw.SizedBox(height: 10),
        pw.Text(
          tr('د کال حاضري: {0} ورځې حاضر، {1} غیرحاضر، {2} رخصت.', [
            pdfNum(card.present),
            pdfNum(card.absent),
            pdfNum(card.leave),
          ]),
          style: const pw.TextStyle(fontSize: 10, color: _muted),
        ),
      ],

      // ── د استاد خبره — په لاس لیکل کېږي ───────────────
      pw.SizedBox(height: 16),
      pw.Text(
        tr('د سرپرست استاد نظر او لارښوونه:'),
        style: const pw.TextStyle(
          fontSize: 10,
          fontWeight: pw.FontWeight.bold,
          color: _ink,
        ),
      ),
      for (var i = 0; i < 2; i++)
        pw.Container(
          height: 24,
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.8)),
          ),
        ),

      pw.Spacer(),

      // ── لاسلیکونه ──────────────────────────────────────
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pdfSign(tr('د سرپرست استاد لاسلیک')),
          pdfSign(tr('د مدیر لاسلیک او مهر')),
          pdfSign(tr('د والدینو لاسلیک')),
        ],
      ),
    ],
  );
}

/// «څلورنیم‌میاشتنۍ ازموینه (له ۴۰)».
String _partHead(ReportCard card, int i) {
  final full = card.result.subjects
      .map((s) => s.parts[i]?.fullMark)
      .nonNulls
      .firstOrNull;
  return '${card.exams[i].name}${full == null ? '' : tr('\n(له {0})', [pdfNum(full)])}';
}

String _mark(SubjectResult s) => s.isAbsent
    ? tr('غیرحاضر')
    : s.obtained == null
    ? '—'
    : _fmt(s.obtained!);

pw.Widget _field(String label, String value) => pw.Expanded(
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
      pw.SizedBox(height: 2),
      pw.Text(
        value,
        style: const pw.TextStyle(
          fontSize: 11,
          fontWeight: pw.FontWeight.bold,
          color: _ink,
        ),
      ),
    ],
  ),
);

pw.Widget _th(String text) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 8),
  child: pw.Text(
    text,
    textAlign: pw.TextAlign.center,
    style: const pw.TextStyle(
      fontSize: 9.5,
      fontWeight: pw.FontWeight.bold,
      color: _muted,
    ),
  ),
);

pw.Widget _td(
  String text, {
  required double pad,
  PdfColor color = _ink,
  bool bold = false,
  pw.TextAlign align = pw.TextAlign.center,
}) => pw.Padding(
  padding: pw.EdgeInsets.symmetric(vertical: pad, horizontal: 8),
  child: pw.Text(
    text,
    textAlign: align,
    style: pw.TextStyle(
      fontSize: 10,
      color: color,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    ),
  ),
);

pw.Widget _summary(String label, String value) => pw.Expanded(
  child: pw.Container(
    margin: const pw.EdgeInsets.symmetric(horizontal: 3),
    padding: const pw.EdgeInsets.symmetric(vertical: 10),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _line, width: 0.6),
      borderRadius: pw.BorderRadius.circular(7),
    ),
    child: pw.Column(
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
        pw.SizedBox(height: 3),
        pw.Text(
          value,
          style: const pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: _ink,
          ),
        ),
      ],
    ),
  ),
);

String _fmt(double v) =>
    pdfNum(v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1));
