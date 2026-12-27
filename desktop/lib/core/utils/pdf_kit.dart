import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show TextDirection, rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/db/database.dart' show AppDatabase;
import 'numerals.dart';
import '../l10n/script.dart';
import '../l10n/tr.dart';

/// ═══════════════════════════════════════════════════════════
///  **د PDF ګډه بنسټ — چې هر صادرات یو شان او بشپړ وي.**
///
///  **کومې ستونزې دا برخه حل کوي؟**
///
///  ۱. **پرې شوی جدول.** یو جدول چې اته ستنې لري، په A4 کې نه
///     ځایېږي — نو وروستۍ ستنې له پاڼې بهر پاتې کېدې. حل يې دا
///     دی چې ستنې **د پاڼې د پلنوالي په برخو** وویشل شي، نه په
///     ثابتو پکسلونو: بیا مجموعه تل ۱۰۰٪ وي او هېڅ شی بهر نه ځي.
///
///  ۲. **پرې شوی متن.** یو اوږد نوم په یوه نرۍ ستنه کې پخوا
///     پرېدل. اوس هره خانه **راټولېږي** (wrap)، نو کرښه لوړېږي —
///     خو هېڅ توری نه ورکېږي.
///
///  ۳. **د پاڼې د بدلون سرلیک.** د دویمې پاڼې جدول به بې‌سرلیکه
///     پیل کېده او څوک به نه پوهېده چې کومه ستنه څه ده. اوس
///     سرلیک پر هره پاڼه تکرارېږي.
///
///  ۴. **بې‌ثباته ښکارېدنه.** هر صادرات به خپل فونټ او خپل رنګ
///     لرل. اوس یو تیم دی، یو ځل لوستل کېږي او کیش کېږي.
///
///  ۵. **د پاڼې غلطه اندازه.** یو جدول له څو ستنو سره په A4 کې
///     ښه دی؛ له لسو سره نه. [pageFor] د ستنو له شمېره پاڼه
///     ټاکي — عمودي، افقي، یا A3 — نو هېڅ وخت ډېر تنګ نه شي.
/// ═══════════════════════════════════════════════════════════

const PdfColor pdfInk = PdfColor.fromInt(0xFF1B1F2A);
const PdfColor pdfMuted = PdfColor.fromInt(0xFF6B7280);
const PdfColor pdfLine = PdfColor.fromInt(0xFFD9DEE7);
const PdfColor pdfHeadBg = PdfColor.fromInt(0xFFF1F3F8);
const PdfColor pdfZebra = PdfColor.fromInt(0xFFFAFBFD);

pw.ThemeData? _theme;

/// فونټونه یو ځل لوستل کېږي — د هر صادرات لپاره بیا لوستل
/// څو سوه میلي‌ثانیې وخت نیسي او پایله يې یوه ده.
Future<pw.ThemeData> pdfTheme() async {
  if (_theme != null) return _theme!;
  Future<pw.Font> font(String name) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  final (regular, bold, naskh) = await (
    font('Vazirmatn-Regular'),
    font('Vazirmatn-Bold'),
    font('NotoNaskhArabic-Regular'),
  ).wait;
  return _theme = pw.ThemeData.withFont(
    base: regular,
    bold: bold,
    fontFallback: [naskh], // ﷺ، ﷻ، ﷽
  );
}

/// **د محتوا له مخې سمه پاڼه.**
///
/// پخوا یوازې ستنې شمېرل کېدې: پنځه لنډې ستنې (خونه، بستر، نوم…) به
/// تل افقي پاڼه اخیسته، او یو ۱۰۰ کسیز لیست به څلور پاڼې شو چې دوه يې
/// بس وې. اوس د هرې ستنې اوږد متن هم شمېرل کېږي: که ټول په عمودي A4
/// کې ځایېږي، عمودي؛ که نه افقي؛ که نه A3.
PdfPageFormat pageFor(
  List<String> columns, [
  List<List<String>> rows = const [],
]) {
  final chars = _widest(columns, rows).fold<double>(0, (a, b) => a + b);
  // د ۸.۵ کچې یو توری نږدې ۴.۴ پواینټه؛ هره خانه ۸ پواینټه څنډه.
  final need = chars * 4.4 + columns.length * 8;
  const margins = 28 * PdfPageFormat.mm;
  if (need <= PdfPageFormat.a4.width - margins) return PdfPageFormat.a4;
  if (need <= (PdfPageFormat.a4.height - margins) * 1.1) {
    return PdfPageFormat.a4.landscape;
  }
  return PdfPageFormat.a3.landscape;
}

/// د هرې ستنې تر ټولو اوږد متن (په تورو)، د لږ تر لږه او ډېر تر ډېره
/// کچې تر منځ.
List<double> _widest(
  List<String> columns,
  List<List<String>> rows, {
  int sample = 120,
}) {
  // اوږد سرلیک پر لنډو شمېرو («د اول او دوهم صنف حساب» ← ۳۹) په درېیو
  // کرښو راټولېدی شي — که نه، د شپږو مضامینو لیست به A3 غوښته.
  final out = [
    for (final c in columns)
      math.min(c.length.toDouble(), (c.length / 3).ceilToDouble() + 3),
  ];
  for (final row in rows.take(sample)) {
    for (var c = 0; c < out.length && c < row.length; c++) {
      // اوږد متن راټولېږي، نو ټوله اوږدوالی نه شمېرو — یوازې
      // تر یوې کچې، چې یوه اوږده یادونه ټول جدول ونه ځپي.
      final len = row[c].length.clamp(0, 34).toDouble();
      if (len > out[c]) out[c] = len;
    }
  }
  // د سرلیک هېڅ کلمه باید په منځ کې ماته نه شي («رخص/ت») — ډبل لیک
  // پلن دی او د خانې څنډې هم ځای نیسي.
  return [
    for (final (i, w) in out.indexed)
      math.max(
        w.clamp(4, 34).toDouble(),
        columns[i]
                    .split(' ')
                    .fold<int>(0, (m, x) => math.max(m, x.length))
                    .toDouble() *
                1.25 +
            2.5,
      ),
  ];
}

/// **له ښي لوري جدول** (په انګلیسي کې پخپله کیڼ لور ته پاتې کېږي).
///
/// د `pdf` کتابتون جدول تل لومړۍ ستنه **کیڼ** لوري ته ږدي، حتی که
/// پاڼه RTL وي — نو د پښتو هر لیست به سرچپه چاپېده: «نوم» کیڼ لور ته
/// او «سلنه» ښي ته، پداسې حال کې چې پر پرده برعکس دي. دلته ستنې اړول
/// کېږي؛ هر جدول باید له همدې لارې جوړ شي.
pw.Table pdfRtlTable({
  required Map<int, pw.TableColumnWidth> widths,
  required List<pw.TableRow> rows,
  pw.TableBorder? border,
}) {
  final n = widths.length;
  final rtl = pdfIsRtl;
  return pw.Table(
    border: border,
    columnWidths: {
      for (final e in widths.entries) rtl ? n - 1 - e.key : e.key: e.value,
    },
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    children: [
      for (final r in rows)
        pw.TableRow(
          repeat: r.repeat,
          decoration: r.decoration,
          verticalAlignment: r.verticalAlignment,
          children: rtl ? r.children.reversed.toList() : r.children,
        ),
    ],
  );
}

/// **د ستنو نسبي پلنوالی — له محتوا څخه.**
///
/// هره ستنه هغومره برخه اخلي څومره چې يې اوږد متن غواړي، خو د
/// یوې ټاکلې کچې تر منځ: یوه ستنه هېڅکله دومره نرۍ نه شي چې دوه
/// توري پکې ونه ځایېږي، او هېڅکله دومره پلنه نه شي چې نورې
/// وځپي.
Map<int, pw.TableColumnWidth> autoWidths({
  required List<String> columns,
  required List<List<String>> rows,
  Map<int, double>? weights,
  int sample = 120,
}) {
  final n = columns.length;
  final widest = _widest(columns, rows, sample: sample);
  for (var c = 0; c < n; c++) {
    // د خانې دوه څنډې (۸ پواینټه) شاوخوا دوه توري نیسي — که ونه شمېرل
    // شي، نرۍ ستنې يې بایلي او «25,100» په دوو کرښو کې ماتېږي.
    widest[c] = widest[c] * (weights?[c] ?? 1) + 2;
  }

  final total = widest.fold<double>(0, (a, b) => a + b);
  return {
    for (var c = 0; c < n; c++) c: pw.FractionColumnWidth(widest[c] / total),
  };
}

/// **یو جدول چې تل بشپړ چاپېږي.**
///
/// سرلیک پر هره پاڼه تکرارېږي (`repeat: 1`)، هره خانه راټولېږي،
/// او پلنوالی د پاڼې برخې دي — نو نه پرېږي او نه بهر ځي.
pw.Widget pdfTable({
  required List<String> columns,
  required List<List<String>> rows,
  List<String>? totals,
  Map<int, double>? weights,
  double fontSize = 8.5,
  List<int> numericColumns = const [],
}) {
  final widths = autoWidths(columns: columns, rows: rows, weights: weights);

  pw.Widget cell(
    String text, {
    required bool head,
    required int index,
    bool strong = false,
  }) {
    final numeric = numericColumns.contains(index);
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4.5),
      child: pw.Text(
        text,
        textAlign: numeric ? pw.TextAlign.center : pw.TextAlign.start,
        // **`softWrap` هغه څه دي چې پرېدنه بندوي.**
        softWrap: true,
        style: pw.TextStyle(
          fontSize: head ? fontSize + 0.5 : fontSize,
          fontWeight: (head || strong)
              ? pw.FontWeight.bold
              : pw.FontWeight.normal,
          color: head ? pdfInk : (strong ? pdfInk : pdfInk),
        ),
      ),
    );
  }

  return pdfRtlTable(
    border: pw.TableBorder.symmetric(
      inside: const pw.BorderSide(color: pdfLine, width: 0.4),
      outside: const pw.BorderSide(color: pdfLine, width: 0.6),
    ),
    widths: widths,
    rows: [
      pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: pdfHeadBg),
        children: [
          for (var i = 0; i < columns.length; i++)
            cell(columns[i], head: true, index: i),
        ],
      ),
      for (var r = 0; r < rows.length; r++)
        pw.TableRow(
          decoration: r.isOdd ? const pw.BoxDecoration(color: pdfZebra) : null,
          children: [
            for (var i = 0; i < columns.length; i++)
              cell(i < rows[r].length ? rows[r][i] : '', head: false, index: i),
          ],
        ),
      if (totals != null)
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: pdfHeadBg),
          children: [
            for (var i = 0; i < columns.length; i++)
              cell(
                i < totals.length ? totals[i] : '',
                head: false,
                index: i,
                strong: true,
              ),
          ],
        ),
    ],
  );
}

/// د هرې پاڼې سرلیک — نوم، موضوع او نېټه.
pw.Widget pdfHeader({
  required String schoolName,
  required String title,
  String? subtitle,
}) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
  children: [
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                title,
                style: const pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: pdfInk,
                ),
              ),
              if (subtitle != null) ...[
                pw.SizedBox(height: 3),
                pw.Text(
                  subtitle,
                  style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
                ),
              ],
            ],
          ),
        ),
        pw.Text(
          schoolName,
          style: const pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: pdfMuted,
          ),
        ),
      ],
    ),
    pw.SizedBox(height: 8),
    pw.Container(height: 0.8, color: pdfLine),
    pw.SizedBox(height: 10),
  ],
);

pw.Widget pdfFooter(pw.Context context, String schoolName) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 8),
  child: pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(
        schoolName,
        style: const pw.TextStyle(fontSize: 8, color: pdfMuted),
      ),
      pw.Text(
        tr('مخ {0} له {1}', [
          pdfNum(context.pageNumber),
          pdfNum(context.pagesCount),
        ]),
        style: const pw.TextStyle(fontSize: 8, color: pdfMuted),
      ),
    ],
  ),
);

/// **یو بشپړ سند — سرلیک، محتوا، پښه.**
///
/// حاشیه له ملي‌متره راځي، نه له پکسله: یو چاپګر چې ۱۰ ملي‌متره
/// نه‌چاپېدونکې څنډه لري، په ۱۴ ملي‌متره حاشیه کې هېڅ نه پرېږي.
Future<Uint8List> buildPdfDocument({
  required String schoolName,
  required String title,
  String? subtitle,
  required PdfPageFormat format,
  required List<pw.Widget> Function(pw.Context) body,
}) async {
  final doc = pw.Document(theme: await pdfTheme());
  doc.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(14 * PdfPageFormat.mm),
      textDirection: pdfDirection,
      header: (c) => c.pageNumber == 1
          ? pdfHeader(schoolName: schoolName, title: title, subtitle: subtitle)
          : pw.SizedBox(height: 6),
      footer: (c) => pdfFooter(c, schoolName),
      build: body,
    ),
  );
  return doc.save();
}

/// د ادارې پېژندنه — د رسمي پاڼو د سر لپاره.
class Letterhead {
  final String name;
  final String? address;
  final String? phone;
  final Uint8List? logo;
  const Letterhead({required this.name, this.address, this.phone, this.logo});

  /// د ادارې له ثبت شویو معلوماتو — هر چاپ همدا سر لري.
  static Future<Letterhead> of(AppDatabase db) async {
    final s = await db.select(db.schools).getSingleOrNull();
    return Letterhead(
      name: s?.name ?? '',
      address: s?.address,
      phone: s?.phone,
      logo: readLogo(s?.logoPath),
    );
  }

  /// ورک یا مات لوګو چاپ نه بندوي — پاڼه پرته له لوګو راوځي.
  static Uint8List? readLogo(String? path) {
    if (path == null || path.isEmpty) return null;
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      final bytes = f.readAsBytesSync();
      // یوازې هغه بڼې چې PDF يې پېژني.
      final png = bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final jpg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      return png || jpg ? bytes : null;
    } on Object {
      return null;
    }
  }
}

/// **د پاڼې لوری د ژبې له مخې** — انګلیسي کیڼ لور ته، نورې ښي لور ته.
bool get pdfIsRtl => appLocale.direction == TextDirection.rtl;

pw.TextDirection get pdfDirection =>
    pdfIsRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;

/// د لیکل شوي متن لوری، د تورو له مخې — د استاد انګلیسي پوښتنه په پښتو
/// پاڼه کې هم له کیڼ لوري پیلېږي. بې تورو متن د پاڼې لوری اخلي.
pw.TextDirection pdfTextDirection(Iterable<String> texts) =>
    switch (readsRtl(texts)) {
      null => pdfDirection,
      true => pw.TextDirection.rtl,
      false => pw.TextDirection.ltr,
    };

String pdfNum(Object v) => Numerals.local('$v');
String pdfDays(int n) => appLocale.days(n);

/// د رسمي پاڼې سر: لوګو، نوم، پته — په منځ کې.
pw.Widget pdfLetterhead(
  Letterhead h, {
  PdfColor color = pdfInk,
  double size = 18,
}) => pw.Row(
  mainAxisAlignment: pw.MainAxisAlignment.center,
  children: [
    if (h.logo != null)
      pw.Padding(
        padding: const pw.EdgeInsetsDirectional.only(end: 12),
        child: pw.SizedBox(
          width: size * 2.6,
          height: size * 2.6,
          child: pw.Image(pw.MemoryImage(h.logo!), fit: pw.BoxFit.contain),
        ),
      ),
    pw.Column(
      crossAxisAlignment: h.logo == null
          ? pw.CrossAxisAlignment.center
          : pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          h.name,
          style: pw.TextStyle(
            fontSize: size,
            fontWeight: pw.FontWeight.bold,
            color: color,
          ),
        ),
        if ((h.address ?? '').isNotEmpty || (h.phone ?? '').isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3),
            child: pw.Text(
              [
                if ((h.address ?? '').isNotEmpty) h.address!,
                if ((h.phone ?? '').isNotEmpty) pdfNum(h.phone!),
              ].join('  ·  '),
              style: pw.TextStyle(fontSize: size * 0.5, color: pdfMuted),
            ),
          ),
      ],
    ),
  ],
);

/// د لاسلیک ځای.
pw.Widget pdfSign(String label, {double width = 130}) => pw.SizedBox(
  width: width,
  child: pw.Column(
    children: [
      pw.Container(height: 0.7, color: pdfMuted),
      pw.SizedBox(height: 4),
      pw.Text(
        label,
        textAlign: pw.TextAlign.center,
        style: const pw.TextStyle(fontSize: 9, color: pdfMuted),
      ),
    ],
  ),
);
