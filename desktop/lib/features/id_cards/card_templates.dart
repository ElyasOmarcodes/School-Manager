import 'card_layout.dart';

/// ═══════════════════════════════════════════════════════════
///  **تلوالې کینډۍ — د هرې ډلې یو مسلکي، دوه مخیز ډیزاین.**
///
///  شالید (سیوري، زرین فویل، اسلامي نقشونه، چوکاټونه) په `card_art.dart`
///  کې رسمېږي؛ دلته یوازې د متن، انځور او QR ځایونه دي:
///
///   • **محراب** (شاګرد) — نیلي سرلیک، محرابي انځور، زرینې څنډې.
///   • **میراث** (استاد) — تیاره زمردي کارت، زرین ګیلوش او چوکاټ.
///   • **عصري** (کارمند) — پوړ پر پوړ پرې شوي کاغذونه، مربع انځور.
///
///  هر ډیزاین څلور رنګه لري ([cardPalettes])، او درې واړه په جوړښت
///  سره بېل دي — د دروازې ساتونکی له لرې پېژني څوک دی.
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

List<BuiltInTemplate> builtInCardTemplates(String audience) => [
  switch (audience) {
    'teacher' => BuiltInTemplate(
      key: 'teacher-heritage',
      name: 'میراث — د استاد کارت',
      hint: 'تیاره زمردي، زرین ګیلوش او چوکاټ، د شا لوی QR',
      audience: 'teacher',
      layout: _heritage(cardPalettes('heritage').first),
    ),
    'staff' => BuiltInTemplate(
      key: 'staff-modern',
      name: 'عصري — د کارمند کارت',
      hint: 'پرې شوي کاغذونه، مربع انځور، QR پر مخ، شرطونه پر شا',
      audience: 'staff',
      layout: _modern(cardPalettes('modern').first),
    ),
    _ => BuiltInTemplate(
      key: 'student-mihrab',
      name: 'محراب — د شاګرد کارت',
      hint: 'محرابي انځور، زرینې څنډې، د حاضرۍ لوی QR پر شا',
      audience: 'student',
      layout: _mihrab(cardPalettes('mihrab').first),
    ),
  },
];

/// **بل رنګ** — یوازې هغه رنګونه بدلېږي چې د زاړه ترکیب وو؛ د کارن خپل
/// ټاکلي رنګونه، ځایونه او متنونه لاسته نه وړل کېږي.
CardLayout repaletteCard(CardLayout layout, CardPalette to) {
  final art = layout.art;
  if (art == null) return layout;
  final from = paletteOf(art);
  final map = {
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

const _found = 'که دا کارت مو پیدا کړ،\nمهرباني وکړئ لاندې پتې ته يې ورسوئ.';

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
        text: 'د زده‌کوونکي پېژندپاڼه',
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
      cell(CardFieldKind.fatherName, 'person', 'د پلار نوم', 4, 66.6, 23),
      cell(CardFieldKind.idNo, 'tag', 'د داخلې نمبر', 28.4, 66.6, 21.6),
      cell(CardFieldKind.phone, 'phone', 'تلیفون', 4, 72.9, 23),
      cell(CardFieldKind.bloodGroup, 'drop', 'د وینې ګروپ', 28.4, 72.9, 21.6),
      _f(
        CardFieldKind.text,
        4,
        80.5,
        9.4,
        4,
        size: 2.05,
        color: p.metalFlat,
        text: 'درسي کال',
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
          text: 'د حاضرۍ لپاره دا کوډ سکین کړئ',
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
        cell(CardFieldKind.address, 'place', 'پته', 4, 54.6, 46),
        cell(CardFieldKind.schoolPhone, 'phone', 'تلیفون', 4, 60.8, 23),
        cell(CardFieldKind.issued, 'calendar', 'صادر شو', 28.4, 60.8, 21.6),
        cell(CardFieldKind.expiry, 'calendar', 'د اعتبار پای', 4, 67, 23),
        _f(
          CardFieldKind.signature,
          29.5,
          69.6,
          19.5,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: 'د مدیر لاسلیک او مهر',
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
      cell(CardFieldKind.idNo, 'tag', 'د استاد نمبر', 6, 65.6, 20.6),
      cell(CardFieldKind.phone, 'phone', 'تلیفون', 27.6, 65.6, 20.6),
      cell(CardFieldKind.year, 'school', 'درسي کال', 6, 71.8, 20.6),
      cell(CardFieldKind.bloodGroup, 'drop', 'د وینې ګروپ', 27.6, 71.8, 20.6),
      _f(
        CardFieldKind.text,
        10,
        78.2,
        34,
        3.4,
        size: 2,
        color: p.metalFlat,
        align: 'center',
        text: 'د استاد پېژندپاڼه',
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
          text: 'د حاضرۍ لپاره دا کوډ سکین کړئ',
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
        cell(CardFieldKind.address, 'place', 'پته', 6, 61, 42),
        cell(CardFieldKind.schoolPhone, 'phone', 'تلیفون', 6, 67, 20.6),
        cell(CardFieldKind.issued, 'calendar', 'صادر شو', 27.6, 67, 20.6),
        cell(CardFieldKind.expiry, 'calendar', 'د اعتبار پای', 6, 73, 20.6),
        _f(
          CardFieldKind.signature,
          29,
          73.4,
          18,
          0,
          size: 1.9,
          color: p.metalFlat,
          align: 'center',
          text: 'د مدیر لاسلیک او مهر',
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
        text: 'د کارکوونکي پېژندپاڼه',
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
      cell(CardFieldKind.idNo, 'tag', 'د کارکوونکي نمبر', 4.2, 47, 22),
      cell(CardFieldKind.phone, 'phone', 'تلیفون', 4.2, 53.8, 22),
      cell(CardFieldKind.bloodGroup, 'drop', 'د وینې ګروپ', 4.2, 60.6, 22),
      cell(CardFieldKind.expiry, 'calendar', 'د اعتبار پای', 4.2, 67.4, 22),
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
        text: 'د حاضرۍ کوډ',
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
          text: 'د کارت د کارونې شرطونه',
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
        ...rule(15, 'دا کارت شخصي دی او بل چا ته نه ورکول کېږي.'),
        ...rule(20.4, 'د کار پر مهال یې تل له ځان سره ولرئ.'),
        ...rule(25.8, 'که ورک شو، سمدستي ادارې ته خبر ورکړئ.'),
        ...rule(31.2, 'له دندې د وتلو پر مهال یې بېرته وسپارئ.'),
        _f(
          CardFieldKind.text,
          4.2,
          51.6,
          45.6,
          3.4,
          size: 2,
          color: _muted,
          text: 'که دا کارت مو پیدا کړ، مهرباني وکړئ لاندې پتې ته يې ورسوئ.',
        ),
        cell(CardFieldKind.address, 'place', 'پته', 4.2, 56, 45.6),
        cell(CardFieldKind.schoolPhone, 'phone', 'تلیفون', 4.2, 62.4, 22),
        cell(CardFieldKind.issued, 'calendar', 'صادر شو', 28, 62.4, 21.8),
        _f(
          CardFieldKind.signature,
          15,
          70,
          24,
          0,
          size: 1.95,
          color: _muted,
          align: 'center',
          text: 'د مدیر لاسلیک او مهر',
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
