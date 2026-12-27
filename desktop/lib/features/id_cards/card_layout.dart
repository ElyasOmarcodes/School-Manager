import 'dart:convert';

import 'package:flutter/material.dart';
import '../../core/l10n/tr.dart';

export 'card_art.dart' show CardPalette, cardPalettes, paletteOf;
export 'card_templates.dart';

/// **د کارت یوه برخه** — یوه ساحه، یو انځور، یا یو ثابت متن.
///
/// **ولې یو ثابت لیست، نه یو آزاد جوړښت؟** ځکه چې هره برخه باید د
/// یوه ریښتیني ارزښت سره تړلې وي — نوم، نمبر، QR. یو بشپړ آزاد
/// ډیزاینر به یوازې انځورونه جوړول، نه کارتونه. نو ډولونه پېژندل
/// شوي دي، خو **ځای، اندازه، رنګ او ښکارېدل يې ټول آزاد دي**.
enum CardFieldKind {
  schoolName,
  logo,
  photo,
  fullName,
  fatherName,
  idNo,
  className,
  jobTitle,
  year,
  expiry,
  phone,
  qr,
  text,
  box,
  // ── د نوي ډیزاینونو ساحې (د JSON د زړو کینډیو لپاره وروسته زیاتې شوې) ──
  address,
  schoolPhone,
  issued,
  birthDate,
  bloodGroup,
  signature;

  String get label => switch (this) {
    CardFieldKind.schoolName => tr('د ښوونځي نوم'),
    CardFieldKind.logo => tr('لوګو'),
    CardFieldKind.photo => tr('انځور'),
    CardFieldKind.fullName => tr('بشپړ نوم'),
    CardFieldKind.fatherName => tr('د پلار نوم'),
    CardFieldKind.idNo => tr('نمبر'),
    CardFieldKind.className => tr('ټولګی'),
    CardFieldKind.jobTitle => tr('دنده'),
    CardFieldKind.year => tr('درسي کال'),
    CardFieldKind.expiry => tr('د پای نېټه'),
    CardFieldKind.phone => tr('تلیفون'),
    CardFieldKind.qr => tr('QR کوډ'),
    CardFieldKind.text => tr('ثابت متن'),
    CardFieldKind.box => tr('رنګه څلورضلعی'),
    CardFieldKind.address => tr('د ښوونځي پته'),
    CardFieldKind.schoolPhone => tr('د ښوونځي تلیفون'),
    CardFieldKind.issued => tr('د صادرېدو نېټه'),
    CardFieldKind.birthDate => tr('د زېږېدو نېټه'),
    CardFieldKind.bloodGroup => tr('د وینې ګروپ'),
    CardFieldKind.signature => tr('لاسلیک'),
  };

  IconData get icon => switch (this) {
    CardFieldKind.schoolName => Icons.account_balance_rounded,
    CardFieldKind.logo => Icons.image_rounded,
    CardFieldKind.photo => Icons.person_rounded,
    CardFieldKind.fullName => Icons.badge_rounded,
    CardFieldKind.fatherName => Icons.family_restroom_rounded,
    CardFieldKind.idNo => Icons.tag_rounded,
    CardFieldKind.className => Icons.meeting_room_rounded,
    CardFieldKind.jobTitle => Icons.work_rounded,
    CardFieldKind.year => Icons.calendar_today_rounded,
    CardFieldKind.expiry => Icons.event_busy_rounded,
    CardFieldKind.phone => Icons.phone_rounded,
    CardFieldKind.qr => Icons.qr_code_2_rounded,
    CardFieldKind.text => Icons.title_rounded,
    CardFieldKind.box => Icons.rectangle_rounded,
    CardFieldKind.address => Icons.location_on_rounded,
    CardFieldKind.schoolPhone => Icons.call_rounded,
    CardFieldKind.issued => Icons.event_available_rounded,
    CardFieldKind.birthDate => Icons.cake_rounded,
    CardFieldKind.bloodGroup => Icons.bloodtype_rounded,
    CardFieldKind.signature => Icons.draw_rounded,
  };

  /// انځور، QR او څلورضلعی اندازه لري؛ متن يې له فونټه اخلي.
  bool get isBox =>
      this == CardFieldKind.photo ||
      this == CardFieldKind.qr ||
      this == CardFieldKind.logo ||
      this == CardFieldKind.box;
}

/// یوه برخه پر کارت — ځای يې د کارت په سلنه کې دی، نه په پکسلونو.
///
/// **ولې سلنه؟** ځکه چې هماغه ډیزاین باید په پرده کې (۳۴۰px)، په
/// چاپ کې (۸۵.۶mm) او په یوه لوی مخکتنه کې یو شان ښکاره شي. که
/// پکسلونه ساتل کېدل، هر اندازه به يې بېل جوړښت غوښت.
class CardField {
  final CardFieldKind kind;

  /// ۰..۱ — د کارت له ښي پیله (RTL).
  final double x;
  final double y;

  /// **پلنوالی — او `0` یعنې «نه دی ټاکل شوی».**
  ///
  /// د متن لپاره «نه دی ټاکل شوی» یعنې تر کیڼې څنډې پورې غځېږي؛
  /// یو ټاکلی ارزښت يې بندوي، چې اوږد نوم د QR پر سر رانه شي.
  /// د بکس لپاره «نه دی ټاکل شوی» یوه معقوله تلواله اخلي — یو
  /// نالیدونکی بکس له یوه غلط بکسه بدتر دی.
  final double w;
  final double h;

  /// د متن اندازه، **د کارت د لوړوالي په سلنه کې**.
  final double fontScale;
  final bool bold;
  final int color;
  final String align;
  final String? text;
  final bool visible;

  /// **د کونج ګردوالی** — د بکس د لنډې غاړې په نسبت (۰..۰.۵).
  /// `0.5` یعنې بشپړه دایره (د انځور ګرد چوکاټ). منفي = تلواله.
  final double radius;

  /// د بکس څنډه — رنګ او پنډوالی (د کارت د لوړوالي په نسبت).
  final int? borderColor;
  final double borderWidth;

  /// **یوه «نښه: ارزښت» کرښه.** که ورکړل شي، ښي خوا ته نښه (لکه
  /// «تلیفون») او ورپسې ارزښت راځي — لکه د مسلکي کارتونو د معلوماتو
  /// جدول. [labelW] د نښې برخه ده، د کارت د پلنوالي په نسبت.
  final String? label;
  final double labelW;
  final int labelColor;

  /// د متن شاته رنګه «ګولۍ» (pill) — لکه د ټولګي یا دندې نښه.
  final int? fill;

  /// څو کرښې — د پتې او شرطونو لپاره.
  final int maxLines;

  /// د ګولۍ دویم رنګ — ګرادیانت.
  final int? fill2;

  /// **د معلوماتو خانه:** نښه (icon) په نرم مربع کې، ورسره وړه نښه (label)
  /// او لاندې يې ارزښت. نوم يې د [cardIcons] له لیسته دی.
  final String? icon;
  final int iconColor;
  final int iconFill;

  /// د انځور بڼه: `arch` (محراب) | تش = د [radius] له مخې.
  final String? shape;

  /// `naskh` = نسخ لیک؛ تش = Vazirmatn.
  final String? font;

  /// **متن هېڅکله نه پرې کېږي.** که [h] ورکړل شي، متن په خپله خانه کې
  /// عمودي منځ ته راځي، او که اوږد وي، لږ کوچنی کېږي — اوږد نومونه
  /// («عبدالرحمن سلیمان‌خېل») بشپړ ښکاري.
  bool get fits => !kind.isBox && h > 0 && kind != CardFieldKind.signature;

  const CardField({
    required this.kind,
    required this.x,
    required this.y,
    this.w = 0,
    this.h = 0,
    this.fontScale = 0.075,
    this.bold = false,
    this.color = 0xFF1B1F2A,
    this.align = 'start',
    this.text,
    this.visible = true,
    this.radius = -1,
    this.borderColor,
    this.borderWidth = 0,
    this.label,
    this.labelW = 0.3,
    this.labelColor = 0xFF667085,
    this.fill,
    this.maxLines = 1,
    this.fill2,
    this.icon,
    this.iconColor = 0xFF1440B8,
    this.iconFill = 0xFFEAF1FF,
    this.shape,
    this.font,
  });

  CardField copyWith({
    double? x,
    double? y,
    double? w,
    double? h,
    double? fontScale,
    bool? bold,
    int? color,
    String? align,
    String? text,
    bool? visible,
    double? radius,
    int? borderColor,
    double? borderWidth,
    String? label,
    double? labelW,
    int? labelColor,
    int? fill,
    int? maxLines,
    int? fill2,
    int? iconColor,
    int? iconFill,
  }) => CardField(
    kind: kind,
    fill2: fill2 ?? this.fill2,
    icon: icon,
    iconColor: iconColor ?? this.iconColor,
    iconFill: iconFill ?? this.iconFill,
    shape: shape,
    font: font,
    radius: radius ?? this.radius,
    borderColor: borderColor ?? this.borderColor,
    borderWidth: borderWidth ?? this.borderWidth,
    label: label ?? this.label,
    labelW: labelW ?? this.labelW,
    labelColor: labelColor ?? this.labelColor,
    fill: fill ?? this.fill,
    maxLines: maxLines ?? this.maxLines,
    x: x ?? this.x,
    y: y ?? this.y,
    w: w ?? this.w,
    h: h ?? this.h,
    fontScale: fontScale ?? this.fontScale,
    bold: bold ?? this.bold,
    color: color ?? this.color,
    align: align ?? this.align,
    text: text ?? this.text,
    visible: visible ?? this.visible,
  );

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'x': x,
    'y': y,
    'w': w,
    'h': h,
    'fs': fontScale,
    'b': bold,
    'c': color,
    'a': align,
    if (text != null) 't': text,
    'v': visible,
    if (radius >= 0) 'r': radius,
    if (borderColor != null) 'bc': borderColor,
    if (borderWidth > 0) 'bw': borderWidth,
    if (label != null) 'l': label,
    if (label != null) 'lw': labelW,
    if (label != null) 'lc': labelColor,
    if (fill != null) 'fill': fill,
    if (maxLines != 1) 'ml': maxLines,
    if (fill2 != null) 'fill2': fill2,
    if (icon != null) ...{'i': icon, 'ic': iconColor, 'if': iconFill},
    if (shape != null) 'sh': shape,
    if (font != null) 'fn': font,
  };

  static CardField fromJson(Map<String, Object?> j) => CardField(
    kind: CardFieldKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => CardFieldKind.text,
    ),
    x: (j['x'] as num?)?.toDouble() ?? 0,
    y: (j['y'] as num?)?.toDouble() ?? 0,
    w: (j['w'] as num?)?.toDouble() ?? 0,
    h: (j['h'] as num?)?.toDouble() ?? 0,
    fontScale: (j['fs'] as num?)?.toDouble() ?? 0.075,
    bold: j['b'] as bool? ?? false,
    color: (j['c'] as num?)?.toInt() ?? 0xFF1B1F2A,
    align: j['a'] as String? ?? 'start',
    text: j['t'] as String?,
    visible: j['v'] as bool? ?? true,
    radius: (j['r'] as num?)?.toDouble() ?? -1,
    borderColor: (j['bc'] as num?)?.toInt(),
    borderWidth: (j['bw'] as num?)?.toDouble() ?? 0,
    label: j['l'] as String?,
    labelW: (j['lw'] as num?)?.toDouble() ?? 0.3,
    labelColor: (j['lc'] as num?)?.toInt() ?? 0xFF667085,
    fill: (j['fill'] as num?)?.toInt(),
    maxLines: (j['ml'] as num?)?.toInt() ?? 1,
    fill2: (j['fill2'] as num?)?.toInt(),
    icon: j['i'] as String?,
    iconColor: (j['ic'] as num?)?.toInt() ?? 0xFF1440B8,
    iconFill: (j['if'] as num?)?.toInt() ?? 0xFFEAF1FF,
    shape: j['sh'] as String?,
    font: j['fn'] as String?,
  );
}

/// **یوه ښکلا‌یي بڼه — څپه، منحني سرلیک، دایره، کونج‌پټه.**
///
/// **ولې یو جلا ډول، نه یوه ساحه؟** ځکه چې بڼې هېڅ ارزښت نه لري —
/// نه نوم، نه نمبر. دوی د کارت «جوړښت» دي: هغه منحني سرلیک چې یو
/// کارت له ساده څلورضلعي څخه مسلکي کوي. ساحې د دوی پر سر راځي.
///
/// **همغږي:** پرده يې په `CustomPainter` او چاپ يې په SVG رسموي —
/// دواړه له همدې یوې شمېرو، نو مخکتنه او چاپ یو شان دي.
///
/// همغږۍ (coordinates) له **کیڼې پورتنۍ** څنډې دي (۰..۱) — بڼې
/// متن نه لري، نو د RTL اړونې ته اړتیا نه لري.
class CardShape {
  /// `poly` | `ellipse`
  final String kind;

  /// د `poly` ټکي — x1, y1, x2, y2, … (د کارت په نسبت).
  final List<double> points;

  /// د `ellipse` چوکاټ.
  final double x;
  final double y;
  final double w;
  final double h;

  final int color;

  /// که ورکړل شي، ګرادیانت له [color] څخه تر [color2] — له
  /// (gx1, gy1) څخه تر (gx2, gy2)، د کارت په نسبت.
  final int? color2;
  final double gx1;
  final double gy1;
  final double gx2;
  final double gy2;

  final double opacity;

  /// `0` = ډک؛ تر صفر زیات = یوازې څنډه (د کارت د لوړوالي په نسبت).
  final double stroke;

  const CardShape.poly(
    this.points, {
    required this.color,
    this.color2,
    this.gx1 = 0.5,
    this.gy1 = 0,
    this.gx2 = 0.5,
    this.gy2 = 1,
    this.opacity = 1,
    this.stroke = 0,
  }) : kind = 'poly',
       x = 0,
       y = 0,
       w = 0,
       h = 0;

  const CardShape.ellipse({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.color,
    this.color2,
    this.gx1 = 0.5,
    this.gy1 = 0,
    this.gx2 = 0.5,
    this.gy2 = 1,
    this.opacity = 1,
    this.stroke = 0,
  }) : kind = 'ellipse',
       points = const [];

  Map<String, Object?> toJson() => {
    'k': kind,
    if (kind == 'poly') 'p': points,
    if (kind == 'ellipse') ...{'x': x, 'y': y, 'w': w, 'h': h},
    'c': color,
    if (color2 != null) ...{
      'c2': color2,
      'g': [gx1, gy1, gx2, gy2],
    },
    if (opacity != 1) 'o': opacity,
    if (stroke > 0) 's': stroke,
  };

  static CardShape fromJson(Map<String, Object?> j) {
    final g = (j['g'] as List?)?.map((e) => (e as num).toDouble()).toList();
    final color = (j['c'] as num?)?.toInt() ?? 0xFF000000;
    final color2 = (j['c2'] as num?)?.toInt();
    final opacity = (j['o'] as num?)?.toDouble() ?? 1;
    final stroke = (j['s'] as num?)?.toDouble() ?? 0;
    if (j['k'] == 'ellipse') {
      return CardShape.ellipse(
        x: (j['x'] as num?)?.toDouble() ?? 0,
        y: (j['y'] as num?)?.toDouble() ?? 0,
        w: (j['w'] as num?)?.toDouble() ?? 0,
        h: (j['h'] as num?)?.toDouble() ?? 0,
        color: color,
        color2: color2,
        gx1: g?[0] ?? 0.5,
        gy1: g?[1] ?? 0,
        gx2: g?[2] ?? 0.5,
        gy2: g?[3] ?? 1,
        opacity: opacity,
        stroke: stroke,
      );
    }
    return CardShape.poly(
      [for (final v in (j['p'] as List? ?? const [])) (v as num).toDouble()],
      color: color,
      color2: color2,
      gx1: g?[0] ?? 0.5,
      gy1: g?[1] ?? 0,
      gx2: g?[2] ?? 0.5,
      gy2: g?[3] ?? 1,
      opacity: opacity,
      stroke: stroke,
    );
  }
}

/// **د بڼو SVG** — د PDF لپاره. په ټکو (pt) کې، د کارت اندازه.
String shapesToSvg(List<CardShape> shapes, double w, double h) {
  String hex(int c) => '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  double alpha(int c) => ((c >> 24) & 0xFF) / 255.0;
  String n(double v) => v.toStringAsFixed(3);

  final defs = StringBuffer();
  final body = StringBuffer();
  for (var i = 0; i < shapes.length; i++) {
    final s = shapes[i];
    var paint = hex(s.color);
    var paintOpacity = alpha(s.color) * s.opacity;
    if (s.color2 != null) {
      defs.write(
        '<linearGradient id="g$i" gradientUnits="userSpaceOnUse" '
        'x1="${n(s.gx1 * w)}" y1="${n(s.gy1 * h)}" '
        'x2="${n(s.gx2 * w)}" y2="${n(s.gy2 * h)}">'
        '<stop offset="0" stop-color="${hex(s.color)}" '
        'stop-opacity="${n(alpha(s.color))}"/>'
        '<stop offset="1" stop-color="${hex(s.color2!)}" '
        'stop-opacity="${n(alpha(s.color2!))}"/>'
        '</linearGradient>',
      );
      paint = 'url(#g$i)';
      paintOpacity = s.opacity;
    }
    final style = s.stroke > 0
        ? 'fill="none" stroke="$paint" stroke-width="${n(s.stroke * h)}" '
              'stroke-opacity="${n(paintOpacity)}"'
        : 'fill="$paint" fill-opacity="${n(paintOpacity)}"';
    if (s.kind == 'ellipse') {
      body.write(
        '<ellipse cx="${n((s.x + s.w / 2) * w)}" cy="${n((s.y + s.h / 2) * h)}" '
        'rx="${n(s.w / 2 * w)}" ry="${n(s.h / 2 * h)}" $style/>',
      );
    } else if (s.points.length >= 4) {
      final d = StringBuffer();
      for (var k = 0; k + 1 < s.points.length; k += 2) {
        d.write(k == 0 ? 'M' : 'L');
        d.write('${n(s.points[k] * w)} ${n(s.points[k + 1] * h)} ');
      }
      if (s.stroke <= 0) d.write('Z');
      body.write('<path d="$d" $style/>');
    }
  }
  return '<svg xmlns="http://www.w3.org/2000/svg" '
      'viewBox="0 0 ${n(w)} ${n(h)}" width="${n(w)}" height="${n(h)}">'
      '<defs>$defs</defs>$body</svg>';
}

/// **د یوې ساحې پلنوالی** — د متن او بکس دواړو لپاره، یو ځای.
///
/// **ولې یو ځای؟** ځکه چې پرده، ډیزاینر او چاپ درې واړه يې کاروي.
/// که هر یوه خپله حساب کاوه، یوه ورځ به يې توپیر کړی و — او مخکتنه
/// به له چاپه بېله شوې وه.
double fieldWidth(CardField f, double cardWidth) {
  if (f.w > 0) return f.w * cardWidth;
  if (f.kind.isBox) return 0.2 * cardWidth;
  return (1 - f.x) * cardWidth - 0.04 * cardWidth;
}

/// د یوې ساحې لوړوالی — یوازې بکسونه يې لري.
double fieldHeight(CardField f, double cardHeight) =>
    (f.h > 0 ? f.h : 0.2) * cardHeight;

/// د معلوماتو د خانې ([CardField.icon]) د برخو ځایونه — د پردې او چاپ
/// ګډ حساب. [bw]/[bh] د خانې اندازه ده، [h] د کارت لوړوالی.
({double icon, double textX, double textW, double labelH, double labelSize})
cellGeometry(CardField f, double bw, double bh, double h) {
  final icon = bh;
  final gap = bh * 0.26;
  return (
    icon: icon,
    textX: icon + gap,
    textW: (bw - icon - gap).clamp(1.0, bw),
    labelH: bh * 0.42,
    labelSize: f.fontScale * h * 0.74,
  );
}

/// د یوې ساحې اغېزناک پلنوالی، د کارت په نسبت (۰..۱).
///
/// د اندازې د بدلولو لپاره پکار دی: یوه ساحه چې `w == 0` وي، خپل
/// پلنوالی له ځایه اخلي — نو د کش کولو پیل باید هماغه شمېره وي، نه
/// یو صفر چې ساحه به يې سمدستي وړه کړې وه.
double fieldRatioW(CardField f) => f.w > 0 ? f.w : (f.kind.isBox ? 0.2 : 0.2);

double fieldRatioH(CardField f) => f.h > 0 ? f.h : 0.2;

/// د پورتنۍ کرښې ځای — پاس، ښکته، یا کیڼ/ښي څنډه.
enum BandSide {
  top,
  bottom,
  side,
  none;

  String get label => switch (this) {
    BandSide.top => tr('پاس'),
    BandSide.bottom => tr('ښکته'),
    BandSide.side => tr('څنډه'),
    BandSide.none => tr('نشته'),
  };
}

/// **هنري پوړ** — کوم ډیزاین، کوم رنګونه، مخ که شا. رسم يې په
/// `card_art.dart` کې دی.
@immutable
class CardArt {
  /// `plainTop` | `plainSide` | `plainBase` | `diploma` | `banknote` |
  /// `passport` | `mihrab` | `heritage` | `modern`
  final String style;
  final String palette;
  final bool back;

  const CardArt(this.style, this.palette, {this.back = false});

  Map<String, Object?> toJson() => {
    's': style,
    'p': palette,
    if (back) 'b': true,
  };

  static CardArt? fromJson(Object? j) => j is Map<String, Object?>
      ? CardArt(
          j['s'] as String? ?? 'mihrab',
          j['p'] as String? ?? '',
          back: j['b'] == true,
        )
      : null;
}

/// د یوه کارت بشپړ ډیزاین.
class CardLayout {
  final CardArt? art;

  final int background;
  final int bandColor;

  /// د رنګه کرښې پنډوالی — ۰ يې پټوي.
  final double bandHeight;

  /// کرښه چېرې ده. **دا هغه څه دي چې دوه ډیزاینونه ریښتیا سره
  /// بېلوي** — نه یوازې رنګ. یو کارت چې کرښه يې ښکته وي، له هغه
  /// سره چې پاس يې لري، د یوه متره توپیر لري.
  final BandSide bandSide;

  /// دویم رنګ — د ګرادیانت لپاره. که `null` وي، یو رنګ.
  final int? bandColor2;

  final double cornerRadius;

  // ── د شالید انځور ───────────────────────────────────────
  //
  // **ولې انځور، نه یوازې رنګ؟** ځکه چې یو ښوونځی خپل نښان، یوه
  // نقشه، یا یوه اسلامي بڼه پر کارت غواړي. یو رنګ يې نه شي ورکولی.

  /// د انځور مسیر — که `null` وي، یوازې رنګ.
  final String? backgroundImage;

  /// `cover` | `contain` | `fill`
  final String backgroundFit;

  /// د انځور روڼوالی — ۰..۱.
  final double backgroundOpacity;

  /// **د انځور پر سر یو رنګه پرده.**
  ///
  /// پرته له دې، یو روښانه انځور به متن نالوستونکی کړ. دا هغه لار
  /// ده چې ډیزاینر پرې انځور ساتي خو متن لوستونکی پرېږدي.
  final int overlayColor;
  final double overlayOpacity;

  final List<CardField> fields;

  /// ښکلا‌یي بڼې — د شالید او ساحو تر منځ رسمېږي.
  final List<CardShape> shapes;

  /// **د کارت شا مخ.** که `null` وي، کارت یو مخیز دی.
  final CardLayout? back;

  const CardLayout({
    this.background = 0xFFFFFFFF,
    this.bandColor = 0xFF4C5FD5,
    this.bandColor2,
    this.bandHeight = 0.22,
    this.bandSide = BandSide.top,
    this.cornerRadius = 0.07,
    this.backgroundImage,
    this.backgroundFit = 'cover',
    this.backgroundOpacity = 1.0,
    this.overlayColor = 0xFF000000,
    this.overlayOpacity = 0.0,
    this.fields = const [],
    this.shapes = const [],
    this.back,
    this.art,
  });

  bool get hasBack => back != null;

  CardLayout copyWith({
    int? background,
    int? bandColor,
    int? bandColor2,
    double? bandHeight,
    BandSide? bandSide,
    double? cornerRadius,
    String? backgroundImage,
    String? backgroundFit,
    double? backgroundOpacity,
    int? overlayColor,
    double? overlayOpacity,
    List<CardField>? fields,
    List<CardShape>? shapes,
    CardLayout? back,
    CardArt? art,
    bool clearArt = false,
    bool clearBackgroundImage = false,
    bool clearBandColor2 = false,
    bool clearBack = false,
  }) => CardLayout(
    art: clearArt ? null : (art ?? this.art),
    shapes: shapes ?? this.shapes,
    back: clearBack ? null : (back ?? this.back),
    background: background ?? this.background,
    bandColor: bandColor ?? this.bandColor,
    bandColor2: clearBandColor2 ? null : (bandColor2 ?? this.bandColor2),
    bandHeight: bandHeight ?? this.bandHeight,
    bandSide: bandSide ?? this.bandSide,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    backgroundImage: clearBackgroundImage
        ? null
        : (backgroundImage ?? this.backgroundImage),
    backgroundFit: backgroundFit ?? this.backgroundFit,
    backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
    overlayColor: overlayColor ?? this.overlayColor,
    overlayOpacity: overlayOpacity ?? this.overlayOpacity,
    fields: fields ?? this.fields,
  );

  String encode() => jsonEncode(toJson());

  Map<String, Object?> toJson() => {
    'bg': background,
    'band': bandColor,
    if (bandColor2 != null) 'band2': bandColor2,
    'bandH': bandHeight,
    'bandSide': bandSide.name,
    'radius': cornerRadius,
    if (backgroundImage != null) 'img': backgroundImage,
    'imgFit': backgroundFit,
    'imgOpacity': backgroundOpacity,
    'overlay': overlayColor,
    'overlayOpacity': overlayOpacity,
    'fields': [for (final f in fields) f.toJson()],
    if (shapes.isNotEmpty) 'shapes': [for (final x in shapes) x.toJson()],
    if (art != null) 'art': art!.toJson(),
    if (back != null) 'back': back!.toJson(),
  };

  /// **خراب JSON یو تش کارت جوړوي، نه یوه ماته پاڼه.**
  ///
  /// یو ډیزاین چې له بل کمپیوټره راغلی وي، ښايي د یوې زړې نسخې
  /// وي. که دلته استثنا غورځېده، ټوله پاڼه به سره شوې وه — او
  /// مدیر به نه پوهېده چې کوم کارت يې خراب دی.
  static CardLayout decode(String? source) {
    if (source == null || source.trim().isEmpty) return const CardLayout();
    try {
      return fromJson(jsonDecode(source) as Map<String, Object?>);
    } on Object {
      return const CardLayout();
    }
  }

  static CardLayout fromJson(Map<String, Object?> j) {
    {
      return CardLayout(
        art: CardArt.fromJson(j['art']),
        shapes: [
          for (final x in (j['shapes'] as List? ?? const []))
            CardShape.fromJson(x as Map<String, Object?>),
        ],
        back: j['back'] is Map<String, Object?>
            ? fromJson(j['back'] as Map<String, Object?>)
            : null,
        background: (j['bg'] as num?)?.toInt() ?? 0xFFFFFFFF,
        bandColor: (j['band'] as num?)?.toInt() ?? 0xFF4C5FD5,
        bandColor2: (j['band2'] as num?)?.toInt(),
        bandHeight: (j['bandH'] as num?)?.toDouble() ?? 0.22,
        bandSide: BandSide.values.firstWhere(
          (b) => b.name == j['bandSide'],
          orElse: () => BandSide.top,
        ),
        cornerRadius: (j['radius'] as num?)?.toDouble() ?? 0.07,
        backgroundImage: j['img'] as String?,
        backgroundFit: j['imgFit'] as String? ?? 'cover',
        backgroundOpacity: (j['imgOpacity'] as num?)?.toDouble() ?? 1.0,
        overlayColor: (j['overlay'] as num?)?.toInt() ?? 0xFF000000,
        overlayOpacity: (j['overlayOpacity'] as num?)?.toDouble() ?? 0.0,
        fields: [
          for (final f in (j['fields'] as List? ?? const []))
            CardField.fromJson(f as Map<String, Object?>),
        ],
      );
    }
  }
}

/// **د معیاري کارت اندازه — CR80.**
///
/// دا هماغه د بانک د کارت اندازه ده، نو معیاري کارت‌ساتونکي،
/// لاسبندونه او پرنټرونه ورسره کار کوي.
const double cr80WidthMm = 85.6;
const double cr80HeightMm = 54.0;

/// **چاپ هېڅکله له معیاري اندازې کوچنی نه شي.**
///
/// یو ډیزاینر ښايي «۶۰ × ۴۰» ولیکي چې په یوه پاڼه کې زیات کارتونه
/// ځای شي. خو هغه کارت به په هېڅ کارت‌ساتونکي کې نه ځایېده او QR
/// به يې د سکینر لپاره ډېر کوچنی و. نو د چاپ پر مهال اندازه تل
/// لږ تر لږه CR80 ته پورته کېږي — **نسبت ساتل کېږي**، نو ډیزاین
/// نه ماتېږي، یوازې لوی شي.
({double width, double height}) printSize({
  required double widthMm,
  required double heightMm,
}) {
  if (widthMm <= 0 || heightMm <= 0) {
    return (width: cr80WidthMm, height: cr80HeightMm);
  }
  // **د کارت د لوري له مخې.** یو عمودي کارت (۵۴ × ۸۵.۶) باید له
  // عمودي CR80 سره پرتله شي — نه له افقي سره. پخوا ۵۴ له ۸۵.۶ سره
  // پرتله کېده، نو هر عمودي کارت ۱.۶ ځله لوی چاپېده (۸۵ × ۱۳۶ ملي‌متره)
  // او په هېڅ کارت‌ساتونکي کې نه ځایېده.
  final portrait = heightMm > widthMm;
  final minW = portrait ? cr80HeightMm : cr80WidthMm;
  final minH = portrait ? cr80WidthMm : cr80HeightMm;
  final scale = [
    minW / widthMm,
    minH / heightMm,
    1.0,
  ].reduce((a, b) => a > b ? a : b);
  return (width: widthMm * scale, height: heightMm * scale);
}
