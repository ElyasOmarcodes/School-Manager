import 'dart:typed_data';

import 'package:printing/printing.dart';

import '../../core/l10n/strings.dart' show AppLocale;
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../data/repositories/report_repository.dart';

/// یو رپوټ چاپوي.
///
/// **افقي پاڼه ولې؟** ځکه چې د حاضرۍ رپوټ اته ستنې لري. په عمودي
/// A4 کې به ستنې دومره نرۍ وې چې نومونه پرې شي — او یو رپوټ چې
/// نومونه يې نه لوستل کېږي بې‌ګټې دی.
Future<void> printReport({
  required ReportTable table,
  required String schoolName,
}) async {
  final bytes = await buildReportPdf(table: table, schoolName: schoolName);
  await Printing.layoutPdf(onLayout: (_) async => bytes);
}

Future<Uint8List> buildReportPdf({
  required ReportTable table,
  required String schoolName,
}) async {
  // **د ګډ PDF بنسټ له لارې** — نو هر صادرات یو شان ښکاري او هېڅ
  // ستنه له پاڼې بهر نه پاتې کېږي: پلنوالی د پاڼې برخې دي، نه
  // ثابت پکسلونه، او هره خانه راټولېږي.
  //
  // **شمېرې ختیځې — لکه په پرده کې.** ډیټا لاتیني ده (د لټون او CSV
  // لپاره)، خو چاپ ښودنه ده: «۱۴۰۵/۰۲/۳۱»، نه «1405/02/31».
  String e(String v) => Numerals.toEastern(v).replaceAll('%', '٪');
  // پیسې د زرګونو په بېلوونکي — «۲۵,۱۰۰»، لکه پر پرده.
  List<String> show(List<String> r) => [
    for (final (i, v) in r.indexed)
      table.money.contains(i) && int.tryParse(v) != null
          ? AppLocale.ps.grouped(int.parse(v))
          : e(v),
  ];
  // لومړۍ ستنه معمولاً نوم دی — ورته لږ ډېر ځای. خو که شمېره وي (مقام،
  // د حاضرۍ نمبر)، لږ ځای او منځ ته.
  final named = table.rows.any(
    (r) => r.isNotEmpty && r.first.length > 6,
  );
  return buildPdfDocument(
    schoolName: schoolName,
    title: table.title,
    subtitle: e(table.subtitle),
    format: pageFor(table.columns, table.rows),
    body: (c) => [
      pdfTable(
        columns: table.columns,
        rows: [
          for (final r in table.rows) show(r),
        ],
        totals: table.totals.isEmpty
            ? null
            : show(table.totals),
        weights: named ? const {0: 1.6} : null,
        numericColumns: [
          for (var i = named ? 1 : 0; i < table.columns.length; i++) i,
        ],
      ),
    ],
  );
}
