import 'dart:math' as math;

import 'card_layout.dart';

/// ═══════════════════════════════════════════════════════════
///  **تلوالې کینډۍ — د هرې ډلې یو مسلکي، دوه مخیز ډیزاین.**
///
///  پخوانۍ شپږ کینډۍ (پورتنۍ کرښه، څنډه، ګرادیانت…) ساده او لومړني
///  وې — یو رنګه پټه او څو کرښې متن. دا نوي ډیزاینونه د نړیوالو
///  مسلکي پېژند کارتونو له جوړښته اخیستل شوي:
///
///   • **عمودي CR80** (۵۴ × ۸۵.۶ ملي‌متره) — د غاړې د لاسبند لپاره،
///     د لاسبند د سوري ځای پر سر.
///   • **منحني او څپه‌یي بڼې** — نه یوازې څلورضلعي پټې.
///   • **ګرد انځور له حلقې سره**، چې سرلیک او بدن سره نښلوي.
///   • **«نښه: ارزښت» جدول** — مسلکي کارتونه معلومات په برابرو
///     ستنو کې ښیي، نه ګډوډ.
///   • **شا مخ** — لوی QR (د حاضرۍ سکین)، «که پیدا مو کړ…»، پته،
///     د صادرېدو او اعتبار نېټې، او د مدیر د لاسلیک ځای.
///
///  هره ډله خپل رنګ او **خپل جوړښت** لري — شاګرد آبي، استاد شین،
///  کارمند بنفش — چې د دروازې ساتونکی له لرې وپېژني څوک دی.
///
///  ټولې شمېرې د کارت په نسبت (۰..۱) دي: ساحې له **ښي** (RTL)، بڼې
///  له **کیڼ**. د متن اندازه د کارت د لوړوالي په نسبت.
/// ═══════════════════════════════════════════════════════════

/// د یوې کینډۍ پېژندنه — نوم، اوریدونکي او ډیزاین.
class BuiltInTemplate {
  final String key;
  final String name;

  /// د بڼې لنډه تشریح — چې کارن پوه شي څه توپیر لري، نه یوازې نوم.
  final String hint;

  /// `student` | `teacher` | `staff`
  final String audience;
  final CardLayout layout;

  /// **هره کینډۍ خپله اندازه لري.** یو عمودي ډیزاین په افقي کارت
  /// کې معنا نه لري — نو اندازه د ډیزاین برخه ده.
  final double widthMm;
  final double heightMm;

  const BuiltInTemplate({
    required this.key,
    required this.name,
    required this.audience,
    required this.layout,
    this.hint = '',
    this.widthMm = cr80HeightMm,
    this.heightMm = cr80WidthMm,
  });

  bool get isPortrait => heightMm > widthMm;
}

/// **د پخوانیو کینډیو نومونه** — چې له ډیټابیسه لرې شي.
const List<String> legacyCardTemplateNames = [
  'پورتنۍ کرښه',
  'څنډه',
  'انځور مخکې',
  'ګرادیانت',
  'ساده',
  'عمودي',
];

/// د هرې ډلې تلواله کینډۍ — **یوه، مسلکي، دوه مخیز.**
List<BuiltInTemplate> builtInCardTemplates(String audience) => [
  switch (audience) {
    'teacher' => BuiltInTemplate(
      key: 'teacher-pro',
      name: 'د استاد کارت',
      hint: 'شین — ګرد انځور له حلقې سره، شا مخ کې لوی QR',
      audience: 'teacher',
      layout: _teacher(),
    ),
    'staff' => BuiltInTemplate(
      key: 'staff-pro',
      name: 'د کارمند کارت',
      hint: 'بنفش — منحني سرلیک، شا مخ کې د کارونې شرطونه',
      audience: 'staff',
      layout: _staff(),
    ),
    _ => BuiltInTemplate(
      key: 'student-pro',
      name: 'د شاګرد کارت',
      hint: 'آبي — منحني سرلیک، ګرد انځور، د معلوماتو جدول',
      audience: 'student',
      layout: _student(),
    ),
  },
];

// ═══════════════════════════════════════════════════════════
//  د بڼو مرستندویان
// ═══════════════════════════════════════════════════════════

/// د عمودي CR80 نسبت (پلنوالی ÷ لوړوالی).
const double _a = cr80HeightMm / cr80WidthMm;

/// د مربع لوړوالی چې پلنوالی يې [w] وي (عمودي کارت).
double _sq(double w) => w * _a;

/// منحني څنډه — له ښي (۱، yEdge) تر کیڼ (۰، yEdge)، منځ کې تر [yMid].
List<double> _curve(double yEdge, double yMid, {int n = 28}) {
  final c = 2 * yMid - yEdge; // د quadratic کنټرول ټکی
  return [
    for (var i = 0; i <= n; i++)
      ...() {
        final t = i / n;
        final x = 1 - t;
        final y =
            (1 - t) * (1 - t) * yEdge + 2 * (1 - t) * t * c + t * t * yEdge;
        return [x, y];
      }(),
  ];
}

/// څپه — له ښي تر کیڼ.
List<double> _wave(
  double y,
  double amp,
  double periods, {
  double phase = 0,
  int n = 60,
}) => [
  for (var i = 0; i <= n; i++) ...[
    1 - i / n,
    y + amp * math.sin(2 * math.pi * periods * (i / n) + phase),
  ],
];

/// د ارې غاښونه — له ښي تر کیڼ.
List<double> _zigzag(double y, double depth, int teeth) => [
  for (var i = 0; i <= teeth * 2; i++) ...[
    1 - i / (teeth * 2),
    i.isEven ? y : y + depth,
  ],
];

/// cubic منحني — له (x0,y0) تر (x3,y3).
List<double> _cubic(
  double x0,
  double y0,
  double x1,
  double y1,
  double x2,
  double y2,
  double x3,
  double y3, {
  int n = 36,
}) => [
  for (var i = 0; i <= n; i++)
    ...() {
      final t = i / n;
      final u = 1 - t;
      return [
        u * u * u * x0 +
            3 * u * u * t * x1 +
            3 * u * t * t * x2 +
            t * t * t * x3,
        u * u * u * y0 +
            3 * u * u * t * y1 +
            3 * u * t * t * y2 +
            t * t * t * y3,
      ];
    }(),
];

/// ګرد کونجه څلورضلعی — [r] د کارت د لوړوالي په نسبت.
List<double> _roundRect(double x, double y, double w, double h, double r) {
  final rx = r / _a; // په پلنوالي کې همغه ملي‌متره
  final out = <double>[];
  void arc(double cx, double cy, double from) {
    for (var i = 0; i <= 6; i++) {
      final t = from + (math.pi / 2) * (i / 6);
      out
        ..add(cx + rx * math.cos(t))
        ..add(cy + r * math.sin(t));
    }
  }

  arc(x + w - rx, y + r, -math.pi / 2); // پاس ښي
  arc(x + w - rx, y + h - r, 0); // ښکته ښي
  arc(x + rx, y + h - r, math.pi / 2); // ښکته کیڼ
  arc(x + rx, y + r, math.pi); // پاس کیڼ
  return out;
}

/// د لاسبند سوری — د کارت پر سر، منځ کې.
CardShape _slot(int color, {double opacity = 1}) => CardShape.poly(
  _roundRect(0.39, 0.024, 0.22, 0.021, 0.0105),
  color: color,
  opacity: opacity,
);

const int _white = 0xFFFFFFFF;
const int _white85 = 0xD9FFFFFF;
const int _white70 = 0xB3FFFFFF;

/// د «نښه: ارزښت» کرښه.
CardField _row(
  CardFieldKind kind,
  String label,
  double y, {
  double x = 0.09,
  double w = 0.82,
  double labelW = 0.32,
  double fs = 0.028,
  int color = 0xFF0F172A,
  int labelColor = 0xFF64748B,
  bool bold = true,
}) => CardField(
  kind: kind,
  label: label,
  labelW: labelW,
  labelColor: labelColor,
  x: x,
  y: y,
  w: w,
  fontScale: fs,
  bold: bold,
  color: color,
);

/// د منځ‌ته متن.
CardField _center(
  CardFieldKind kind,
  double y, {
  double fs = 0.03,
  int color = 0xFF0F172A,
  bool bold = false,
  String? text,
  int? fill,
  int maxLines = 1,
  double x = 0.06,
  double w = 0.88,
}) => CardField(
  kind: kind,
  x: x,
  y: y,
  w: w,
  fontScale: fs,
  bold: bold,
  color: color,
  align: 'center',
  text: text,
  fill: fill,
  maxLines: maxLines,
);

/// نرۍ جلاکوونکې کرښه.
CardField _rule(double y, int color, {double x = 0.09, double w = 0.82}) =>
    CardField(
      kind: CardFieldKind.box,
      x: x,
      y: y,
      w: w,
      h: 0.0016,
      color: color,
    );

// ═══════════════════════════════════════════════════════════
//  ۱ — شاګرد: آبي، منحني سرلیک، ګرد انځور
// ═══════════════════════════════════════════════════════════

const int _sNavy = 0xFF1E3A8A;
const int _sBlue = 0xFF2563EB;
const int _sSky = 0xFF60A5FA;
const int _sInk = 0xFF0F172A;
const int _sMuted = 0xFF64748B;
const int _sLine = 0xFFE2E8F0;

CardLayout _student() {
  // انځور: پلنوالی ۰.۴۰، منځ يې د سرلیک پر منحني څنډه.
  const photoW = 0.40;
  final photoH = _sq(photoW);
  const photoY = 0.248;
  final cy = photoY + photoH / 2;

  return CardLayout(
    background: _white,
    bandHeight: 0,
    bandSide: BandSide.none,
    cornerRadius: 0.035,
    shapes: [
      // سرلیک ته لاندې روښانه څنډه — ژوروالی ورکوي.
      CardShape.poly(
        [0, 0, 1, 0, ..._curve(0.345, 0.428)],
        color: _sSky,
        opacity: 0.55,
      ),
      // سرلیک — منحني بڼه، تیاره آبي ګرادیانت.
      CardShape.poly(
        [0, 0, 1, 0, ..._curve(0.32, 0.403)],
        color: _sNavy,
        color2: _sBlue,
        gx1: 1,
        gy1: 0,
        gx2: 0,
        gy2: 0.4,
      ),
      // پر سرلیک نرمې دایرې — د شالید بافت.
      const CardShape.ellipse(
        x: -0.18,
        y: -0.07,
        w: 0.55,
        h: 0.3,
        color: _white,
        opacity: 0.07,
      ),
      const CardShape.ellipse(
        x: 0.72,
        y: 0.13,
        w: 0.45,
        h: 0.26,
        color: _white,
        opacity: 0.06,
      ),
      _slot(_white, opacity: 0.92),
      // د انځور سپینه حلقه او رنګینه کړۍ.
      CardShape.ellipse(
        x: 0.265,
        y: cy - _sq(0.47) / 2,
        w: 0.47,
        h: _sq(0.47),
        color: _white,
      ),
      CardShape.ellipse(
        x: 0.2775,
        y: cy - _sq(0.445) / 2,
        w: 0.445,
        h: _sq(0.445),
        color: _sBlue,
        color2: _sSky,
        gx1: 1,
        gy1: 0.2,
        gx2: 0,
        gy2: 0.5,
        stroke: 0.005,
      ),
      // ښکتنۍ پټه — کوږه، له ګرادیانت سره.
      const CardShape.poly(
        [0, 0.925, 1, 0.9, 1, 1, 0, 1],
        color: _sNavy,
        color2: _sBlue,
        gx1: 0,
        gy1: 1,
        gx2: 1,
        gy2: 0.9,
      ),
      const CardShape.poly(
        [0, 0.875, 0.2, 0.92, 0.12, 0.922, 0, 0.9],
        color: _sSky,
        opacity: 0.9,
      ),
    ],
    fields: [
      const CardField(
        kind: CardFieldKind.logo,
        x: 0.44,
        y: 0.052,
        w: 0.12,
        h: 0.0757,
        color: _white,
      ),
      _center(
        CardFieldKind.schoolName,
        0.134,
        fs: 0.034,
        color: _white,
        bold: true,
      ),
      _center(
        CardFieldKind.text,
        0.177,
        fs: 0.023,
        color: _white70,
        text: 'د شاګرد پېژند کارت',
      ),
      CardField(
        kind: CardFieldKind.photo,
        x: (1 - photoW) / 2,
        y: photoY,
        w: photoW,
        h: photoH,
        radius: 0.5,
      ),
      _center(
        CardFieldKind.fullName,
        0.517,
        fs: 0.048,
        color: _sInk,
        bold: true,
      ),
      _center(
        CardFieldKind.className,
        0.574,
        fs: 0.028,
        color: _sBlue,
        bold: true,
        fill: 0xFFDBEAFE,
      ),
      _row(CardFieldKind.fatherName, 'د پلار نوم', 0.636),
      _rule(0.674, _sLine),
      _row(CardFieldKind.idNo, 'د داخلې نمبر', 0.683),
      _rule(0.721, _sLine),
      _row(CardFieldKind.phone, 'تلیفون', 0.73),
      _rule(0.768, _sLine),
      _row(CardFieldKind.bloodGroup, 'د وینې ګروپ', 0.777),
      _rule(0.815, _sLine),
      _row(CardFieldKind.year, 'درسي کال', 0.824),
      _center(CardFieldKind.expiry, 0.937, fs: 0.025, color: _white),
    ],
    back: _studentBack(),
  );
}

CardLayout _studentBack() {
  const qrW = 0.56;
  return CardLayout(
    background: _white,
    bandHeight: 0,
    bandSide: BandSide.none,
    cornerRadius: 0.035,
    shapes: [
      CardShape.poly(
        [0, 0, 1, 0, ..._wave(0.515, 0.013, 2.5, phase: 0.6)],
        color: _sSky,
        opacity: 0.5,
      ),
      CardShape.poly(
        [0, 0, 1, 0, ..._wave(0.5, 0.015, 2.5)],
        color: _sNavy,
        color2: _sBlue,
        gx1: 0,
        gy1: 0,
        gx2: 1,
        gy2: 0.5,
      ),
      const CardShape.ellipse(
        x: 0.62,
        y: -0.08,
        w: 0.6,
        h: 0.34,
        color: _white,
        opacity: 0.06,
      ),
      _slot(_white, opacity: 0.92),
      const CardShape.poly(
        [0, 0.958, 1, 0.958, 1, 1, 0, 1],
        color: _sNavy,
        color2: _sBlue,
        gx1: 0,
        gy1: 1,
        gx2: 1,
        gy2: 1,
      ),
    ],
    fields: [
      _center(
        CardFieldKind.schoolName,
        0.062,
        fs: 0.032,
        color: _white,
        bold: true,
      ),
      CardField(
        kind: CardFieldKind.qr,
        x: (1 - qrW) / 2,
        y: 0.098,
        w: qrW,
        h: _sq(qrW),
        color: _sNavy,
        radius: 0.06,
      ),
      _center(
        CardFieldKind.text,
        0.456,
        fs: 0.024,
        color: _white85,
        text: 'د حاضرۍ لپاره دا کوډ سکین کړئ',
      ),
      _center(
        CardFieldKind.text,
        0.553,
        fs: 0.026,
        color: _sMuted,
        maxLines: 2,
        x: 0.08,
        w: 0.84,
        text: 'که دا کارت مو پیدا کړ، مهرباني وکړئ دې پتې ته يې ورسوئ:',
      ),
      _center(
        CardFieldKind.schoolName,
        0.632,
        fs: 0.032,
        color: _sInk,
        bold: true,
      ),
      _center(
        CardFieldKind.address,
        0.676,
        fs: 0.025,
        color: _sMuted,
        maxLines: 2,
        x: 0.08,
        w: 0.84,
      ),
      _row(
        CardFieldKind.schoolPhone,
        'تلیفون',
        0.745,
        x: 0.1,
        w: 0.8,
        labelW: 0.25,
      ),
      _rule(0.79, _sLine, x: 0.08, w: 0.84),
      _row(
        CardFieldKind.issued,
        'صادر شو',
        0.815,
        x: 0.08,
        w: 0.48,
        labelW: 0.2,
        fs: 0.024,
      ),
      _row(
        CardFieldKind.expiry,
        'اعتبار تر',
        0.855,
        x: 0.08,
        w: 0.48,
        labelW: 0.2,
        fs: 0.024,
      ),
      const CardField(
        kind: CardFieldKind.signature,
        x: 0.6,
        y: 0.8,
        w: 0.32,
        fontScale: 0.021,
        color: _sMuted,
        text: 'د مدیر لاسلیک',
      ),
    ],
  );
}

// ═══════════════════════════════════════════════════════════
//  ۲ — استاد: شین، روښانه بدن، ګرد انځور له تیارې حلقې سره
// ═══════════════════════════════════════════════════════════

const int _tDeep = 0xFF1F3D2E;
const int _tMid = 0xFF2F5D45;
const int _tMint = 0xFF86EFAC;
const int _tLime = 0xFF84CC16;
const int _tInk = 0xFF111827;
const int _tMuted = 0xFF6B7280;
const int _tLine = 0xFFE5E7EB;

CardLayout _teacher() {
  const photoW = 0.42;
  final photoH = _sq(photoW);
  const photoY = 0.255;
  final cy = photoY + photoH / 2;

  return CardLayout(
    background: 0xFFF9FAF7,
    bandHeight: 0,
    bandSide: BandSide.none,
    cornerRadius: 0.035,
    shapes: [
      const CardShape.ellipse(
        x: 0.52,
        y: -0.13,
        w: 0.72,
        h: 0.42,
        color: _tMint,
        opacity: 0.22,
      ),
      const CardShape.ellipse(
        x: -0.28,
        y: 0.17,
        w: 0.52,
        h: 0.3,
        color: _tMint,
        opacity: 0.16,
      ),
      _slot(0xFFD9DED6),
      // د انځور تیاره حلقه.
      CardShape.ellipse(
        x: 0.26,
        y: cy - _sq(0.48) / 2,
        w: 0.48,
        h: _sq(0.48),
        color: _tDeep,
        stroke: 0.0065,
      ),
      CardShape.ellipse(
        x: 0.245,
        y: cy - _sq(0.51) / 2,
        w: 0.51,
        h: _sq(0.51),
        color: _tLime,
        opacity: 0.55,
        stroke: 0.002,
      ),
      // ښکتنۍ پټه او د لیمو رنګه کرښه.
      const CardShape.poly([0, 0.928, 1, 0.928, 1, 1, 0, 1], color: _tDeep),
      const CardShape.poly([
        0,
        0.921,
        1,
        0.921,
        1,
        0.928,
        0,
        0.928,
      ], color: _tLime),
    ],
    fields: [
      const CardField(
        kind: CardFieldKind.logo,
        x: 0.44,
        y: 0.055,
        w: 0.12,
        h: 0.0757,
        color: _tDeep,
      ),
      _center(
        CardFieldKind.schoolName,
        0.137,
        fs: 0.034,
        color: _tDeep,
        bold: true,
      ),
      _center(
        CardFieldKind.text,
        0.18,
        fs: 0.022,
        color: _tMuted,
        text: 'د استاد پېژند کارت',
      ),
      CardField(
        kind: CardFieldKind.photo,
        x: (1 - photoW) / 2,
        y: photoY,
        w: photoW,
        h: photoH,
        radius: 0.5,
        borderColor: _white,
        borderWidth: 0.005,
      ),
      _center(
        CardFieldKind.fullName,
        0.562,
        fs: 0.048,
        color: _tInk,
        bold: true,
      ),
      _center(
        CardFieldKind.jobTitle,
        0.617,
        fs: 0.028,
        color: _tMid,
        bold: true,
      ),
      _row(
        CardFieldKind.idNo,
        'نمبر',
        0.675,
        labelColor: _tMuted,
        color: _tInk,
      ),
      _rule(0.713, _tLine),
      _row(
        CardFieldKind.phone,
        'تلیفون',
        0.722,
        labelColor: _tMuted,
        color: _tInk,
      ),
      _rule(0.76, _tLine),
      _row(
        CardFieldKind.year,
        'درسي کال',
        0.769,
        labelColor: _tMuted,
        color: _tInk,
      ),
      _rule(0.807, _tLine),
      _row(
        CardFieldKind.expiry,
        'اعتبار تر',
        0.816,
        labelColor: _tMuted,
        color: _tInk,
      ),
      _center(CardFieldKind.schoolPhone, 0.947, fs: 0.024, color: _white85),
    ],
    back: _teacherBack(),
  );
}

CardLayout _teacherBack() {
  const qrW = 0.58;
  return CardLayout(
    background: 0xFFF9FAF7,
    bandHeight: 0,
    bandSide: BandSide.none,
    cornerRadius: 0.035,
    shapes: [
      CardShape.poly(
        [0, 0, 1, 0, ..._zigzag(0.5, 0.024, 9)],
        color: _tDeep,
        color2: _tMid,
        gx1: 0.5,
        gy1: 0,
        gx2: 0.5,
        gy2: 0.52,
      ),
      const CardShape.ellipse(
        x: -0.2,
        y: 0.3,
        w: 0.5,
        h: 0.28,
        color: _white,
        opacity: 0.05,
      ),
      _slot(_white, opacity: 0.9),
      const CardShape.poly([0, 0.975, 1, 0.975, 1, 1, 0, 1], color: _tLime),
    ],
    fields: [
      CardField(
        kind: CardFieldKind.qr,
        x: (1 - qrW) / 2,
        y: 0.085,
        w: qrW,
        h: _sq(qrW),
        color: _tDeep,
        radius: 0.05,
      ),
      _center(
        CardFieldKind.text,
        0.455,
        fs: 0.023,
        color: _white85,
        text: 'د حاضرۍ لپاره سکین کړئ',
      ),
      const CardField(
        kind: CardFieldKind.text,
        x: 0.1,
        y: 0.575,
        w: 0.8,
        fontScale: 0.026,
        color: _tInk,
        maxLines: 2,
        text: 'که دا کارت مو پیدا کړ، مهرباني وکړئ دې پتې ته يې ورسوئ:',
      ),
      const CardField(
        kind: CardFieldKind.schoolName,
        x: 0.1,
        y: 0.65,
        w: 0.8,
        fontScale: 0.03,
        bold: true,
        color: _tDeep,
      ),
      const CardField(
        kind: CardFieldKind.address,
        x: 0.1,
        y: 0.69,
        w: 0.8,
        fontScale: 0.025,
        color: _tMuted,
        maxLines: 2,
      ),
      const CardField(
        kind: CardFieldKind.schoolPhone,
        x: 0.1,
        y: 0.757,
        w: 0.8,
        fontScale: 0.027,
        bold: true,
        color: _tInk,
      ),
      _row(
        CardFieldKind.issued,
        'صادر شو',
        0.84,
        x: 0.1,
        w: 0.46,
        labelW: 0.19,
        fs: 0.022,
        labelColor: _tMuted,
        color: _tInk,
      ),
      _row(
        CardFieldKind.expiry,
        'اعتبار تر',
        0.876,
        x: 0.1,
        w: 0.46,
        labelW: 0.19,
        fs: 0.022,
        labelColor: _tMuted,
        color: _tInk,
      ),
      const CardField(
        kind: CardFieldKind.signature,
        x: 0.6,
        y: 0.825,
        w: 0.3,
        fontScale: 0.02,
        color: _tMuted,
        text: 'د مدیر لاسلیک',
      ),
    ],
  );
}

// ═══════════════════════════════════════════════════════════
//  ۳ — کارمند: بنفش، S-منحني سرلیک، څلورضلعي انځور
// ═══════════════════════════════════════════════════════════

const int _pDeep = 0xFF2E1065;
const int _pViolet = 0xFF5B21B6;
const int _pLav = 0xFFA78BFA;
const int _pSoft = 0xFFEDE9FE;
const int _pInk = 0xFF1E1B2E;
const int _pMuted = 0xFF6B7280;

CardLayout _staff() {
  return CardLayout(
    background: _white,
    bandHeight: 0,
    bandSide: BandSide.none,
    cornerRadius: 0.035,
    shapes: [
      // د سرلیک لاندې روښانه څپه.
      CardShape.poly(
        [0, 0, 1, 0, ..._cubic(1, 0.64, 0.62, 0.69, 0.38, 0.5, 0, 0.555)],
        color: _pLav,
        opacity: 0.45,
      ),
      // سرلیک — S-منحني، تیاره بنفش ګرادیانت.
      CardShape.poly(
        [0, 0, 1, 0, ..._cubic(1, 0.615, 0.62, 0.665, 0.38, 0.475, 0, 0.53)],
        color: _pDeep,
        color2: _pViolet,
        gx1: 0,
        gy1: 0,
        gx2: 1,
        gy2: 0.6,
      ),
      const CardShape.ellipse(
        x: -0.25,
        y: 0.3,
        w: 0.6,
        h: 0.34,
        color: _white,
        opacity: 0.05,
      ),
      _slot(_white, opacity: 0.92),
      // د نمبر تر څنګ غشی‌ډوله نښه.
      const CardShape.poly([
        0.8,
        0.645,
        0.94,
        0.645,
        0.94,
        0.735,
      ], color: _pViolet),
      const CardShape.poly([
        0.86,
        0.645,
        0.94,
        0.645,
        0.94,
        0.695,
      ], color: _pLav),
      const CardShape.poly([0, 0.978, 1, 0.978, 1, 1, 0, 1], color: _pViolet),
    ],
    fields: [
      const CardField(
        kind: CardFieldKind.schoolName,
        x: 0.07,
        y: 0.072,
        w: 0.46,
        fontScale: 0.025,
        color: _white85,
      ),
      const CardField(
        kind: CardFieldKind.box,
        x: 0.07,
        y: 0.108,
        w: 0.4,
        h: 0.0018,
        color: 0x66FFFFFF,
      ),
      const CardField(
        kind: CardFieldKind.fullName,
        x: 0.07,
        y: 0.185,
        w: 0.45,
        fontScale: 0.046,
        bold: true,
        color: _white,
        maxLines: 2,
      ),
      const CardField(
        kind: CardFieldKind.jobTitle,
        x: 0.07,
        y: 0.335,
        w: 0.45,
        fontScale: 0.025,
        bold: true,
        color: _white,
        fill: 0x40FFFFFF,
      ),
      CardField(
        kind: CardFieldKind.photo,
        x: 0.55,
        y: 0.13,
        w: 0.39,
        h: _sq(0.39) * 1.28,
        radius: 0.14,
        borderColor: _white,
        borderWidth: 0.005,
      ),
      const CardField(
        kind: CardFieldKind.text,
        x: 0.18,
        y: 0.645,
        w: 0.6,
        fontScale: 0.023,
        color: _pMuted,
        text: 'د کارکوونکي نمبر',
      ),
      const CardField(
        kind: CardFieldKind.idNo,
        x: 0.18,
        y: 0.673,
        w: 0.6,
        fontScale: 0.05,
        bold: true,
        color: _pViolet,
      ),
      const CardField(
        kind: CardFieldKind.text,
        x: 0.08,
        y: 0.765,
        w: 0.5,
        fontScale: 0.022,
        color: _pMuted,
        text: 'تلیفون',
      ),
      const CardField(
        kind: CardFieldKind.phone,
        x: 0.08,
        y: 0.79,
        w: 0.5,
        fontScale: 0.027,
        bold: true,
        color: _pInk,
      ),
      const CardField(
        kind: CardFieldKind.text,
        x: 0.08,
        y: 0.84,
        w: 0.5,
        fontScale: 0.022,
        color: _pMuted,
        text: 'د اعتبار موده',
      ),
      const CardField(
        kind: CardFieldKind.expiry,
        x: 0.08,
        y: 0.865,
        w: 0.5,
        fontScale: 0.025,
        bold: true,
        color: _pInk,
      ),
      CardField(
        kind: CardFieldKind.qr,
        x: 0.63,
        y: 0.77,
        w: 0.29,
        h: _sq(0.29),
        color: _pDeep,
        radius: 0.1,
      ),
    ],
    back: _staffBack(),
  );
}

CardLayout _staffBack() {
  const terms = [
    'دا کارت شخصي دی او بل چا ته نه ورکول کېږي.',
    'د ښوونځي په حدودو کې دې تل له ځان سره وي او د غوښتنې پر مهال وښودل شي.',
    'د کارت ورکېدل سمدستي ادارې ته خبر کړئ.',
    'په کارت کې هر ډول لاسوهنه يې باطلوي.',
  ];
  const top = 0.285;
  const step = 0.075;

  return CardLayout(
    background: _pDeep,
    bandHeight: 0,
    bandSide: BandSide.none,
    cornerRadius: 0.035,
    shapes: [
      const CardShape.poly(
        [0, 0, 1, 0, 1, 1, 0, 1],
        color: _pDeep,
        color2: _pViolet,
        gx1: 1,
        gy1: 0,
        gx2: 0,
        gy2: 1,
      ),
      CardShape.poly(
        [..._wave(0.72, 0.022, 1.3, phase: 0.4), 0, 1, 1, 1],
        color: _pLav,
        opacity: 0.18,
      ),
      CardShape.poly(
        [..._wave(0.77, 0.02, 1.1, phase: 2.2), 0, 1, 1, 1],
        color: _pLav,
        opacity: 0.16,
      ),
      _slot(_white, opacity: 0.9),
    ],
    fields: [
      const CardField(
        kind: CardFieldKind.schoolName,
        x: 0.08,
        y: 0.072,
        w: 0.84,
        fontScale: 0.025,
        color: _white85,
      ),
      const CardField(
        kind: CardFieldKind.box,
        x: 0.08,
        y: 0.108,
        w: 0.84,
        h: 0.0018,
        color: 0x55FFFFFF,
      ),
      const CardField(
        kind: CardFieldKind.text,
        x: 0.08,
        y: 0.14,
        w: 0.84,
        fontScale: 0.052,
        bold: true,
        color: _white,
        maxLines: 2,
        text: 'د کارت د کارونې شرطونه',
      ),
      for (var i = 0; i < terms.length; i++) ...[
        CardField(
          kind: CardFieldKind.box,
          x: 0.08,
          y: top + i * step + 0.009,
          w: 0.022,
          h: _sq(0.022),
          color: _pSoft,
          radius: 0.5,
        ),
        CardField(
          kind: CardFieldKind.text,
          x: 0.125,
          y: top + i * step,
          w: 0.795,
          fontScale: 0.025,
          color: _white85,
          maxLines: 2,
          text: terms[i],
        ),
      ],
      const CardField(
        kind: CardFieldKind.text,
        x: 0.08,
        y: 0.595,
        w: 0.84,
        fontScale: 0.024,
        color: _white70,
        maxLines: 2,
        text: 'که دا کارت مو پیدا کړ، مهرباني وکړئ لاندې پتې ته يې ورسوئ.',
      ),
      const CardField(
        kind: CardFieldKind.signature,
        x: 0.56,
        y: 0.655,
        w: 0.36,
        fontScale: 0.02,
        color: _white70,
        text: 'د مدیر لاسلیک',
      ),
      const CardField(
        kind: CardFieldKind.text,
        x: 0.08,
        y: 0.79,
        w: 0.4,
        fontScale: 0.026,
        bold: true,
        color: _white,
        text: 'پته',
      ),
      const CardField(
        kind: CardFieldKind.address,
        x: 0.08,
        y: 0.822,
        w: 0.4,
        fontScale: 0.022,
        color: _white85,
        maxLines: 3,
      ),
      const CardField(
        kind: CardFieldKind.text,
        x: 0.54,
        y: 0.79,
        w: 0.38,
        fontScale: 0.026,
        bold: true,
        color: _white,
        text: 'اړیکه',
      ),
      const CardField(
        kind: CardFieldKind.schoolPhone,
        x: 0.54,
        y: 0.822,
        w: 0.38,
        fontScale: 0.023,
        color: _white85,
      ),
      _row(
        CardFieldKind.issued,
        'صادر شو',
        0.86,
        x: 0.54,
        w: 0.38,
        labelW: 0.17,
        fs: 0.021,
        color: _white85,
        labelColor: _white70,
        bold: false,
      ),
      _row(
        CardFieldKind.expiry,
        'اعتبار',
        0.892,
        x: 0.54,
        w: 0.38,
        labelW: 0.17,
        fs: 0.021,
        color: _white85,
        labelColor: _white70,
        bold: false,
      ),
    ],
  );
}
