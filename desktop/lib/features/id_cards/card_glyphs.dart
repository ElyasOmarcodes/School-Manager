import 'package:flutter/material.dart';
import 'package:path_parsing/path_parsing.dart';

/// ═══════════════════════════════════════════════════════════
///  **د کارت نښې او بڼې — د SVG لیکې، د پردې او چاپ لپاره یو شان.**
///
///  چاپ (PDF) د Flutter نښې (Icon) نه پېژني، نو هره نښه دلته د SVG د
///  کرښې په توګه لیکل شوې: پرده يې په `Path` اړوي ([svgPath]) او چاپ يې
///  مستقیم رسموي — دواړه له همدې یوې سرچینې.
///
///  نښې د Material Symbols (Apache-2.0) له ۲۴×۲۴ جال څخه دي.
/// ═══════════════════════════════════════════════════════════
const Map<String, ({String label, String path})> cardIcons = {
  'person': (
    label: 'کس',
    path:
        'M12 12c2.21 0 4-1.79 4-4s-1.79-4-4-4-4 1.79-4 4 1.79 4 4 4zm0 2c-2.67 0-8 1.34-8 4v2h16v-2c0-2.66-5.33-4-8-4z',
  ),
  'tag': (
    label: 'نمبر',
    path:
        'M20 10V8h-4V4h-2v4h-4V4H8v4H4v2h4v4H4v2h4v4h2v-4h4v4h2v-4h4v-2h-4v-4h4zm-6 4h-4v-4h4v4z',
  ),
  'phone': (
    label: 'تلیفون',
    path:
        'M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z',
  ),
  'drop': (
    label: 'وینه',
    path:
        'M12 2c-5.33 4.55-8 8.48-8 11.8 0 4.98 3.8 8.2 8 8.2s8-3.22 8-8.2c0-3.32-2.67-7.25-8-11.8z',
  ),
  'calendar': (
    label: 'نېټه',
    path:
        'M19 4h-1V2h-2v2H8V2H6v2H5c-1.11 0-1.99.9-1.99 2L3 20c0 1.1.89 2 2 2h14c1.1 0 2-.9 2-2V6c0-1.1-.9-2-2-2zm0 16H5V10h14v10z',
  ),
  'place': (
    label: 'پته',
    path:
        'M12 2C8.13 2 5 5.13 5 9c0 5.25 7 13 7 13s7-7.75 7-13c0-3.87-3.13-7-7-7zm0 9.5c-1.38 0-2.5-1.12-2.5-2.5s1.12-2.5 2.5-2.5 2.5 1.12 2.5 2.5-1.12 2.5-2.5 2.5z',
  ),
  'school': (
    label: 'ټولګی',
    path:
        'M5 13.18v4L12 21l7-3.82v-4L12 17l-7-3.82zM12 3L1 9l11 6 9-4.91V17h2V9L12 3z',
  ),
  'work': (
    label: 'دنده',
    path:
        'M20 6h-4V4c0-1.11-.89-2-2-2h-4c-1.11 0-2 .89-2 2v2H4c-1.11 0-1.99.89-1.99 2L2 19c0 1.11.89 2 2 2h16c1.11 0 2-.89 2-2V8c0-1.11-.89-2-2-2zm-6 0h-4V4h4v2z',
  ),
  'book': (
    label: 'کتاب',
    path:
        'M18 2H6c-1.1 0-2 .9-2 2v16c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V4c0-1.1-.9-2-2-2zM6 4h5v8l-2.5-1.5L6 12V4z',
  ),
};

/// د انځور د ځای سېلویټ — کله چې کس انځور نه لري. ۱۰۰×۱۰۰ جال.
const String cardSilhouette =
    'M50 16C38.4 16 30 25 30 37C30 49 38.6 60 50 60C61.4 60 70 49 70 37'
    'C70 25 61.6 16 50 16Z'
    'M50 65C28 65 10 78 6 100L94 100C90 78 72 65 50 65Z';

/// **محرابي بڼه** (۰..۱ × ۰..۱) — د چهارباغ د محراب څلور‌مرکزي کمان.
///
/// [aspect] د ارتفاع او پلنوالي نسبت دی، چې ښکتني ګرد کونجونه په هره
/// کچه ګرد پاتې شي.
String archSvg(double w, double h) {
  final s = w * 0.52; // د کمان د پیل لوړوالی
  final r = w * 0.09;
  String n(double v) => v.toStringAsFixed(3);
  return 'M${n(0)} ${n(s)}'
      'C${n(0)} ${n(s * 0.50)} ${n(w * 0.20)} ${n(s * 0.30)} ${n(w / 2)} 0'
      'C${n(w * 0.80)} ${n(s * 0.30)} ${n(w)} ${n(s * 0.50)} ${n(w)} ${n(s)}'
      'L${n(w)} ${n(h - r)}'
      'C${n(w)} ${n(h - r * 0.45)} ${n(w - r * 0.45)} ${n(h)} ${n(w - r)} ${n(h)}'
      'L${n(r)} ${n(h)}'
      'C${n(r * 0.45)} ${n(h)} 0 ${n(h - r * 0.45)} 0 ${n(h - r)}Z';
}

Path archPath(Rect r) => svgPath(archSvg(r.width, r.height)).shift(r.topLeft);

final _paths = <String, Path>{};

Path svgPath(String d) => _paths[d] ??= () {
  final proxy = _PathProxy();
  writeSvgPathDataToPath(d, proxy);
  return proxy.path;
}();

class _PathProxy extends PathProxy {
  final Path path = Path();

  @override
  void close() => path.close();

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}
