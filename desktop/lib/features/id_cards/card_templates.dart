import 'card_layout.dart';
import '../../core/l10n/tr.dart';

/// ═══════════════════════════════════════════════════════════
///  **تیارې کینډۍ — د هرې ډلې درې دوه مخیز ډیزاینونه.**
///
///  شالید په `card_art.dart` او `card_security.dart` کې رسمېږي؛ دلته یوازې
///  د متن، انځور او QR ځایونه دي. هره اداره بل ډول خوښوي، نو د هرې ډلې
///  درې ډوله دي:
///
///   ۱. **نرم امنیتي نقش** (تلواله) — سند، بانکنوټ، پاسپورټ.
///   ۲. **ساده** — سپینه پاڼه، یو رنګ، هېڅ نقش نه.
///   ۳. **ډک رنګ** — محراب، میراث، عصري.
///
///  هر ډیزاین څلور رنګه لري ([cardPalettes])، او د هرې ډلې بڼه بېله ده —
///  د دروازې ساتونکی له لرې پېژني څوک دی.
///
///  **هېڅ متن پر بل نه ورځي:** هره ساحه خپله خانه (h) لري، او اوږد نوم
///  په خپله خانه کې کوچنی کېږي.
///
///  ټولې شمېرې په **ملي‌متر** دي: x له **ښي** (RTL)، y له پورته.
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

/// د یوې ډلې تیارې کینډۍ — **لومړۍ يې تلواله ده.**
List<BuiltInTemplate> builtInCardTemplates(String audience) =>
    switch (audience) {
      'teacher' => [
        BuiltInTemplate(
          key: 'teacher-banknote',
          name: tr('بانکنوټ — د استاد کارت'),
          hint: tr('روښانه؛ نرم امنیتي نقش، بیضوي انځور، ځلنده تار، سریال'),
          audience: 'teacher',
          layout: _banknote(cardPalettes('banknote').first),
        ),
        BuiltInTemplate(
          key: 'teacher-plain',
          name: tr('ساده — د استاد کارت'),
          hint: tr('سپین، بې نقشه؛ د څنډې یوه رنګه پټه، لوی انځور'),
          audience: 'teacher',
          layout: _plainSide(cardPalettes('plainSide').first),
        ),
        BuiltInTemplate(
          key: 'teacher-heritage',
          name: tr('میراث — د استاد کارت'),
          hint: tr('تیاره زمردي، زرین ګیلوش او چوکاټ، د شا لوی QR'),
          audience: 'teacher',
          layout: _heritage(cardPalettes('heritage').first),
        ),
      ],
      'staff' => [
        BuiltInTemplate(
          key: 'staff-passport',
          name: tr('پاسپورټ — د کارمند کارت'),
          hint: tr('روښانه؛ نرم نقش، هولوګرام، QR پر مخ، شرطونه پر شا'),
          audience: 'staff',
          layout: _passport(cardPalettes('passport').first),
        ),
        BuiltInTemplate(
          key: 'staff-plain',
          name: tr('ساده — د کارمند کارت'),
          hint: tr('سپین، بې نقشه؛ ګرد انځور، معلومات پر رنګه برخه'),
          audience: 'staff',
          layout: _plainBase(cardPalettes('plainBase').first),
        ),
        BuiltInTemplate(
          key: 'staff-modern',
          name: tr('عصري — د کارمند کارت'),
          hint: tr('پرې شوي کاغذونه، مربع انځور، QR پر مخ، شرطونه پر شا'),
          audience: 'staff',
          layout: _modern(cardPalettes('modern').first),
        ),
      ],
      _ => [
        BuiltInTemplate(
          key: 'student-diploma',
          name: tr('سند — د شاګرد کارت'),
          hint: tr('روښانه؛ نرم امنیتي نقش، مایکرو لیک، لوی QR پر شا'),
          audience: 'student',
          layout: _diploma(cardPalettes('diploma').first),
        ),
        BuiltInTemplate(
          key: 'student-plain',
          name: tr('ساده — د شاګرد کارت'),
          hint: tr('سپین، بې نقشه؛ پورته یو رنګ، لوی QR پر شا'),
          audience: 'student',
          layout: _plainTop(cardPalettes('plainTop').first),
        ),
        BuiltInTemplate(
          key: 'student-mihrab',
          name: tr('محراب — د شاګرد کارت'),
          hint: tr('محرابي انځور، زرینې څنډې، د حاضرۍ لوی QR پر شا'),
          audience: 'student',
          layout: _mihrab(cardPalettes('mihrab').first),
        ),
      ],
    };

/// **بل رنګ** — یوازې هغه رنګونه بدلېږي چې د زاړه ترکیب وو؛ د کارن خپل
/// ټاکلي رنګونه، ځایونه او متنونه لاسته نه وړل کېږي.
CardLayout repaletteCard(CardLayout layout, CardPalette to) {
  final art = layout.art;
  if (art == null) return layout;
  final from = paletteOf(art);
  final map = {
    from.accent: to.accent,
    from.accent2: to.accent2,
    from.deep: to.deep,
    from.main: to.main,
    from.bright: to.bright,
    from.soft: to.soft,
    from.metalFlat: to.metalFlat,
  };
  int swap(int c) => map[c] ?? c;
  final back = layout.back;
  return layout.copyWith(
    art: CardArt(art.style, to.key, back: art.back),
    back: back == null ? null : repaletteCard(back, to),
    fields: [
      for (final f in layout.fields)
        f.copyWith(
          color: swap(f.color),
          labelColor: swap(f.labelColor),
          fill: f.fill == null ? null : swap(f.fill!),
          fill2: f.fill2 == null ? null : swap(f.fill2!),
          borderColor: f.borderColor == null ? null : swap(f.borderColor!),
          iconColor: swap(f.iconColor),
          iconFill: swap(f.iconFill),
        ),
    ],
  );
}

const double _w = 54;
const double _h = 85.6;

const int _white = 0xFFFFFFFF;
const int _white80 = 0xCCFFFFFF;
const int _white14 = 0x24FFFFFF;
const int _ink = 0xFF172033;
const int _muted = 0xFF667085;

/// یوه ساحه په ملي‌متر: [x] له ښي، [y] له پورته، [size] د توري اندازه.
CardField _f(
  CardFieldKind kind,
  double x,
  double y,
  double w,
  double h, {
  double size = 2.4,
  int color = _ink,
  bool bold = false,
  String align = 'start',
  String? text,
  String? font,
  String? shape,
  double radius = -1,
  int? fill,
  int? fill2,
  int? border,
  double borderMm = 0,
  int lines = 1,
}) => CardField(
  kind: kind,
  x: x / _w,
  y: y / _h,
  w: w / _w,
  h: h / _h,
  fontScale: size / _h,
  color: color,
  bold: bold,
  align: align,
  text: text,
  font: font,
  shape: shape,
  radius: radius,
  fill: fill,
  fill2: fill2,
  borderColor: border,
  borderWidth: borderMm / _h,
  maxLines: lines,
);

/// د معلوماتو خانه: نښه + وړه لیکنه + ارزښت.
CardField _cell(
  CardFieldKind kind,
  String icon,
  String label,
  double x,
  double y,
  double w, {
  double h = 5.4,
  double size = 2.45,
  int color = _ink,
  int labelColor = _muted,
  required int iconColor,
  required int iconFill,
  int lines = 1,
}) => CardField(
  kind: kind,
  x: x / _w,
  y: y / _h,
  w: w / _w,
  h: h / _h,
  fontScale: size / _h,
  color: color,
  bold: true,
  label: label,
  labelColor: labelColor,
  icon: icon,
  iconColor: iconColor,
  iconFill: iconFill,
  maxLines: lines,
);

String get _scan => tr('د حاضرۍ لپاره دا کوډ سکین کړئ');
String get _sign => tr('د مدیر لاسلیک او مهر');
String get _found =>
    tr('که دا کارت مو پیدا کړ،\nمهرباني وکړئ لاندې پتې ته يې ورسوئ.');

// ═══════════════════════════════════════════════════════════
//  ساده — بې نقشه، یو رنګ
// ═══════════════════════════════════════════════════════════

/// شاګرد: پورته رنګه برخه، انځور پرې ناست.
CardLayout _plainTop(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(k, icon, label, x, y, w, iconColor: p.main, iconFill: p.soft);

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('plainTop', p.key),
    fields: [
      _f(CardFieldKind.logo, 4.4, 3.2, 8, 8),
      _f(
        CardFieldKind.schoolName,
        14.4,
        2.6,
        35.6,
        5.4,
        size: 3.6,
        bold: true,
        color: _white,
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        14.4,
        8.1,
        35.6,
        3,
        size: 2.05,
        color: _white80,
        text: tr('د زده‌کوونکي پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 16, 15.4, 22, 27, radius: 0.1),
      _f(
        CardFieldKind.fullName,
        4,
        46,
        46,
        6.4,
        size: 4.5,
        bold: true,
        color: p.deep,
        align: 'center',
      ),
      _f(
        CardFieldKind.className,
        11,
        53,
        32,
        4.4,
        size: 2.4,
        bold: true,
        color: p.main,
        align: 'center',
        fill: p.soft,
      ),
      cell(CardFieldKind.fatherName, 'person', tr('د پلار نوم'), 4, 61, 23),
      cell(CardFieldKind.idNo, 'tag', tr('د داخلې نمبر'), 28.4, 61, 21.6),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 4, 68, 23),
      cell(CardFieldKind.bloodGroup, 'drop', tr('د وینې ګروپ'), 28.4, 68, 21.6),
      cell(CardFieldKind.year, 'school', tr('درسي کال'), 4, 75, 23),
      cell(
        CardFieldKind.expiry,
        'calendar',
        tr('د اعتبار پای'),
        28.4,
        75,
        21.6,
      ),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('plainTop', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.schoolName,
          4,
          3,
          46,
          5.4,
          size: 3.6,
          bold: true,
          color: _white,
          align: 'center',
          font: 'naskh',
        ),
        _f(CardFieldKind.qr, 14, 15.6, 26, 26, color: p.deep, radius: 0.075),
        _f(
          CardFieldKind.text,
          5,
          45.4,
          44,
          3.4,
          size: 2.15,
          bold: true,
          color: p.main,
          align: 'center',
          text: _scan,
        ),
        _f(
          CardFieldKind.text,
          5,
          49.6,
          44,
          6.6,
          size: 2.05,
          color: _muted,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 4, 58.4, 46),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 4, 65, 23),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 28.4, 65, 21.6),
        _f(
          CardFieldKind.signature,
          15,
          73.6,
          24,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
      ],
    ),
  );
}

/// استاد: د څنډې رنګه پټه.
CardLayout _plainSide(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(k, icon, label, x, y, w, iconColor: p.main, iconFill: p.soft);

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('plainSide', p.key),
    fields: [
      _f(CardFieldKind.logo, 7, 5, 8.6, 8.6),
      _f(
        CardFieldKind.schoolName,
        17.4,
        4.6,
        32.6,
        5.4,
        size: 3.6,
        bold: true,
        color: p.deep,
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        17.4,
        10.2,
        32.6,
        3,
        size: 2.05,
        bold: true,
        color: p.main,
        text: tr('د استاد پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 8, 19.4, 22, 28, radius: 0.09),
      cell(CardFieldKind.idNo, 'tag', tr('د استاد نمبر'), 32.4, 20.6, 18),
      cell(CardFieldKind.bloodGroup, 'drop', tr('د وینې ګروپ'), 32.4, 30.6, 18),
      cell(
        CardFieldKind.expiry,
        'calendar',
        tr('د اعتبار پای'),
        32.4,
        40.6,
        18,
      ),
      _f(
        CardFieldKind.fullName,
        7,
        52,
        43,
        6.4,
        size: 4.5,
        bold: true,
        color: p.deep,
      ),
      _f(
        CardFieldKind.jobTitle,
        7,
        58.9,
        43,
        4.2,
        size: 2.7,
        bold: true,
        color: p.main,
      ),
      _f(CardFieldKind.box, 7, 66, 43, 0.25, color: p.bright),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 7, 69.4, 22),
      cell(CardFieldKind.year, 'school', tr('درسي کال'), 30, 69.4, 20),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('plainSide', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.schoolName,
          4,
          5.4,
          43,
          5.2,
          size: 3.5,
          bold: true,
          color: p.deep,
          align: 'center',
          font: 'naskh',
        ),
        _f(CardFieldKind.qr, 13, 14.4, 25, 25, color: p.deep, radius: 0.075),
        _f(
          CardFieldKind.text,
          4,
          43,
          43,
          3.4,
          size: 2.15,
          bold: true,
          color: p.main,
          align: 'center',
          text: _scan,
        ),
        _f(
          CardFieldKind.text,
          4,
          47.2,
          43,
          6.6,
          size: 2.05,
          color: _muted,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 4, 56.4, 43),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 4, 63, 22),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 27, 63, 20),
        _f(
          CardFieldKind.signature,
          13.5,
          71.6,
          24,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
      ],
    ),
  );
}

/// کارمند: ګرد انځور، معلومات پر ښکتنۍ رنګه برخه.
CardLayout _plainBase(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(
    k,
    icon,
    label,
    x,
    y,
    w,
    color: _white,
    labelColor: _white80,
    iconColor: _white,
    iconFill: _white14,
  );

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('plainBase', p.key),
    fields: [
      _f(CardFieldKind.logo, 4.4, 4.4, 8.4, 8.4),
      _f(
        CardFieldKind.schoolName,
        14.8,
        4,
        35.4,
        5.4,
        size: 3.6,
        bold: true,
        color: p.deep,
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        14.8,
        9.5,
        35.4,
        3,
        size: 2.05,
        bold: true,
        color: p.main,
        text: tr('د کارکوونکي پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 15, 17.4, 24, 24, radius: 0.5),
      _f(
        CardFieldKind.fullName,
        4,
        45.6,
        46,
        6.4,
        size: 4.5,
        bold: true,
        color: p.deep,
        align: 'center',
      ),
      _f(
        CardFieldKind.jobTitle,
        11,
        52.6,
        32,
        4.2,
        size: 2.6,
        bold: true,
        color: p.main,
        align: 'center',
      ),
      cell(CardFieldKind.idNo, 'tag', tr('د کارکوونکي نمبر'), 4, 65, 23),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 28.4, 65, 21.6),
      cell(CardFieldKind.bloodGroup, 'drop', tr('د وینې ګروپ'), 4, 74, 23),
      cell(
        CardFieldKind.expiry,
        'calendar',
        tr('د اعتبار پای'),
        28.4,
        74,
        21.6,
      ),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('plainBase', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.schoolName,
          4,
          4.2,
          46,
          5.2,
          size: 3.5,
          bold: true,
          color: p.deep,
          align: 'center',
          font: 'naskh',
        ),
        _f(CardFieldKind.qr, 14.5, 12, 25, 25, color: p.deep, radius: 0.075),
        _f(
          CardFieldKind.text,
          5,
          40,
          44,
          3.4,
          size: 2.15,
          bold: true,
          color: p.main,
          align: 'center',
          text: _scan,
        ),
        _f(
          CardFieldKind.text,
          5,
          44,
          44,
          6.6,
          size: 2.05,
          color: _muted,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 4, 69, 46),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 4, 76, 23),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 28.4, 76, 21.6),
        _f(
          CardFieldKind.signature,
          15,
          55.4,
          24,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════════════════
//  سند — شاګرد (روښانه)
// ═══════════════════════════════════════════════════════════

CardLayout _diploma(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(k, icon, label, x, y, w, iconColor: p.main, iconFill: p.soft);

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('diploma', p.key),
    fields: [
      _f(CardFieldKind.logo, 4.4, 5, 8.4, 8.4),
      _f(
        CardFieldKind.schoolName,
        14.8,
        4.6,
        35.4,
        5.4,
        size: 3.6,
        bold: true,
        color: p.deep,
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        14.8,
        10.1,
        35.4,
        3,
        size: 2.05,
        bold: true,
        color: p.main,
        text: tr('د زده‌کوونکي پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 16, 17.4, 22, 27, radius: 0.1),
      _f(
        CardFieldKind.fullName,
        4,
        47.4,
        46,
        6.2,
        size: 4.5,
        bold: true,
        color: p.deep,
        align: 'center',
      ),
      _f(
        CardFieldKind.className,
        10,
        54.2,
        34,
        4.2,
        size: 2.4,
        bold: true,
        color: _white,
        align: 'center',
        fill: p.main,
      ),
      cell(CardFieldKind.fatherName, 'person', tr('د پلار نوم'), 4, 61.6, 23),
      cell(CardFieldKind.idNo, 'tag', tr('د داخلې نمبر'), 28.4, 61.6, 21.6),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 4, 68.2, 23),
      cell(
        CardFieldKind.bloodGroup,
        'drop',
        tr('د وینې ګروپ'),
        28.4,
        68.2,
        21.6,
      ),
      cell(CardFieldKind.year, 'school', tr('درسي کال'), 4, 74.8, 23),
      cell(
        CardFieldKind.expiry,
        'calendar',
        tr('د اعتبار پای'),
        28.4,
        74.8,
        21.6,
      ),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('diploma', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.schoolName,
          4,
          5.2,
          46,
          5,
          size: 3.4,
          bold: true,
          color: p.deep,
          align: 'center',
          font: 'naskh',
        ),
        _f(CardFieldKind.qr, 14, 14, 26, 26, color: p.deep, radius: 0.075),
        _f(
          CardFieldKind.text,
          5,
          44.4,
          44,
          3.4,
          size: 2.15,
          bold: true,
          color: p.main,
          align: 'center',
          text: _scan,
        ),
        _f(
          CardFieldKind.text,
          5,
          48.4,
          44,
          6.6,
          size: 2.05,
          color: _muted,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 4, 57, 46),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 4, 63.4, 23),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 28.4, 63.4, 21.6),
        _f(
          CardFieldKind.signature,
          15,
          71.6,
          24,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════════════════
//  بانکنوټ — استاد (روښانه)
// ═══════════════════════════════════════════════════════════

CardLayout _banknote(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(k, icon, label, x, y, w, iconColor: p.main, iconFill: p.soft);

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('banknote', p.key),
    fields: [
      _f(
        CardFieldKind.schoolName,
        3.6,
        4,
        43.4,
        5.4,
        size: 3.7,
        bold: true,
        color: p.deep,
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        3.6,
        9.5,
        26,
        3.1,
        size: 2.1,
        bold: true,
        color: p.main,
        text: tr('د استاد پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 5.6, 16, 20.6, 26, radius: 0.5),
      _f(CardFieldKind.logo, 34, 16.4, 9.6, 9.6),
      _f(
        CardFieldKind.text,
        31.4,
        30.4,
        15,
        2.7,
        size: 1.85,
        color: _muted,
        align: 'center',
        text: tr('د استاد نمبر'),
      ),
      // سریال — لکه پر نوټ: لوی او رنګه.
      _f(
        CardFieldKind.idNo,
        31.4,
        33.2,
        15,
        5,
        size: 3.7,
        bold: true,
        color: p.accent,
        align: 'center',
      ),
      _f(
        CardFieldKind.fullName,
        3.6,
        47,
        43.4,
        6.2,
        size: 4.4,
        bold: true,
        color: p.deep,
        align: 'center',
      ),
      _f(
        CardFieldKind.jobTitle,
        8.6,
        53.8,
        33.4,
        4.1,
        size: 2.4,
        bold: true,
        color: _white,
        align: 'center',
        fill: p.main,
      ),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 4, 62.6, 21.2),
      cell(
        CardFieldKind.bloodGroup,
        'drop',
        tr('د وینې ګروپ'),
        26.2,
        62.6,
        20.6,
      ),
      cell(CardFieldKind.year, 'school', tr('درسي کال'), 4, 69.6, 21.2),
      cell(
        CardFieldKind.expiry,
        'calendar',
        tr('د اعتبار پای'),
        26.2,
        69.6,
        20.6,
      ),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('banknote', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.schoolName,
          7,
          4,
          43.4,
          5,
          size: 3.4,
          bold: true,
          color: p.deep,
          align: 'center',
          font: 'naskh',
        ),
        _f(CardFieldKind.qr, 16.7, 12, 24, 24, color: p.deep, radius: 0.075),
        _f(
          CardFieldKind.text,
          7.4,
          41.2,
          42.6,
          3.4,
          size: 2.1,
          bold: true,
          color: p.main,
          align: 'center',
          text: _scan,
        ),
        _f(
          CardFieldKind.text,
          7.4,
          45,
          42.6,
          6.6,
          size: 2,
          color: _muted,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 7.4, 54, 42.6),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 7.4, 60.6, 21.4),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 29.6, 60.6, 20.4),
        _f(
          CardFieldKind.signature,
          17,
          69.6,
          23.4,
          0,
          size: 1.9,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════════════════
//  پاسپورټ — کارمند (روښانه)
// ═══════════════════════════════════════════════════════════

CardLayout _passport(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(k, icon, label, x, y, w, iconColor: p.main, iconFill: p.soft);

  List<CardField> rule(double y, String text) => [
    _f(CardFieldKind.box, 4.6, y + 1.1, 1.1, 1.1, color: p.accent, radius: 0.5),
    _f(CardFieldKind.text, 7.2, y, 42.4, 3.4, size: 2.15, text: text),
  ];

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('passport', p.key),
    fields: [
      _f(CardFieldKind.logo, 4, 2.6, 7.4, 7.4),
      _f(
        CardFieldKind.schoolName,
        13.2,
        2,
        36.8,
        5,
        size: 3.4,
        bold: true,
        color: _white,
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        13.2,
        7.2,
        30,
        3,
        size: 2,
        color: _white,
        text: tr('د کارکوونکي پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 4.4, 17.6, 20.4, 25, radius: 0.09),
      cell(CardFieldKind.idNo, 'tag', tr('د کارکوونکي نمبر'), 28.2, 17.6, 22),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 28.2, 24.2, 22),
      cell(CardFieldKind.bloodGroup, 'drop', tr('د وینې ګروپ'), 28.2, 30.8, 22),
      cell(
        CardFieldKind.expiry,
        'calendar',
        tr('د اعتبار پای'),
        28.2,
        37.4,
        22,
      ),
      _f(
        CardFieldKind.fullName,
        4,
        46.2,
        46,
        6.2,
        size: 4.5,
        bold: true,
        color: p.deep,
      ),
      _f(
        CardFieldKind.jobTitle,
        4,
        52.8,
        26,
        4.1,
        size: 2.3,
        bold: true,
        color: _white,
        align: 'center',
        fill: p.main,
      ),
      _f(CardFieldKind.qr, 5.6, 60, 17, 17, color: p.deep, radius: 0.075),
      _f(
        CardFieldKind.text,
        4,
        78.2,
        20.2,
        2.9,
        size: 1.85,
        bold: true,
        color: p.main,
        align: 'center',
        text: tr('د حاضرۍ کوډ'),
      ),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('passport', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.text,
          4.4,
          2.5,
          45,
          5.4,
          size: 3.6,
          bold: true,
          color: _white,
          text: tr('د کارت د کارونې شرطونه'),
        ),
        ...rule(15, tr('دا کارت شخصي دی او بل چا ته نه ورکول کېږي.')),
        ...rule(20.4, tr('د کار پر مهال یې تل له ځان سره ولرئ.')),
        ...rule(25.8, tr('که ورک شو، سمدستي ادارې ته خبر ورکړئ.')),
        ...rule(31.2, tr('له دندې د وتلو پر مهال یې بېرته وسپارئ.')),
        _f(
          CardFieldKind.text,
          5,
          41.4,
          44,
          6.6,
          size: 2.05,
          color: _muted,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 4.2, 50, 45.6),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 4.2, 56.6, 22),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 28, 56.6, 21.8),
        _f(
          CardFieldKind.signature,
          15,
          65.4,
          24,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
        _f(
          CardFieldKind.schoolName,
          4,
          75.4,
          46,
          4.4,
          size: 2.7,
          bold: true,
          color: p.main,
          align: 'center',
          font: 'naskh',
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════════════════
//  محراب — شاګرد
// ═══════════════════════════════════════════════════════════

CardLayout _mihrab(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(k, icon, label, x, y, w, iconColor: p.main, iconFill: p.soft);

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('mihrab', p.key),
    fields: [
      _f(CardFieldKind.logo, 23.6, 3.3, 6.8, 6.8),
      _f(
        CardFieldKind.schoolName,
        4,
        10.5,
        46,
        5.3,
        size: 3.7,
        bold: true,
        color: _white,
        align: 'center',
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        9,
        15.85,
        36,
        2.9,
        size: 1.95,
        color: p.metalFlat,
        align: 'center',
        text: tr('د زده‌کوونکي پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 16, 22, 22, 27.6, shape: 'arch'),
      _f(
        CardFieldKind.fullName,
        4,
        54.2,
        46,
        6.2,
        size: 4.5,
        bold: true,
        color: p.deep,
        align: 'center',
      ),
      _f(
        CardFieldKind.className,
        8,
        60.7,
        38,
        4.3,
        size: 2.4,
        bold: true,
        color: _white,
        align: 'center',
        fill: p.main,
        fill2: p.deep,
      ),
      cell(CardFieldKind.fatherName, 'person', tr('د پلار نوم'), 4, 66.6, 23),
      cell(CardFieldKind.idNo, 'tag', tr('د داخلې نمبر'), 28.4, 66.6, 21.6),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 4, 72.9, 23),
      cell(
        CardFieldKind.bloodGroup,
        'drop',
        tr('د وینې ګروپ'),
        28.4,
        72.9,
        21.6,
      ),
      _f(
        CardFieldKind.text,
        4,
        80.5,
        9.4,
        4,
        size: 2.05,
        color: p.metalFlat,
        text: tr('درسي کال'),
      ),
      _f(
        CardFieldKind.year,
        13.6,
        80.5,
        10,
        4,
        size: 2.5,
        bold: true,
        color: _white,
      ),
      _f(
        CardFieldKind.expiry,
        25,
        80.5,
        25,
        4,
        size: 2.2,
        bold: true,
        color: _white,
        align: 'end',
      ),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('mihrab', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.schoolName,
          4,
          3.6,
          46,
          5.4,
          size: 3.6,
          bold: true,
          color: _white,
          align: 'center',
          font: 'naskh',
        ),
        _f(CardFieldKind.qr, 14, 13, 26, 26, color: p.deep, radius: 0.075),
        _f(
          CardFieldKind.text,
          6,
          42.4,
          42,
          3.4,
          size: 2.15,
          bold: true,
          color: p.main,
          align: 'center',
          text: _scan,
        ),
        _f(
          CardFieldKind.text,
          5,
          46.6,
          44,
          7,
          size: 2.05,
          color: _muted,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 4, 54.6, 46),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 4, 60.8, 23),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 28.4, 60.8, 21.6),
        cell(CardFieldKind.expiry, 'calendar', tr('د اعتبار پای'), 4, 67, 23),
        _f(
          CardFieldKind.signature,
          29.5,
          69.6,
          19.5,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
        _f(
          CardFieldKind.fullName,
          4,
          80.5,
          28,
          4,
          size: 2.3,
          bold: true,
          color: _white,
        ),
        _f(
          CardFieldKind.idNo,
          33,
          80.5,
          17,
          4,
          size: 2.3,
          bold: true,
          color: p.metalFlat,
          align: 'end',
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════════════════
//  میراث — استاد
// ═══════════════════════════════════════════════════════════

CardLayout _heritage(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(
    k,
    icon,
    label,
    x,
    y,
    w,
    h: 5.2,
    color: _white,
    labelColor: p.metalFlat,
    iconColor: p.metalFlat,
    iconFill: _white14,
  );

  return CardLayout(
    background: p.deep,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('heritage', p.key),
    fields: [
      _f(CardFieldKind.logo, 23.8, 4.9, 6.4, 6.4),
      _f(
        CardFieldKind.schoolName,
        6,
        11.6,
        42,
        5,
        size: 3.5,
        bold: true,
        color: p.metalFlat,
        align: 'center',
        font: 'naskh',
      ),
      _f(CardFieldKind.photo, 16.5, 24.6, 21, 21, radius: 0.5),
      _f(
        CardFieldKind.fullName,
        6,
        52.4,
        42,
        6,
        size: 4.3,
        bold: true,
        color: _white,
        align: 'center',
      ),
      _f(
        CardFieldKind.jobTitle,
        8,
        58.4,
        38,
        3.9,
        size: 2.6,
        color: p.metalFlat,
        align: 'center',
      ),
      cell(CardFieldKind.idNo, 'tag', tr('د استاد نمبر'), 6, 65.6, 20.6),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 27.6, 65.6, 20.6),
      cell(CardFieldKind.year, 'school', tr('درسي کال'), 6, 71.8, 20.6),
      cell(
        CardFieldKind.bloodGroup,
        'drop',
        tr('د وینې ګروپ'),
        27.6,
        71.8,
        20.6,
      ),
      _f(
        CardFieldKind.text,
        10,
        78.2,
        34,
        3.4,
        size: 2,
        color: p.metalFlat,
        align: 'center',
        text: tr('د استاد پېژندپاڼه'),
      ),
    ],
    back: CardLayout(
      background: p.deep,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('heritage', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.schoolName,
          6,
          4.8,
          42,
          5,
          size: 3.4,
          bold: true,
          color: p.metalFlat,
          align: 'center',
          font: 'naskh',
        ),
        _f(CardFieldKind.qr, 15, 15, 24, 24, color: p.deep, radius: 0.075),
        _f(
          CardFieldKind.text,
          6,
          46.2,
          42,
          3.4,
          size: 2.1,
          bold: true,
          color: _white,
          align: 'center',
          text: _scan,
        ),
        _f(
          CardFieldKind.text,
          6,
          53.4,
          42,
          6.8,
          size: 2,
          color: _white80,
          align: 'center',
          lines: 2,
          text: _found,
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 6, 61, 42),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 6, 67, 20.6),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 27.6, 67, 20.6),
        cell(CardFieldKind.expiry, 'calendar', tr('د اعتبار پای'), 6, 73, 20.6),
        _f(
          CardFieldKind.signature,
          29,
          73.4,
          18,
          0,
          size: 1.9,
          color: p.metalFlat,
          align: 'center',
          text: _sign,
        ),
      ],
    ),
  );
}

// ═══════════════════════════════════════════════════════════
//  عصري — کارمند
// ═══════════════════════════════════════════════════════════

CardLayout _modern(CardPalette p) {
  CardField cell(
    CardFieldKind k,
    String icon,
    String label,
    double x,
    double y,
    double w,
  ) => _cell(k, icon, label, x, y, w, iconColor: p.main, iconFill: p.soft);

  List<CardField> rule(double y, String text) => [
    _f(
      CardFieldKind.box,
      4.6,
      y + 1.1,
      1.1,
      1.1,
      color: p.metalFlat,
      radius: 0.5,
    ),
    _f(
      CardFieldKind.text,
      7.2,
      y,
      42.4,
      3.4,
      size: 2.15,
      color: _white,
      text: text,
    ),
  ];

  return CardLayout(
    background: _white,
    bandSide: BandSide.none,
    bandHeight: 0,
    cornerRadius: 0.037,
    art: CardArt('modern', p.key),
    fields: [
      _f(CardFieldKind.logo, 4.2, 4.4, 7.4, 7.4),
      _f(
        CardFieldKind.schoolName,
        13.4,
        3.7,
        36.4,
        4.9,
        size: 3.4,
        bold: true,
        color: _white,
        font: 'naskh',
      ),
      _f(
        CardFieldKind.text,
        13.4,
        8.7,
        30,
        3,
        size: 1.95,
        color: p.metalFlat,
        text: tr('د کارکوونکي پېژندپاڼه'),
      ),
      _f(CardFieldKind.photo, 29, 18, 20.6, 25, radius: 0.155),
      _f(
        CardFieldKind.fullName,
        4.2,
        14.6,
        22.6,
        10,
        size: 4,
        bold: true,
        color: _white,
        lines: 2,
      ),
      _f(
        CardFieldKind.jobTitle,
        4.2,
        25.2,
        22,
        3.9,
        size: 2.2,
        bold: true,
        color: p.deep,
        fill: p.metalFlat,
      ),
      cell(CardFieldKind.idNo, 'tag', tr('د کارکوونکي نمبر'), 4.2, 47, 22),
      cell(CardFieldKind.phone, 'phone', tr('تلیفون'), 4.2, 53.8, 22),
      cell(CardFieldKind.bloodGroup, 'drop', tr('د وینې ګروپ'), 4.2, 60.6, 22),
      cell(CardFieldKind.expiry, 'calendar', tr('د اعتبار پای'), 4.2, 67.4, 22),
      _f(CardFieldKind.qr, 30.3, 55.4, 18, 18, color: p.deep, radius: 0.075),
      _f(
        CardFieldKind.text,
        28.3,
        75.4,
        22,
        3,
        size: 1.9,
        color: _muted,
        align: 'center',
        text: tr('د حاضرۍ کوډ'),
      ),
    ],
    back: CardLayout(
      background: _white,
      bandSide: BandSide.none,
      bandHeight: 0,
      cornerRadius: 0.037,
      art: CardArt('modern', p.key, back: true),
      fields: [
        _f(
          CardFieldKind.text,
          4.4,
          5,
          45,
          5.6,
          size: 3.9,
          bold: true,
          color: _white,
          text: tr('د کارت د کارونې شرطونه'),
        ),
        _f(
          CardFieldKind.box,
          4.4,
          11.4,
          12,
          0.55,
          color: p.metalFlat,
          radius: 0.5,
        ),
        ...rule(15, tr('دا کارت شخصي دی او بل چا ته نه ورکول کېږي.')),
        ...rule(20.4, tr('د کار پر مهال یې تل له ځان سره ولرئ.')),
        ...rule(25.8, tr('که ورک شو، سمدستي ادارې ته خبر ورکړئ.')),
        ...rule(31.2, tr('له دندې د وتلو پر مهال یې بېرته وسپارئ.')),
        _f(
          CardFieldKind.text,
          4.2,
          51.6,
          45.6,
          3.4,
          size: 2,
          color: _muted,
          text: tr(
            'که دا کارت مو پیدا کړ، مهرباني وکړئ لاندې پتې ته يې ورسوئ.',
          ),
        ),
        cell(CardFieldKind.address, 'place', tr('پته'), 4.2, 56, 45.6),
        cell(CardFieldKind.schoolPhone, 'phone', tr('تلیفون'), 4.2, 62.4, 22),
        cell(CardFieldKind.issued, 'calendar', tr('صادر شو'), 28, 62.4, 21.8),
        _f(
          CardFieldKind.signature,
          15,
          70,
          24,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: _sign,
        ),
        _f(
          CardFieldKind.schoolName,
          4,
          78.6,
          46,
          4,
          size: 2.7,
          bold: true,
          color: p.main,
          align: 'center',
          font: 'naskh',
        ),
      ],
    ),
  );
}
