import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../data/repositories/paper_repository.dart';
import '../../core/l10n/tr.dart';

List<String> get paperLetters => [
  tr('الف'),
  tr('ب'),
  tr('ج'),
  tr('د'),
  tr('هـ'),
  tr('و'),
];
List<String> get paperOrdinals => [
  tr('لومړۍ'),
  tr('دویمه'),
  tr('درېیمه'),
  tr('څلورمه'),
  tr('پنځمه'),
  tr('شپږمه'),
  tr('اوومه'),
  tr('اتمه'),
  tr('نهمه'),
  tr('لسمه'),
];

/// د یوې برخې پوښتنې: څو پرله‌پسې پوښتنې چې یو ډول لري.
typedef PaperSection = ({
  QuestionType type,
  int first,
  List<PaperQuestion> questions,
});

/// پرله‌پسې ورته پوښتنې یوه برخه جوړوي — پر پرده او چاپ کې یو شان.
List<PaperSection> paperSections(List<PaperQuestion> qs) {
  final out = <PaperSection>[];
  for (final (i, q) in qs.indexed) {
    if (out.isNotEmpty && out.last.type == q.type) {
      out.last.questions.add(q);
    } else {
      out.add((type: q.type, first: i, questions: [q]));
    }
  }
  return out;
}

/// شاګرد ته لارښوونه — د ډول او بڼې له مخې، نو استاد يې نه لیکي.
String sectionHint(PaperSection s) => switch (s.type) {
  QuestionType.essay =>
    s.questions.every((q) => q.lines == 0)
        ? tr('ځوابونه په ځوابیه ورقه کې ولیکئ.')
        : tr('لاندې پوښتنو ته بشپړ ځواب ولیکئ.'),
  QuestionType.choice => tr('یوازې یو سم ځواب په نښه کړئ.'),
  QuestionType.blank => tr('خالي ځایونه په مناسبو کلمو ډک کړئ.'),
  QuestionType.truefalse =>
    s.questions.every((q) => q.style == MarkStyle.tick)
        ? tr('د سم ځواب خانه په نښه کړئ.')
        : tr('د صحیح جملې مخې ته «ص» او د غلطې مخې ته «غ» ولیکئ.'),
};

/// «۱ نمره» خو «۲ نمرې».
String marksLabel(int n) => '$n ${n == 1 ? tr('نمره') : tr('نمرې')}';

/// د ځوابونو ستنې: لنډ ځوابونه یوه کرښه، اوږد هر یو خپله کرښه.
int choiceColumns(PaperQuestion q) {
  if (q.columns > 0) return q.columns;
  final longest = q.options.fold(0, (a, o) => math.max(a, o.trim().length));
  return longest <= 14
      ? 4
      : longest <= 34
      ? 2
      : 1;
}

/// څه چاپ شي — سوالیه پاڼه، ځوابیه ورقه، د استاد کیلي.
Future<Uint8List> buildPaperJob({
  required PaperRow row,
  required Letterhead head,
  bool questions = true,
  int sheets = 0,
  bool key = false,
}) async {
  final theme = await pdfTheme();
  Future<pw.Document> build(int? total) async {
    final doc = pw.Document(theme: theme);
    if (questions) doc.addPage(_paper(row, head, total));
    for (var i = 0; i < sheets; i++) {
      doc.addPage(_sheet(row, head, i, sheets));
    }
    if (key) doc.addPage(_key(row, head));
    return doc;
  }

  // «مخ ۱ له ۲» یوازې د پوښتنو پاڼې شمېري، نه ځوابیه ورقې — نو لومړی
  // یوازې هغه جوړېږي چې شمېر يې معلوم شي.
  int? total;
  if (questions && (sheets > 0 || key)) {
    final probe = pw.Document(theme: theme)..addPage(_paper(row, head, null));
    await probe.save();
    total = probe.document.pdfPageList.pages.length;
  }
  return (await build(total)).save();
}

Future<Uint8List> buildPaper({
  required PaperRow row,
  required Letterhead head,
}) => buildPaperJob(row: row, head: head);

const _margin = pw.EdgeInsets.fromLTRB(
  15 * PdfPageFormat.mm,
  12 * PdfPageFormat.mm,
  15 * PdfPageFormat.mm,
  11 * PdfPageFormat.mm,
);

/// نرمې نقطې، نه توره کرښه: لیک پرې پاک ښکاري.
const _dot = PdfColor.fromInt(0xFFAEB5C2);

/// د ځواب یوه نقطه‌يي کرښه.
pw.Widget _dotted(double height) => pw.SizedBox(
  height: height,
  child: pw.CustomPaint(
    size: PdfPoint(double.infinity, height),
    painter: (canvas, size) => canvas
      ..setStrokeColor(_dot)
      ..setLineWidth(0.8)
      ..setLineCap(PdfLineCap.round)
      ..setLineDashPattern([0.01, 3])
      ..drawLine(0, 1, size.x, 1)
      ..strokePath()
      ..setLineDashPattern(),
  ),
);

/// «نوم: ــــــ» — ارزښت، یا د لیکلو نقطه‌يي ځای.
pw.Widget _info(String label, String? value, {int flex = 1}) => pw.Expanded(
  flex: flex,
  child: pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    child: pw.Row(
      // اوږد نوم دوه کرښې کېږي — نښه يې له لومړۍ کرښې سره پاتې وي.
      crossAxisAlignment: value == null
          ? pw.CrossAxisAlignment.end
          : pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '$label: ',
          style: const pw.TextStyle(fontSize: 10, color: pdfMuted),
        ),
        pw.Expanded(
          child: value == null
              ? _dotted(13)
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

pw.Widget _infoBox(List<List<pw.Widget>> rows) => pw.Container(
  decoration: pw.BoxDecoration(
    border: pw.Border.all(color: pdfMuted, width: 0.7),
    borderRadius: pw.BorderRadius.circular(6),
  ),
  child: pw.Column(
    children: [
      for (final (i, r) in rows.indexed) ...[
        if (i > 0) pw.Container(height: 0.6, color: pdfLine),
        pw.Row(children: r),
      ],
    ],
  ),
);

pw.MultiPage _paper(PaperRow row, Letterhead head, int? total) {
  final p = row.paper;
  final doc = row.doc;
  final size = doc.options.size;
  final base = pw.TextStyle(fontSize: size, lineSpacing: size * 0.35);

  pw.Widget heading(int i, PaperSection s) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 8),
    child: pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: pw.BoxDecoration(
        color: pdfHeadBg,
        borderRadius: pw.BorderRadius.circular(5),
      ),
      child: pw.Row(
        children: [
          _label(
            tr('{0} برخه — {1}', [
              i < paperOrdinals.length ? paperOrdinals[i] : pdfNum(i + 1),
              s.type.label,
            ]),
            style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: _label(
              sectionHint(s),
              style: pw.TextStyle(fontSize: size - 2, color: pdfMuted),
            ),
          ),
          _label(
            pdfNum(marksLabel(s.questions.fold<int>(0, (a, q) => a + q.marks))),
            style: pw.TextStyle(
              fontSize: size - 1.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    ),
  );

  // **چوکاټ د پروګرام په لوري، پوښتنې په خپل لوري.** د انګلیسي مضمون
  // پوښتنې په پښتو پروګرام کې هم له کیڼه پیلېږي، او برعکس.
  final direction = pdfTextDirection([for (final q in doc.questions) q.text]);
  List<pw.Widget> parts(int i, PaperQuestion q) => [
    for (final w in _question(i, q, base))
      pw.Directionality(textDirection: direction, child: w),
  ];

  final body = <pw.Widget>[];
  final sections = paperSections(doc.questions);
  for (final (k, s) in sections.indexed) {
    if (k > 0 && doc.options.sections) body.add(pw.SizedBox(height: 5));
    for (final (i, q) in s.questions.indexed) {
      final pieces = parts(s.first + i, q);
      // سرلیک هېڅکله یوازې د پاڼې په پای کې نه پاتې کېږي.
      if (i == 0 && doc.options.sections) {
        body
          ..add(
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [heading(k, s), pieces.first],
            ),
          )
          ..addAll(pieces.skip(1));
      } else {
        body.addAll(pieces);
      }
    }
  }

  return pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: _margin,
    maxPages: 200,
    textDirection: pdfDirection,
    header: (c) => c.pageNumber == 1
        ? pw.SizedBox()
        : pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 12),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    pdfNum(p.title),
                    style: const pw.TextStyle(fontSize: 9.5, color: pdfMuted),
                  ),
                ),
                pw.SizedBox(
                  width: 190,
                  child: pw.Row(children: [_info(tr('نوم'), null)]),
                ),
              ],
            ),
          ),
    footer: (c) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          _label(
            c.pageNumber < (total ?? c.pagesCount)
                ? tr('بل مخ ته واړوئ')
                : tr('بریالي اوسئ!'),
            style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
          ),
          _label(
            tr('مخ {0} له {1}', [
              pdfNum(c.pageNumber),
              pdfNum(total ?? c.pagesCount),
            ]),
            style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
          ),
        ],
      ),
    ),
    build: (_) => [
      pw.Center(
        child: pw.Text(
          tr('بسم الله الرحمن الرحیم'),
          style: const pw.TextStyle(fontSize: 11, color: pdfMuted),
        ),
      ),
      pw.SizedBox(height: 5),
      pdfLetterhead(head, size: 17),
      pw.SizedBox(height: 7),
      pw.Center(
        child: pw.Text(
          pdfNum(p.title),
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(
            fontSize: 14,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ),
      pw.SizedBox(height: 9),
      _infoBox([
        [
          _info(tr('ټولګی'), row.gradeName ?? '—', flex: 3),
          _info(tr('کتاب'), row.subjectName ?? '—', flex: 4),
          _info(tr('وخت'), tr('{0} دقیقې', [pdfNum(p.minutes)]), flex: 3),
          _info(tr('ټولې نمرې'), pdfNum(p.fullMark), flex: 3),
        ],
        [
          _info(tr('نوم'), null, flex: 4),
          _info(tr('د پلار نوم'), null, flex: 4),
          _info(trAs('لنډ', 'نمبر'), null, flex: 2),
          _info(tr('اخیستې نمرې'), null, flex: 3),
        ],
      ]),
      if ((p.instructions ?? '').isNotEmpty)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 9),
          child: _label(
            tr('لارښوونه: {0}', [pdfNum(p.instructions!)]),
            style: const pw.TextStyle(fontSize: 10.5, color: pdfMuted),
          ),
        ),
      pw.SizedBox(height: 12),
      ...body,
    ],
  );
}

/// د پاڼې خپل متن (سرلیک، لارښوونه، «15 marks»). پوښتنې کېدای شي پښتو وي
/// او پروګرام انګلیسي — نو هر متن د خپلو تورو په لوري لیکل کېږي.
pw.Widget _label(String text, {pw.TextStyle? style}) =>
    pw.Text(text, style: style, textDirection: pdfTextDirection([text]));

/// شمېرې د متن په ژبه: په انګلیسي پوښتنه کې «2 + 3»، نه «۲ + ۳».
String _digits(String text, pw.TextDirection direction) =>
    direction == pw.TextDirection.ltr ? Numerals.toLatin(text) : pdfNum(text);

/// یوه پوښتنه — **څو ټوټې**، نه یو کلک بکس: شل کرښې ځواب باید بلې پاڼې
/// ته تېر شي، نه دا چې سند ونه جوړېږي.
List<pw.Widget> _question(int i, PaperQuestion q, pw.TextStyle base) {
  final size = base.fontSize!;
  final direction = pdfTextDirection([q.text]);
  final text = _digits(q.printed, direction);
  final number = pw.SizedBox(
    width: size * 2.1,
    child: pw.Text(
      '${pdfNum(i + 1)}.',
      style: base.copyWith(fontWeight: pw.FontWeight.bold),
    ),
  );
  final marks = pw.Padding(
    padding: const pw.EdgeInsetsDirectional.only(start: 10),
    child: _label(
      '(${pdfNum(marksLabel(q.marks))})',
      style: pw.TextStyle(fontSize: size - 2.5, color: pdfMuted),
    ),
  );

  // تر یوې پاڼې اوږد متن (یو بشپړ عبارت د ژباړې لپاره) هم باید مات شي.
  if (text.length > 1400) {
    final paras = text.split('\n');
    return [
      pw.Row(children: [number, pw.Spacer(), marks]),
      for (final t in paras)
        pw.Paragraph(
          text: t,
          margin: const pw.EdgeInsets.only(bottom: 4),
          style: base,
        ),
      for (var k = 0; k < q.lines; k++) _dotted(24),
      pw.SizedBox(height: size),
    ];
  }

  return [
    pw.Padding(
      padding: pw.EdgeInsets.only(
        bottom: q.type == QuestionType.essay && q.lines > 0 ? 2 : size * 0.72,
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              number,
              pw.Expanded(
                child: pw.Text(text, style: base, textDirection: direction),
              ),
              if (q.type == QuestionType.truefalse) _tf(q.style, size),
              marks,
            ],
          ),
          if (q.type == QuestionType.choice)
            pw.Padding(
              padding: pw.EdgeInsetsDirectional.only(
                start: size * 2.1,
                top: size * 0.55,
              ),
              child: _options(q, size),
            ),
        ],
      ),
    ),
    if (q.type == QuestionType.essay && q.lines > 0) ...[
      for (var k = 0; k < q.lines; k++) _dotted(24),
      pw.SizedBox(height: size * 1.2),
    ],
  ];
}

/// د ص / غ ځای.
pw.Widget _tf(MarkStyle style, double size) {
  pw.Widget square(String t) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      _label(t, style: pw.TextStyle(fontSize: size - 1)),
      pw.SizedBox(width: 5),
      pw.Container(
        width: size + 1,
        height: size + 1,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: pdfInk, width: 0.8),
          borderRadius: pw.BorderRadius.circular(2.5),
        ),
      ),
    ],
  );
  return pw.Padding(
    padding: const pw.EdgeInsetsDirectional.only(start: 12),
    child: switch (style) {
      MarkStyle.bracket => pw.CustomPaint(
        size: PdfPoint(size * 3.4, size * 1.55),
        painter: (c, s) {
          final w = s.y * 0.26;
          c
            ..setStrokeColor(pdfInk)
            ..setLineWidth(1)
            ..setLineCap(PdfLineCap.round)
            ..moveTo(w, 0)
            ..curveTo(0, s.y * 0.28, 0, s.y * 0.72, w, s.y)
            ..moveTo(s.x - w, 0)
            ..curveTo(s.x, s.y * 0.28, s.x, s.y * 0.72, s.x - w, s.y)
            ..strokePath();
        },
      ),
      MarkStyle.box => pw.Container(
        width: size * 2.5,
        height: size * 1.55,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: pdfInk, width: 0.9),
          borderRadius: pw.BorderRadius.circular(4),
        ),
      ),
      MarkStyle.tick => pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          square(tr('صحیح')),
          pw.SizedBox(width: 12),
          square(tr('غلط')),
        ],
      ),
    },
  );
}

/// ځوابونه په برابرو ستنو کې، هر یو له خپلې کړۍ سره.
pw.Widget _options(PaperQuestion q, double size) {
  final list = [
    for (final (i, o) in q.options.indexed)
      if (o.trim().isNotEmpty) (i, o.trim()),
  ];
  final cols = choiceColumns(q);
  pw.Widget one((int, String) o) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Container(
        width: size * 1.5,
        height: size * 1.5,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          shape: pw.BoxShape.circle,
          border: pw.Border.all(color: pdfInk, width: 0.8),
        ),
        child: pw.Text(
          paperLetters[o.$1 % paperLetters.length],
          style: pw.TextStyle(fontSize: size * 0.68),
        ),
      ),
      pw.SizedBox(width: 6),
      pw.Expanded(
        child: pw.Text(
          _digits(o.$2, pdfTextDirection([o.$2])),
          textDirection: pdfTextDirection([o.$2]),
          style: pw.TextStyle(fontSize: size - 0.5, lineSpacing: size * 0.25),
        ),
      ),
    ],
  );
  return pw.Column(
    children: [
      for (var i = 0; i < list.length; i += cols)
        pw.Padding(
          padding: pw.EdgeInsets.only(top: i == 0 ? 0 : size * 0.5),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (var k = 0; k < cols; k++) ...[
                if (k > 0) pw.SizedBox(width: 12),
                pw.Expanded(
                  child: i + k < list.length ? one(list[i + k]) : pw.SizedBox(),
                ),
              ],
            ],
          ),
        ),
    ],
  );
}

/// **ځوابیه ورقه** — سپینه پاڼه، نرمې نقطه‌يي کرښې، د شاګرد معلومات.
pw.Page _sheet(PaperRow row, Letterhead head, int i, int total) {
  final first = i == 0;
  return pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: _margin,
    textDirection: pdfDirection,
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        if (first) ...[pdfLetterhead(head, size: 14), pw.SizedBox(height: 6)],
        pw.Center(
          child: pw.Text(
            tr('ځوابیه ورقه'),
            style: pw.TextStyle(
              fontSize: first ? 17 : 13,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        _infoBox([
          [
            _info(tr('نوم'), null, flex: 4),
            _info(tr('د پلار نوم'), null, flex: 4),
            _info(trAs('لنډ', 'نمبر'), null, flex: 2),
          ],
          if (first)
            [
              _info(tr('ټولګی'), row.gradeName, flex: 3),
              _info(tr('کتاب'), row.subjectName, flex: 4),
              _info(tr('نېټه'), null, flex: 3),
            ],
        ]),
        pw.SizedBox(height: 10),
        pw.Expanded(
          child: row.doc.options.dotted
              ? pw.CustomPaint(
                  size: const PdfPoint(double.infinity, double.infinity),
                  painter: (c, s) {
                    c
                      ..setStrokeColor(_dot)
                      ..setLineWidth(0.8)
                      ..setLineCap(PdfLineCap.round)
                      ..setLineDashPattern([0.01, 3]);
                    const step = 9 * PdfPageFormat.mm;
                    for (var y = s.y - step; y >= 0; y -= step) {
                      c.drawLine(0, y, s.x, y);
                    }
                    c
                      ..strokePath()
                      ..setLineDashPattern();
                  },
                )
              : pw.SizedBox(),
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              pdfNum(row.paper.title),
              style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
            ),
            _label(
              tr('پاڼه {0}{1}', [
                pdfNum(i + 1),
                total > 1 ? tr(' له {0}', [pdfNum(total)]) : '',
              ]),
              style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
            ),
          ],
        ),
      ],
    ),
  );
}

/// **د ځوابونو کیلي** — یوازې د استاد لپاره.
pw.MultiPage _key(PaperRow row, Letterhead head) {
  final qs = row.questions;
  String answer(PaperQuestion q) => q.type == QuestionType.essay
      ? tr('استاد يې ارزوي')
      : q.answerText.isEmpty
      ? '—'
      : q.type == QuestionType.choice
      ? '${paperLetters[q.answer! % paperLetters.length]}) ${q.answerText}'
      : q.answerText;
  return pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: _margin,
    textDirection: pdfDirection,
    header: (_) => pdfHeader(
      schoolName: head.name,
      title: tr('د ځوابونو کیلي — {0}', [pdfNum(row.paper.title)]),
      subtitle: tr('یوازې د استاد لپاره'),
    ),
    build: (_) => [
      pdfTable(
        columns: [
          trAs('لنډ', 'نمبر'),
          tr('ډول'),
          tr('پوښتنه'),
          tr('سم ځواب'),
          tr('نمرې'),
        ],
        weights: const {2: 1.5, 3: 1.2},
        numericColumns: const [0, 1, 4],
        rows: [
          for (final (i, q) in qs.indexed)
            [
              pdfNum(i + 1),
              q.type.label,
              pdfNum(q.text.replaceAll('\n', ' ')),
              pdfNum(answer(q)),
              pdfNum(q.marks),
            ],
        ],
      ),
    ],
  );
}
