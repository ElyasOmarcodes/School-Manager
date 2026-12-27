import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'card_glyphs.dart';
import 'card_layout.dart';
import '../../core/l10n/tr.dart';

part 'card_security.dart';

/// ═══════════════════════════════════════════════════════════
///  **د کارت هنري پوړ** — سیوري، زرین فویل، اسلامي هندسي نقشونه.
///
///  پخوا د کارت شالید یوازې څو رنګه څپې وې (SVG)، نو سپک او «کمپیوټري»
///  ښکارېده. دلته هغه څه رسمېږي چې ډیزاینر يې په فوټوشاپ کې کوي: نرم
///  سیوري، ځلا، د سرو زرو ګرادیانت، ستوري-او-صلیب نقش، ګیلوش کرښې، او
///  محرابي چوکاټ د انځور لپاره.
///
///  **یوه سرچینه:** پرده يې مستقیم رسموي، او چاپ د همدې رسم ۶۰۰ DPI
///  انځور کاروي ([rasterize]) — نو چاپ له مخکتنې هېڅ توپیر نه لري.
///  متن او QR جلا او ویکټور پاتې کېږي، چې تل تېره وي.
///
///  ټولې شمېرې په **ملي‌متر** دي (کارت ۵۴ × ۸۵.۶).
/// ═══════════════════════════════════════════════════════════

/// د کارت یو رنګي ترکیب — درې رنګه او یو فلز.
@immutable
class CardPalette {
  final String key;
  final String _name;
  String get name => tr(_name);

  /// تیاره، اصلي، روښانه، او د معلوماتو د متن رنګ.
  final int deep;
  final int main;
  final int bright;

  /// د سپین شالید پر سر نرم رنګ (د نښو ټکي، ګولۍ).
  final int soft;

  /// د امنیتي نقشونو دویم او دریم رنګ — کرښې له یوه بل ته اوړي.
  final int accent;
  final int accent2;

  /// `gold` | `silver` | `copper`
  final String metal;

  const CardPalette(
    this.key,
    this._name, {
    required this.deep,
    required this.main,
    required this.bright,
    required this.soft,
    int? accent,
    int? accent2,
    this.metal = 'gold',
  }) : accent = accent ?? bright,
       accent2 = accent2 ?? main;

  /// د فلز یو ساده رنګ — د متن لپاره.
  int get metalFlat => switch (metal) {
    'silver' => 0xFFC9D2DE,
    'copper' => 0xFFE0A97E,
    _ => 0xFFE4C16F,
  };

  List<Color> get foil => [
    for (final c in switch (metal) {
      'silver' => const [
        0xFF8390A3,
        0xFFF4F7FB,
        0xFFA9B5C5,
        0xFFFFFFFF,
        0xFF8E9BAE,
      ],
      'copper' => const [
        0xFF9A5A34,
        0xFFF7D9BF,
        0xFFC6804F,
        0xFFFFEBDC,
        0xFFA3623A,
      ],
      _ => const [0xFF9C6B1C, 0xFFF7E5A8, 0xFFC9982F, 0xFFFFF6D6, 0xFFAE7C22],
    })
      Color(c),
  ];
}

const _plainPalettes = [
  CardPalette(
    'navy',
    'سرمه‌یي',
    deep: 0xFF0F2547,
    main: 0xFF1D4E89,
    bright: 0xFF5B93CF,
    soft: 0xFFEAF1F9,
    accent: 0xFF2A8C9E,
    accent2: 0xFFC98A2B,
  ),
  CardPalette(
    'forest',
    'زرغون',
    deep: 0xFF0E3B2E,
    main: 0xFF1B6B50,
    bright: 0xFF5FB394,
    soft: 0xFFE8F4EF,
    accent: 0xFF3B7EA8,
    accent2: 0xFFB8862B,
  ),
  CardPalette(
    'plum',
    'ارغواني',
    deep: 0xFF3B1230,
    main: 0xFF7D2A62,
    bright: 0xFFC27BA8,
    soft: 0xFFF7EAF3,
    accent: 0xFF4A5FA8,
    accent2: 0xFFC77A3A,
  ),
  CardPalette(
    'charcoal',
    'خړ',
    deep: 0xFF1C2127,
    main: 0xFF3A444F,
    bright: 0xFF8795A3,
    soft: 0xFFEEF1F4,
    accent: 0xFF4B7A94,
    accent2: 0xFF8A7A52,
    metal: 'silver',
  ),
];

/// ساده کینډۍ همغه څلور رنګونه لري، خو د هرې ډلې لومړی رنګ بېل دی.
List<CardPalette> _plainFrom(int first) => [
  for (var i = 0; i < 4; i++) _plainPalettes[(first + i) % 4],
];

/// رنګونه چې هر ډیزاین ورسره ښکلی دی — لومړی يې تلواله دی.
List<CardPalette> cardPalettes(String style) => switch (style) {
  'plainTop' => _plainFrom(0),
  'plainSide' => _plainFrom(1),
  'plainBase' => _plainFrom(2),
  'diploma' => [
    CardPalette(
      'azure',
      tr('آسماني'),
      deep: 0xFF0B2A5B,
      main: 0xFF1F5FBF,
      bright: 0xFF5AA2F0,
      soft: 0xFFE8F1FD,
      accent: 0xFF12A09A,
      accent2: 0xFFE0A03A,
    ),
    CardPalette(
      'mint',
      tr('زرغون'),
      deep: 0xFF0B3B33,
      main: 0xFF12806A,
      bright: 0xFF4CC3A5,
      soft: 0xFFE4F6F0,
      accent: 0xFF3B82C4,
      accent2: 0xFFC9A227,
    ),
    CardPalette(
      'rose',
      tr('ګلابي'),
      deep: 0xFF5A1533,
      main: 0xFFB83265,
      bright: 0xFFF08FB0,
      soft: 0xFFFDECF2,
      accent: 0xFF7C5CC4,
      accent2: 0xFFE79A3C,
    ),
    CardPalette(
      'lilac',
      tr('بنفش'),
      deep: 0xFF2E1A5E,
      main: 0xFF6741C4,
      bright: 0xFFA78BFA,
      soft: 0xFFF0EBFE,
      accent: 0xFF2F8FCB,
      accent2: 0xFFE07AA8,
    ),
  ],
  'banknote' => [
    CardPalette(
      'olive',
      tr('زرغون نوټ'),
      deep: 0xFF1C3A26,
      main: 0xFF2F7A4C,
      bright: 0xFF8CBF8A,
      soft: 0xFFE8F4EA,
      accent: 0xFFB7791F,
      accent2: 0xFF2B7F95,
    ),
    CardPalette(
      'sepia',
      tr('نسواري'),
      deep: 0xFF43260F,
      main: 0xFF9A5B22,
      bright: 0xFFD9A05B,
      soft: 0xFFFBF1E3,
      accent: 0xFF2E7D6B,
      accent2: 0xFFB0413E,
    ),
    CardPalette(
      'marine',
      tr('سمندري'),
      deep: 0xFF0C2F4A,
      main: 0xFF1E6A9E,
      bright: 0xFF6DB3DC,
      soft: 0xFFE6F2FA,
      accent: 0xFF7A4FB0,
      accent2: 0xFF2FA58A,
    ),
    CardPalette(
      'wine',
      tr('عنابي'),
      deep: 0xFF4A1024,
      main: 0xFF9C2F4F,
      bright: 0xFFD98098,
      soft: 0xFFFBEBEF,
      accent: 0xFFB7791F,
      accent2: 0xFF4C5FB8,
    ),
  ],
  'passport' => [
    CardPalette(
      'aurora',
      tr('شفق'),
      deep: 0xFF14204A,
      main: 0xFF3B4CC0,
      bright: 0xFF7F9CF5,
      soft: 0xFFECEFFD,
      accent: 0xFF12A5B8,
      accent2: 0xFFC25BC0,
    ),
    CardPalette(
      'lagoon',
      tr('فیروزه‌یي'),
      deep: 0xFF06343B,
      main: 0xFF0E7C86,
      bright: 0xFF5CC8CF,
      soft: 0xFFE3F6F7,
      accent: 0xFF4C6FD8,
      accent2: 0xFF35B27A,
    ),
    CardPalette(
      'coral',
      tr('مرجاني'),
      deep: 0xFF5B1E12,
      main: 0xFFC94F35,
      bright: 0xFFF5A48D,
      soft: 0xFFFDEEEA,
      accent: 0xFFC0398A,
      accent2: 0xFFE6A52E,
    ),
    CardPalette(
      'steel',
      tr('خړ'),
      deep: 0xFF1B2733,
      main: 0xFF4A6178,
      bright: 0xFF93A8BC,
      soft: 0xFFEDF2F6,
      accent: 0xFF3B82A8,
      accent2: 0xFF7B6FB0,
      metal: 'silver',
    ),
  ],
  'heritage' => [
    CardPalette(
      'emerald',
      tr('زمردي'),
      deep: 0xFF04231C,
      main: 0xFF0B4A39,
      bright: 0xFF1C7A5E,
      soft: 0xFFE7F2EC,
    ),
    CardPalette(
      'navy',
      tr('سرمه‌یي'),
      deep: 0xFF0A1530,
      main: 0xFF16295A,
      bright: 0xFF2C4A94,
      soft: 0xFFE9EDF8,
    ),
    CardPalette(
      'burgundy',
      tr('عنابي'),
      deep: 0xFF2C0913,
      main: 0xFF641A2E,
      bright: 0xFF9A2F4B,
      soft: 0xFFF9EAEE,
    ),
    CardPalette(
      'graphite',
      tr('تور او سپین‌زر'),
      deep: 0xFF111418,
      main: 0xFF262C35,
      bright: 0xFF4A5463,
      soft: 0xFFEDF0F4,
      metal: 'silver',
    ),
  ],
  'modern' => [
    CardPalette(
      'indigo',
      tr('بنفش'),
      deep: 0xFF1B1140,
      main: 0xFF4527A0,
      bright: 0xFF8B5CF6,
      soft: 0xFFF1ECFE,
    ),
    CardPalette(
      'teal',
      tr('فیروزه‌یي'),
      deep: 0xFF062B33,
      main: 0xFF0E6574,
      bright: 0xFF22B8C7,
      soft: 0xFFE5F7F9,
    ),
    CardPalette(
      'ember',
      tr('نارنجي'),
      deep: 0xFF2B1408,
      main: 0xFF9A3412,
      bright: 0xFFF97316,
      soft: 0xFFFFF0E6,
      metal: 'copper',
    ),
    CardPalette(
      'slate',
      tr('خړ'),
      deep: 0xFF12181F,
      main: 0xFF334155,
      bright: 0xFF7C8CA3,
      soft: 0xFFEEF2F6,
      metal: 'silver',
    ),
  ],
  _ => [
    CardPalette(
      'sapphire',
      tr('نیلي'),
      deep: 0xFF07184E,
      main: 0xFF1440B8,
      bright: 0xFF4C8DFF,
      soft: 0xFFEAF1FF,
    ),
    CardPalette(
      'green',
      tr('شین'),
      deep: 0xFF052E1F,
      main: 0xFF0B7A50,
      bright: 0xFF34D399,
      soft: 0xFFE6F8F0,
    ),
    CardPalette(
      'ruby',
      tr('سور'),
      deep: 0xFF3D0713,
      main: 0xFFA3122F,
      bright: 0xFFFB7185,
      soft: 0xFFFFECEF,
    ),
    CardPalette(
      'violet',
      tr('بنفش'),
      deep: 0xFF1F0F4B,
      main: 0xFF5B21B6,
      bright: 0xFFA78BFA,
      soft: 0xFFF2EDFF,
    ),
  ],
};

CardPalette paletteOf(CardArt art) {
  final all = cardPalettes(art.style);
  return all.firstWhere((p) => p.key == art.palette, orElse: () => all.first);
}

/// روښانه ډیزاینونه (`card_security.dart`) — ساده او نرم نقش لرونکي.
const _lightStyles = {
  'plainTop',
  'plainSide',
  'plainBase',
  'diploma',
  'banknote',
  'passport',
};

/// هغه چې لوګو يې پر رنګه برخه ناسته ده — خپل قرص ته اړتیا نه لري.
const _logoOnColour = {'plainTop', 'passport'};

/// د کارت اندازه چې هنري پوړ پرې حساب شوی.
const double _w = 54;
const double _h = 85.6;

class CardArtPainter extends CustomPainter {
  final CardLayout layout;

  /// که ښوونځی لوګو ونه لري، پر ځای يې یو زرین نښان رسمېږي.
  final bool emblem;

  /// ټول رسمونه د کارت پر نسبت دي؛ انځور او QR له ساحو څخه اخلي، نو که
  /// کارن انځور وښوروي، چوکاټ ورسره ځي.
  const CardArtPainter(this.layout, {this.emblem = false, this.micro = ''});

  /// د ښوونځي نوم — په مایکرو لیک کې تکرارېږي.
  final String micro;

  @override
  void paint(Canvas canvas, Size size) {
    final art = layout.art;
    if (art == null) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / _w, size.height / _h);
    final brush = _Brush(canvas, paletteOf(art));
    Rect? rect(CardFieldKind k) {
      for (final f in layout.fields) {
        if (f.kind == k && f.visible) {
          final w = fieldWidth(f, _w);
          return Rect.fromLTWH(
            _w - f.x * _w - w,
            f.y * _h,
            w,
            fieldHeight(f, _h),
          );
        }
      }
      return null;
    }

    final photo = rect(CardFieldKind.photo);
    final qr = rect(CardFieldKind.qr);
    final logo = rect(CardFieldKind.logo);
    // د انځور د کونجونو ګردوالی په ملي‌متر — چوکاټ باید ورسره سم وي.
    var round = 0.0;
    for (final f in layout.fields) {
      if (f.kind == CardFieldKind.photo && photo != null) {
        round = math.max(0, f.radius) * photo.shortestSide;
      }
    }
    switch ((art.style, art.back)) {
      case ('plainTop', final back):
        _plainTop(brush, photo, round, qr, back);
      case ('plainSide', final back):
        _plainSide(brush, photo, round, qr, back);
      case ('plainBase', final back):
        _plainBase(brush, photo, round, qr, back);
      case ('diploma', _):
        _diploma(brush, photo, round, qr);
      case ('banknote', final back):
        _banknote(brush, photo, round, qr, back: back);
      case ('passport', final back):
        _passport(brush, photo, round, qr, back: back);
      case ('heritage', false):
        _heritageFront(brush, photo, qr);
      case ('heritage', true):
        _heritageBack(brush, qr);
      case ('modern', false):
        _modernFront(brush, photo, qr);
      case ('modern', true):
        _modernBack(brush, qr);
      case (_, false):
        _mihrabFront(brush, photo);
      case (_, true):
        _mihrabBack(brush, qr);
    }
    if (logo != null) _logoSeat(brush, logo);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CardArtPainter old) =>
      old.layout != layout || old.emblem != emblem || old.micro != micro;

  // ═══════════════════════════════════════════════════════
  //  ۱. محراب — د شاګرد کارت
  // ═══════════════════════════════════════════════════════

  void _mihrabFront(_Brush b, Rect? photo) {
    b.fill(const Color(0xFFFFFFFF));
    b.stars(
      const Rect.fromLTWH(0, 44, _w, 42),
      7.2,
      Color(b.p.main).withValues(alpha: 0.055),
      0.16,
    );

    // ── د سرلیک ساحه: دوه پوړه منحني، له سیوري سره
    final under = _drape(46.2, 53.4);
    b.shadow(under, blur: 2.6, dy: 1.1, alpha: 0.28);
    b.canvas.drawPath(
      under,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 40),
          const Offset(_w, 56),
          [Color(b.p.bright), Color(b.p.main), Color(b.p.bright)],
          [0, 0.5, 1],
        ),
    );
    final head = _drape(43.4, 50.4);
    b.shadow(head, blur: 1.6, dy: 0.6, alpha: 0.35);
    b.canvas.save();
    b.canvas.clipPath(head);
    b.canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, 54),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(_w, 0),
          const Offset(0, 54),
          [Color(b.p.deep), Color(b.p.main), Color(b.p.deep)],
          [0, 0.55, 1],
        ),
    );
    final c = photo?.center ?? const Offset(_w / 2, 33);
    b.glow(c, 30, Color(b.p.bright), 0.75);
    b.stars(
      const Rect.fromLTWH(0, 0, _w, 54),
      8.4,
      Colors.white.withValues(alpha: 0.13),
      0.14,
      fade: (c, 34),
    );
    // د رڼا پلنې پټې — له پورته کونجه
    for (final (x, wd, al) in const [(8.0, 7.0, 0.05), (20.0, 3.0, 0.06)]) {
      b.canvas.drawPath(
        Path()
          ..moveTo(x, -2)
          ..lineTo(x + wd, -2)
          ..lineTo(x + wd - 24, 60)
          ..lineTo(x - 24, 60)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: al),
      );
    }
    b.canvas.restore();
    b.foilLine(_drapeEdge(43.4, 50.4), 0.42);

    if (photo != null) _archFrame(b, photo);

    // ── پښه
    _footer(b, 79.4);
  }

  void _mihrabBack(_Brush b, Rect? qr) {
    b.fill(const Color(0xFFFFFFFF));
    b.stars(
      const Rect.fromLTWH(0, 0, _w, _h),
      7.2,
      Color(b.p.main).withValues(alpha: 0.05),
      0.16,
    );
    final head = _drape(27.5, 34.5);
    b.shadow(head, blur: 2.2, dy: 0.9, alpha: 0.32);
    b.canvas.save();
    b.canvas.clipPath(head);
    b.canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, 40),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(_w, 38),
          [Color(b.p.deep), Color(b.p.main), Color(b.p.deep)],
          [0, 0.6, 1],
        ),
    );
    b.glow(const Offset(_w / 2, 26), 26, Color(b.p.bright), 0.6);
    b.stars(
      const Rect.fromLTWH(0, 0, _w, 40),
      8.4,
      Colors.white.withValues(alpha: 0.13),
      0.14,
      fade: (const Offset(_w / 2, 22), 32),
    );
    b.canvas.restore();
    b.foilLine(_drapeEdge(27.5, 34.5), 0.42);
    if (qr != null) _qrPlate(b, qr);
    _footer(b, 79.4);
  }

  /// د سرلیک ښکته څنډه: منځ يې ښکته، دوه خواوې پورته — لکه پرده.
  Path _drape(double side, double mid) => Path()
    ..moveTo(0, -1)
    ..lineTo(_w, -1)
    ..lineTo(_w, side)
    ..cubicTo(_w * 0.80, side + 1.0, _w * 0.68, mid, _w / 2, mid)
    ..cubicTo(_w * 0.32, mid, _w * 0.20, side + 1.0, 0, side)
    ..close();

  Path _drapeEdge(double side, double mid) => Path()
    ..moveTo(_w + 1, side - 0.05)
    ..lineTo(_w, side)
    ..cubicTo(_w * 0.80, side + 1.0, _w * 0.68, mid, _w / 2, mid)
    ..cubicTo(_w * 0.32, mid, _w * 0.20, side + 1.0, 0, side)
    ..lineTo(-1, side - 0.05);

  void _footer(_Brush b, double y) {
    final r = Rect.fromLTRB(0, y, _w, _h);
    b.canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(_w, 0),
          Offset.zero,
          [Color(b.p.deep), Color(b.p.main), Color(b.p.deep)],
          [0, 0.5, 1],
        ),
    );
    b.canvas.save();
    b.canvas.clipRect(r);
    b.stars(r, 6.2, Colors.white.withValues(alpha: 0.08), 0.12);
    b.canvas.restore();
    b.foilLine(
      Path()
        ..moveTo(0, y)
        ..lineTo(_w, y),
      0.42,
    );
  }

  /// محرابي چوکاټ — سیوری، سپینه پټه، زرینه کرښه او بهرنی خط.
  void _archFrame(_Brush b, Rect photo) {
    Path arch(double grow) => archPath(photo.inflate(grow));
    b.shadow(arch(1.5), blur: 2.6, dy: 1.3, alpha: 0.45);
    b.canvas.drawPath(
      arch(3.0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.22
        ..color = Colors.white.withValues(alpha: 0.55),
    );
    b.canvas.drawPath(arch(1.55), Paint()..color = Colors.white);
    b.canvas.drawPath(
      arch(0.62),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.55
        ..shader = b.foilShader(photo.inflate(1)),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  ۲. میراث — د استاد کارت (تیاره، زرین)
  // ═══════════════════════════════════════════════════════

  void _heritageGround(_Brush b, Offset light) {
    b.canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, _h),
      Paint()
        ..shader = ui.Gradient.radial(
          light,
          74,
          [Color(b.p.bright), Color(b.p.main), Color(b.p.deep)],
          const [0, 0.36, 1],
        ),
    );
    b.stars(
      const Rect.fromLTWH(0, 0, _w, _h),
      9.2,
      Color(b.p.metalFlat).withValues(alpha: 0.2),
      0.13,
      fade: (light, 58),
    );
  }

  void _heritageBorder(_Brush b) {
    // دوه‌ګونې زرینه کرښه چې کونجونه يې دننه تاوېږي.
    for (final (inset, notch, wd) in const [
      (2.2, 3.6, 0.42),
      (3.1, 3.6, 0.14),
    ]) {
      b.foilLine(
        _notched(const Rect.fromLTWH(0, 0, _w, _h).deflate(inset), notch),
        wd,
      );
    }
    for (final (x, y) in const [
      (4.1, 4.1),
      (_w - 4.1, 4.1),
      (4.1, _h - 4.1),
      (_w - 4.1, _h - 4.1),
    ]) {
      b.octagram(
        Offset(x, y),
        0.95,
        Paint()..shader = b.foilShader(const Rect.fromLTWH(0, 0, _w, _h)),
      );
    }
  }

  Path _notched(Rect r, double n) => Path()
    ..moveTo(r.left + n, r.top)
    ..lineTo(r.right - n, r.top)
    ..arcToPoint(
      Offset(r.right, r.top + n),
      radius: Radius.circular(n),
      clockwise: false,
    )
    ..lineTo(r.right, r.bottom - n)
    ..arcToPoint(
      Offset(r.right - n, r.bottom),
      radius: Radius.circular(n),
      clockwise: false,
    )
    ..lineTo(r.left + n, r.bottom)
    ..arcToPoint(
      Offset(r.left, r.bottom - n),
      radius: Radius.circular(n),
      clockwise: false,
    )
    ..lineTo(r.left, r.top + n)
    ..arcToPoint(
      Offset(r.left + n, r.top),
      radius: Radius.circular(n),
      clockwise: false,
    )
    ..close();

  void _heritageFront(_Brush b, Rect? photo, Rect? qr) {
    final c = photo?.center ?? const Offset(_w / 2, 32);
    _heritageGround(b, c);
    if (photo != null) {
      final r = photo.shortestSide / 2;
      b.guilloche(
        c,
        r + 1.2,
        r + 6.2,
        Color(b.p.metalFlat).withValues(alpha: 0.42),
      );
      b.shadow(
        Path()..addOval(Rect.fromCircle(center: c, radius: r + 1.4)),
        blur: 3,
        dy: 1.2,
        alpha: 0.6,
      );
      b.canvas.drawCircle(
        c,
        r + 1.5,
        Paint()..shader = b.foilShader(photo.inflate(1.5)),
      );
      b.canvas.drawCircle(c, r + 0.62, Paint()..color = Color(b.p.deep));
      b.canvas.drawCircle(
        c,
        r + 0.3,
        Paint()..shader = b.foilShader(photo.inflate(1.5)),
      );
    }
    _heritageBorder(b);
    _divider(b, 63.8, 13);
    if (qr != null) _qrPlate(b, qr);
  }

  void _heritageBack(_Brush b, Rect? qr) {
    final c = qr?.center ?? const Offset(_w / 2, 34);
    _heritageGround(b, c);
    if (qr != null) {
      b.guilloche(
        c,
        qr.width * 0.62,
        qr.width * 0.62 + 4,
        Color(b.p.metalFlat).withValues(alpha: 0.32),
      );
      _qrPlate(b, qr);
    }
    _heritageBorder(b);
    _divider(b, 51.6, 15);
  }

  /// زرینه بېلوونکې کرښه، منځ کې يې ستوری.
  void _divider(_Brush b, double y, double half) {
    for (final s in const [-1.0, 1.0]) {
      b.canvas.drawRect(
        Rect.fromLTRB(
          _w / 2 + (s < 0 ? -half : 2.0),
          y - 0.09,
          _w / 2 + (s < 0 ? -2.0 : half),
          y + 0.09,
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(_w / 2 + s * 2, 0),
            Offset(_w / 2 + s * half, 0),
            [Color(b.p.metalFlat), Color(b.p.metalFlat).withValues(alpha: 0)],
          ),
      );
    }
    b.octagram(
      Offset(_w / 2, y),
      0.95,
      Paint()
        ..shader = b.foilShader(
          Rect.fromCenter(center: Offset(_w / 2, y), width: 6, height: 6),
        ),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  ۳. عصري — د کارمند کارت (پرې شوي کاغذونه)
  // ═══════════════════════════════════════════════════════

  void _modernFront(_Brush b, Rect? photo, Rect? qr) {
    b.canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, _h),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 30),
          const Offset(_w, _h),
          const [Color(0xFFFFFFFF), Color(0xFFF3F5F9)],
        ),
    );
    b.dots(
      const Rect.fromLTWH(40, 74, 12, 8),
      1.9,
      Color(b.p.main).withValues(alpha: 0.13),
    );
    _paper(b, const [
      [(0.0, 51.5), (_w, 33.5)],
      [(0.0, 46.0), (_w, 31.0)],
      [(0.0, 39.0), (_w, 29.5)],
    ]);
    b.glow(
      const Offset(12, 8),
      34,
      Color(b.p.bright),
      0.45,
      clip: _slab(39, 29.5),
    );
    b.rings(
      const Offset(4, 4),
      const [9, 13, 17, 21, 25],
      Colors.white.withValues(alpha: 0.1),
      0.22,
      clip: _slab(39, 29.5),
    );
    if (photo != null) _squareFrame(b, photo);
    if (qr != null) _qrPlate(b, qr);
    b.canvas.drawRect(
      const Rect.fromLTRB(0, 83.4, _w, _h),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(_w, 0),
          Offset.zero,
          [Color(b.p.deep), Color(b.p.main), Color(b.p.bright)],
          [0, 0.6, 1],
        ),
    );
    b.foilLine(
      Path()
        ..moveTo(0, 83.4)
        ..lineTo(_w, 83.4),
      0.36,
    );
  }

  Path _slab(double left, double right) => Path()
    ..moveTo(0, -1)
    ..lineTo(_w, -1)
    ..lineTo(_w, right)
    ..lineTo(0, left)
    ..close();

  void _paper(_Brush b, List<List<(double, double)>> edges) {
    final fills = [
      [b.foil[2], b.foil[1], b.foil[2]],
      [Color(b.p.bright), Color(b.p.bright), Color(b.p.main)],
      [Color(b.p.main), Color(b.p.main), Color(b.p.deep)],
    ];
    for (final (i, e) in edges.indexed) {
      final path = _slab(e[0].$2, e[1].$2);
      b.shadow(path, blur: 1.8, dy: 1.0, alpha: 0.34);
      b.canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, e[0].$2),
            const Offset(_w, 0),
            fills[i],
            const [0, 0.45, 1],
          ),
      );
    }
  }

  void _squareFrame(_Brush b, Rect photo) {
    RRect box(double g) =>
        RRect.fromRectAndRadius(photo.inflate(g), Radius.circular(3.2 + g));
    b.shadow(Path()..addRRect(box(1.1)), blur: 2.8, dy: 1.6, alpha: 0.42);
    b.canvas.drawRRect(box(1.1), Paint()..color = Colors.white);
    b.canvas.drawRRect(
      box(0.36),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.3
        ..shader = b.foilShader(photo),
    );
  }

  void _modernBack(_Brush b, Rect? qr) {
    b.canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, _h),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(_w, 0),
          const Offset(0, _h),
          [Color(b.p.main), Color(b.p.deep)],
          [0, 0.75],
        ),
    );
    b.glow(const Offset(6, 10), 44, Color(b.p.bright), 0.4);
    b.rings(
      const Offset(4, 4),
      const [10, 15, 20, 25, 30, 35],
      Colors.white.withValues(alpha: 0.07),
      0.24,
    );
    // ښکتنۍ سپینه پاڼه
    final sheet = Path()
      ..moveTo(0, 50.5)
      ..lineTo(_w, 42.5)
      ..lineTo(_w, _h + 1)
      ..lineTo(0, _h + 1)
      ..close();
    final accent = Path()
      ..moveTo(0, 47.2)
      ..lineTo(_w, 41.2)
      ..lineTo(_w, _h)
      ..lineTo(0, _h)
      ..close();
    b.shadow(accent, blur: 1.8, dy: -0.8, alpha: 0.35);
    b.canvas.drawPath(
      accent,
      Paint()..shader = b.foilShader(const Rect.fromLTWH(0, 40, _w, 10)),
    );
    b.shadow(sheet, blur: 1.4, dy: -0.6, alpha: 0.3);
    b.canvas.drawPath(sheet, Paint()..color = Colors.white);
    b.canvas.save();
    b.canvas.clipPath(sheet);
    b.dots(
      const Rect.fromLTWH(41.5, 71, 10.5, 11),
      1.9,
      Color(b.p.main).withValues(alpha: 0.12),
    );
    b.canvas.restore();
    if (qr != null) _qrPlate(b, qr);
    b.canvas.drawRect(
      const Rect.fromLTRB(0, 83.4, _w, _h),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(_w, 0),
          Offset.zero,
          [Color(b.p.deep), Color(b.p.main), Color(b.p.bright)],
          [0, 0.6, 1],
        ),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  ګډې برخې
  // ═══════════════════════════════════════════════════════

  /// د QR سپین تخته — سیوری او زرین کونجونه.
  void _qrPlate(_Brush b, Rect qr, {bool corners = true}) {
    final side = qr.shortestSide;
    final box = Rect.fromCenter(center: qr.center, width: side, height: side);
    final r = side * 0.075;
    RRect rr(double g) =>
        RRect.fromRectAndRadius(box.inflate(g), Radius.circular(r + g));
    b.shadow(Path()..addRRect(rr(0.8)), blur: 2.2, dy: 1.0, alpha: 0.36);
    b.canvas.drawRRect(rr(0.8), Paint()..color = Colors.white);
    if (!corners || side < 18) return;
    // کونجونه: څلور زرین قوسونه
    const g = 1.9;
    final o = box.inflate(g);
    final len = side * 0.2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.5
      ..shader = b.foilShader(o);
    for (final (cx, cy, sx, sy) in [
      (o.left, o.top, 1.0, 1.0),
      (o.right, o.top, -1.0, 1.0),
      (o.left, o.bottom, 1.0, -1.0),
      (o.right, o.bottom, -1.0, -1.0),
    ]) {
      final k = r + g;
      b.canvas.drawPath(
        Path()
          ..moveTo(cx, cy + sy * (k + len))
          ..lineTo(cx, cy + sy * k)
          ..quadraticBezierTo(cx, cy, cx + sx * k, cy)
          ..lineTo(cx + sx * (k + len), cy),
        paint,
      );
    }
  }

  /// د لوګو ځای: سپین قرص له زرینې کړۍ سره؛ که لوګو نه وي، نښان.
  void _logoSeat(_Brush b, Rect r) {
    final c = r.center;
    final rad = r.shortestSide / 2;
    if (!emblem) {
      b.shadow(
        Path()..addOval(Rect.fromCircle(center: c, radius: rad + 0.7)),
        blur: 1.2,
        dy: 0.5,
        alpha: 0.35,
      );
      b.canvas.drawCircle(
        c,
        rad + 0.75,
        Paint()..shader = b.foilShader(r.inflate(1)),
      );
      b.canvas.drawCircle(c, rad + 0.4, Paint()..color = Colors.white);
      return;
    }
    final foil = b.foilShader(r.inflate(0.5));
    // پر روښانه کارت زرین نښان خپل رنګه قرص غواړي، که نه ورک دی.
    if (_lightStyles.contains(layout.art?.style) &&
        !_logoOnColour.contains(layout.art?.style)) {
      b.canvas.drawCircle(
        c,
        rad * 1.06,
        Paint()
          ..shader = ui.Gradient.linear(r.topRight, r.bottomLeft, [
            Color(b.p.main),
            Color(b.p.deep),
          ]),
      );
    }
    b.canvas.drawCircle(
      c,
      rad,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rad * 0.075
        ..shader = foil,
    );
    b.canvas.drawCircle(
      c,
      rad * 0.86,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rad * 0.028
        ..shader = foil,
    );
    // خلاص کتاب، او پر سر يې ستوری
    b.canvas.save();
    b.canvas.translate(c.dx, c.dy);
    b.canvas.scale(rad);
    b.canvas.drawPath(
      svgPath(
        'M 0 0.08 C -0.12 -0.06 -0.34 -0.1 -0.58 -0.04 L -0.58 0.42 '
        'C -0.34 0.36 -0.12 0.4 0 0.54 C 0.12 0.4 0.34 0.36 0.58 0.42 '
        'L 0.58 -0.04 C 0.34 -0.1 0.12 -0.06 0 0.08 Z',
      ),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-0.6, -0.1),
          const Offset(0.6, 0.5),
          b.foil,
          const [0, 0.25, 0.5, 0.75, 1],
        ),
    );
    b.canvas.drawPath(
      svgPath(
        'M 0 0.13 L 0 0.5 M -0.46 0.08 C -0.3 0.05 -0.2 0.08 -0.1 0.15 '
        'M 0.46 0.08 C 0.3 0.05 0.2 0.08 0.1 0.15 '
        'M -0.46 0.22 C -0.3 0.19 -0.2 0.22 -0.1 0.29 '
        'M 0.46 0.22 C 0.3 0.19 0.2 0.22 0.1 0.29',
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.045
        ..color = Color(b.p.deep).withValues(alpha: 0.75),
    );
    b.canvas.restore();
    // پر روښانه کارتونو د کتاب پر سر ساده لمر؛ پر نورو ستوری.
    if (_lightStyles.contains(layout.art?.style)) {
      final sun = Offset(c.dx, c.dy - rad * 0.36);
      b.canvas.drawCircle(sun, rad * 0.13, Paint()..shader = foil);
      for (var i = 0; i < 7; i++) {
        final a = math.pi + i * math.pi / 6;
        final d = Offset(math.cos(a), math.sin(a));
        b.canvas.drawLine(
          sun + d * (rad * 0.2),
          sun + d * (rad * (i.isEven ? 0.34 : 0.29)),
          Paint()
            ..strokeWidth = rad * 0.045
            ..strokeCap = StrokeCap.round
            ..shader = foil,
        );
      }
    } else {
      b.octagram(
        Offset(c.dx, c.dy - rad * 0.4),
        rad * 0.2,
        Paint()..shader = foil,
      );
    }
  }

  /// **د چاپ انځور** — هماغه رسم، د کارت په ۶۰۰ DPI (۱۲۷۶ × ۲۰۲۲).
  ///
  /// RGBA بایټونه بېرته ورکوي؛ متن پکې نشته، نو یو انځور د ټولې ډلې لپاره
  /// بس دی.
  static Future<({Uint8List rgba, int width, int height})> rasterize(
    CardLayout layout, {
    required bool emblem,
    String micro = '',
    int width = 1276,
  }) async {
    final height = (width * _h / _w).round();
    final recorder = ui.PictureRecorder();
    CardArtPainter(
      layout,
      emblem: emblem,
      micro: micro,
    ).paint(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    final data = await image.toByteData();
    image.dispose();
    return (rgba: data!.buffer.asUint8List(), width: width, height: height);
  }
}

/// د رسم وسایل — ټول په ملي‌متر.
class _Brush {
  final Canvas canvas;
  final CardPalette p;
  _Brush(this.canvas, this.p);

  List<Color> get foil => p.foil;

  ui.Shader foilShader(Rect r) => ui.Gradient.linear(
    r.topRight,
    r.bottomLeft,
    foil,
    const [0, 0.28, 0.5, 0.72, 1],
  );

  void fill(Color c) => canvas.drawRect(
    const Rect.fromLTWH(-1, -1, _w + 2, _h + 2),
    Paint()..color = c,
  );

  void shadow(
    Path path, {
    required double blur,
    required double dy,
    required double alpha,
  }) => canvas.drawPath(
    path.shift(Offset(0, dy)),
    Paint()
      ..color = Color.lerp(
        Color(p.deep),
        Colors.black,
        0.45,
      )!.withValues(alpha: alpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
  );

  void glow(Offset c, double r, Color color, double alpha, {Path? clip}) {
    canvas.save();
    if (clip != null) canvas.clipPath(clip);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.35),
            color.withValues(alpha: 0),
          ],
          const [0, 0.5, 1],
        ),
    );
    canvas.restore();
  }

  void foilLine(Path path, double width) => canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(_w, 22),
        foil,
        const [0, 0.28, 0.5, 0.72, 1],
        TileMode.mirror,
      ),
  );

  static Path _star(Offset c, double r) {
    final path = Path();
    // د {8/3} ستوري داخلي وړانګه — چې څوکې يې مربعي پاتې شي.
    final inner = r * math.sqrt(2 - math.sqrt2);
    for (var i = 0; i < 16; i++) {
      final a = i * math.pi / 8;
      final rr = i.isEven ? r : inner;
      final o = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    return path..close();
  }

  void octagram(Offset c, double r, Paint paint) =>
      canvas.drawPath(_star(c, r), paint);

  /// **ستوری او صلیب** — د هرات او بلخ د کاشیو نقش. د هر ستوري څوکې د
  /// ګاونډي ستوري له څوکو سره نښلي، نو تر منځ يې صلیبونه پخپله جوړېږي.
  void stars(
    Rect area,
    double pitch,
    Color color,
    double width, {
    (Offset, double)? fade,
  }) {
    final r = pitch / 2;
    final path = Path();
    final cx = area.center.dx;
    final top = area.top;
    final nx = (area.width / pitch / 2).ceil() + 1;
    final ny = (area.height / pitch).ceil() + 1;
    for (var j = 0; j <= ny; j++) {
      for (var i = -nx; i <= nx; i++) {
        final c = Offset(cx + i * pitch, top + j * pitch);
        path.addPath(_star(c, r), Offset.zero);
        // داخلي اتۀ‌مخی
        for (var k = 0; k < 8; k++) {
          final a = math.pi / 8 + k * math.pi / 4;
          final o = c + Offset(math.cos(a), math.sin(a)) * (r * 0.42);
          k == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        path.close();
      }
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round;
    if (fade == null) {
      paint.color = color;
    } else {
      paint.shader = ui.Gradient.radial(
        fade.$1,
        fade.$2,
        [
          color,
          color.withValues(alpha: color.a * 0.75),
          color.withValues(alpha: 0.012),
        ],
        const [0, 0.5, 1],
      );
    }
    canvas.save();
    canvas.clipRect(area);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  /// **ګیلوش** — د بانکنوټ نازکې کرښې، د دوو څپو تر منځ.
  void guilloche(Offset c, double r1, double r2, Color color) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.075
      ..color = color;
    const lines = 16;
    for (var l = 0; l < lines; l++) {
      final path = Path();
      final phase = l / lines * 2 * math.pi;
      for (var i = 0; i <= 360; i++) {
        final a = i * math.pi / 180;
        final mid = (r1 + r2) / 2;
        final amp = (r2 - r1) / 2;
        final rr = mid + amp * math.sin(a * 12 + phase) * math.cos(a * 4);
        final o = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path..close(), paint);
    }
  }

  void dots(Rect area, double step, Color color) {
    final paint = Paint()..color = color;
    for (var y = area.top; y <= area.bottom; y += step) {
      for (var x = area.left; x <= area.right; x += step) {
        canvas.drawCircle(Offset(x, y), 0.24, paint);
      }
    }
  }

  void rings(
    Offset c,
    List<double> radii,
    Color color,
    double width, {
    Path? clip,
  }) {
    canvas.save();
    if (clip != null) canvas.clipPath(clip);
    for (final r in radii) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * r / 4
          ..color = color,
      );
    }
    canvas.restore();
  }
}
