part of 'card_art.dart';

/// ═══════════════════════════════════════════════════════════
///  **روښانه کارتونه — ساده، او له ارام امنیتي نقش سره.**
///
///  **ساده** (بې نقشه): سپینه پاڼه، یو رنګ، پاک چوکاټ.
///
///   • `plainTop` (شاګرد) — پورته رنګه برخه، انځور پرې ناست.
///   • `plainSide` (استاد) — د څنډې رنګه پټه.
///   • `plainBase` (کارمند) — ګرد انځور، ښکته رنګه برخه.
///
///  **امنیتي نقش:** لکه د بانکي نوټ — نرۍ کرښې چې له فورمولې راځي
///  (guilloche)، د ښوونځي په نوم مایکرو لیک، ځلنده تار، هولوګرام.
///
///   • `diploma` (شاګرد)، `banknote` (استاد)، `passport` (کارمند).
///
///  **نقش شالید دی، نه موضوع.** په یوه کارت کې یو نقش بس دی: د انځور
///  چوکاټ، د معلوماتو شا او ښکته پټه پاک پاتې کېږي، او کرښې د متن خوا ته
///  ورو ورو ورکېږي.
/// ═══════════════════════════════════════════════════════════

/// درنې منحنيګانې یو ځل حسابېږي — لیست ښايي لسګونه کارتونه ولري.
final Map<String, Path> _geometry = {};

Path _cached(String key, Path Function() make) =>
    _geometry.putIfAbsent(key, make);

double _cos(double a) => math.cos(a);
double _sin(double a) => math.sin(a);

/// **ګیلوش ګل:** کرښې د [inner] او [outer] پولو تر منځ څپې وهي؛ هره کرښه
/// لږ وروسته پیلېږي، نو ټولې یو له بل سره اوبدل کېږي.
Path _weave({
  required double Function(double a) inner,
  required double Function(double a) outer,
  required int waves,
  required int lines,
  int steps = 720,
}) {
  final path = Path();
  for (var l = 0; l < lines; l++) {
    final phase = 2 * math.pi * l / lines;
    for (var i = 0; i <= steps; i++) {
      final a = 2 * math.pi * i / steps;
      final t = 0.5 + 0.5 * _sin(waves * a + phase);
      final r = inner(a) * (1 - t) + outer(a) * t;
      final x = _cos(a) * r;
      final y = _sin(a) * r;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    path.close();
  }
  return path;
}

/// د ټولې پاڼې څپې — کرښې کله نږدې کله لرې کېږي، نو پاڼه د ورېښمو په
/// څېر ښکاري.
Path _silk({
  required double step,
  required double amp,
  double drift = 0.075,
  double lean = 0,
}) {
  final path = Path();
  final n = ((_h + amp * 6) / step).ceil();
  for (var k = 0; k < n; k++) {
    final y0 = -amp * 3 + k * step;
    for (var x = -1.0; x <= _w + 1; x += 0.35) {
      final y =
          y0 +
          lean * x +
          amp * _sin(x * 0.135 + k * drift) +
          amp * 0.62 * _sin(x * 0.29 - k * drift * 1.7) +
          amp * 0.3 * _sin(x * 0.052 + k * drift * 0.6);
      x == -1.0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
  }
  return path;
}

/// د ګوتې نښې په څېر تړلې کرښې — له مرکزه بهر ته، هره یوه لږ کږه.
Path _contours({required int rings, required double step, double seed = 0}) {
  final path = Path();
  for (var k = 1; k <= rings; k++) {
    final base = k * step;
    for (var i = 0; i <= 240; i++) {
      final a = 2 * math.pi * i / 240;
      final r =
          base *
          (1 +
              0.10 * _sin(3 * a + seed + k * 0.055) +
              0.07 * _sin(5 * a - seed * 2 + k * 0.03) +
              0.04 * _cos(2 * a + k * 0.09));
      final x = _cos(a) * r;
      final y = _sin(a) * r * 1.12;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    path.close();
  }
  return path;
}

/// **برجسته انځور له کرښو:** برابرې افقي کرښې د کتاب پر سر پورته ځي، نو
/// کتاب له کاغذه راوتلی ښکاري — بې له دې چې څنډه يې کښل شوې وي.
Path _reliefBook(double r) {
  const n = 120;
  final book = svgPath(
    'M 0 -0.30 C -0.16 -0.46 -0.42 -0.52 -0.72 -0.44 L -0.72 0.34 '
    'C -0.42 0.26 -0.16 0.32 0 0.48 C 0.16 0.32 0.42 0.26 0.72 0.34 '
    'L 0.72 -0.44 C 0.42 -0.52 0.16 -0.46 0 -0.30 Z',
  );
  var map = Float32List(n * n);
  for (var j = 0; j < n; j++) {
    for (var i = 0; i < n; i++) {
      final x = (i + 0.5) / n * 2 - 1;
      final y = (j + 0.5) / n * 2 - 1;
      // د کتاب منځنۍ کرښه ژوره ده.
      if (book.contains(Offset(x, y))) {
        map[j * n + i] = 0.55 + 0.45 * math.min(1, x.abs() / 0.34);
      }
    }
  }
  for (var pass = 0; pass < 3; pass++) {
    final next = Float32List(n * n);
    for (var j = 0; j < n; j++) {
      for (var i = 0; i < n; i++) {
        var sum = 0.0;
        for (var dj = -1; dj <= 1; dj++) {
          for (var di = -1; di <= 1; di++) {
            final y = (j + dj).clamp(0, n - 1);
            final x = (i + di).clamp(0, n - 1);
            sum += map[y * n + x];
          }
        }
        next[j * n + i] = sum / 9;
      }
    }
    map = next;
  }
  final path = Path();
  const step = 0.052;
  for (var y = -1.0; y <= 1.0; y += step) {
    final half = math.sqrt(math.max(0, 1 - y * y));
    if (half < 0.05) continue;
    var first = true;
    for (var x = -half; x <= half; x += 0.012) {
      final i = ((x + 1) / 2 * n).floor().clamp(0, n - 1);
      final j = ((y + 1) / 2 * n).floor().clamp(0, n - 1);
      final dy = -map[j * n + i] * step * 1.9;
      first
          ? path.moveTo(x * r, (y + dy) * r)
          : path.lineTo(x * r, (y + dy) * r);
      first = false;
    }
  }
  return path;
}

extension _Security on CardArtPainter {
  // ═══════════════════════════════════════════════════════
  //  وسایل
  // ═══════════════════════════════════════════════════════

  /// د کرښو قلم — رنګ له یوه بل ته اوړي، او هر ځای خپل زور لري ([fade]
  /// د هر رنګ لپاره یو ضریب) چې د متن شا ته کرښې ورکې شي.
  Paint _iris(
    List<int> colors,
    double alpha,
    double width, {
    Offset from = Offset.zero,
    Offset to = const Offset(_w, _h),
    List<double>? fade,
  }) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..shader = ui.Gradient.linear(
      from,
      to,
      [
        for (final (i, c) in colors.indexed)
          Color(c).withValues(alpha: alpha * (fade?[i] ?? 1)),
      ],
      [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)],
    );

  /// روښانه پاڼه: سپین منځ، او څنډې يې نرم رنګونه.
  void _paperGround(_Brush b, List<(Offset, double, int, double)> tints) {
    b.fill(const Color(0xFFFDFEFF));
    for (final (c, r, color, alpha) in tints) {
      b.glow(c, r, Color(color), alpha);
    }
  }

  void _at(_Brush b, Offset c, void Function() draw) {
    b.canvas.save();
    b.canvas.translate(c.dx, c.dy);
    draw();
    b.canvas.restore();
  }

  /// **یو ګل** — د کارت یوازینی نقش؛ له کونجه نیم راوځي.
  void _rosette(
    _Brush b,
    Offset c,
    double r, {
    required List<int> colors,
    double alpha = 0.17,
  }) {
    final key = 'ros-${r.toStringAsFixed(2)}';
    final lace = _cached(
      '$key-lace',
      () => _weave(
        inner: (a) => r * (0.80 + 0.030 * _cos(24 * a)),
        outer: (a) => r * (0.965 + 0.035 * _cos(24 * a)),
        waves: 48,
        lines: 6,
        steps: 1440,
      ),
    );
    final petals = _cached(
      '$key-petals',
      () => _weave(
        inner: (a) => r * (0.30 + 0.05 * _cos(12 * a)),
        outer: (a) => r * (0.83 + 0.045 * _cos(12 * a)),
        waves: 12,
        lines: 16,
        steps: 1080,
      ),
    );
    _at(b, c, () {
      final pen = _iris(
        colors,
        alpha,
        0.075,
        from: Offset(-r, -r),
        to: Offset(r, r),
      );
      b.canvas.drawPath(lace, pen);
      b.canvas.drawPath(petals, pen);
    });
  }

  /// **مایکرو لیک** — له لرې یوه نرۍ کرښه، تر ذره‌بین لاندې د ښوونځي نوم.
  void _micro(_Brush b, double y, double x0, double x1, Color color) {
    final word = micro.trim().isEmpty ? tr('پېژندپاڼه') : micro.trim();
    const em = 40.0;
    const mm = 0.72;
    final tp = TextPainter(
      text: TextSpan(
        text: List.filled(2 + 400 ~/ (word.length + 3), word).join('  •  '),
        style: TextStyle(
          fontFamily: 'Vazirmatn',
          fontFamilyFallback: const ['NotoNaskhArabic'],
          fontSize: em,
          height: 1,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    b.canvas.save();
    b.canvas.clipRect(Rect.fromLTRB(x0, y - 1, x1, y + 1));
    b.canvas.translate(x1, y);
    b.canvas.scale(mm / em);
    tp.paint(b.canvas, Offset(-tp.width, -tp.height / 2));
    b.canvas.restore();
    tp.dispose();
  }

  /// د انځور چوکاټ — نرم سیوری، سپینه حاشیه، یوه نرۍ کرښه. نقش نه لري.
  void _portrait(_Brush b, Rect photo, double radius, {bool line = true}) {
    RRect box(double g) =>
        RRect.fromRectAndRadius(photo.inflate(g), Radius.circular(radius + g));
    b.shadow(Path()..addRRect(box(1.1)), blur: 1.9, dy: 0.8, alpha: 0.26);
    b.canvas.drawRRect(box(1.1), Paint()..color = Colors.white);
    if (!line) return;
    b.canvas.drawRRect(
      box(0.55),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.22
        ..color = Color(b.p.main),
    );
  }

  /// **ځلنده امنیتي تار** — لکه د نوټ دننه: یو ځای راوځي، بل ځای پټېږي.
  void _thread(_Brush b, double x, {double width = 0.8}) {
    b.canvas.drawRect(
      Rect.fromLTWH(x, 0, width, _h),
      Paint()..color = Color(b.p.main).withValues(alpha: 0.10),
    );
    const len = 4.3;
    const gap = 2.8;
    for (var y = -1.6; y < _h; y += len + gap) {
      final r = Rect.fromLTWH(x, y, width, len);
      b.canvas.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.linear(
            r.topLeft,
            r.bottomRight,
            b.foil,
            const [0, 0.28, 0.5, 0.72, 1],
          ),
      );
      b.canvas.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.linear(
            r.topCenter,
            r.bottomCenter,
            [
              Color(b.p.accent).withValues(alpha: 0.45),
              Color(b.p.accent2).withValues(alpha: 0.05),
              Color(b.p.main).withValues(alpha: 0.45),
            ],
            const [0, 0.5, 1],
          ),
      );
    }
  }

  /// **هولوګرام** — غاښوره مهر چې د رنګین کمان په څېر اوړي، او منځ کې
  /// برجسته کتاب.
  void _hologram(_Brush b, Offset c, double r) {
    double edge(double a) => r * (0.965 + 0.035 * _cos(20 * a));
    Path ring(double Function(double) f) {
      final path = Path();
      for (var i = 0; i <= 480; i++) {
        final a = 2 * math.pi * i / 480;
        final o = c + Offset(_cos(a) * f(a), _sin(a) * f(a));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      return path..close();
    }

    final seal = ring(edge);
    final box = Rect.fromCircle(center: c, radius: r);
    b.shadow(seal, blur: 1.2, dy: 0.5, alpha: 0.24);
    // د فویل رنګونه کږې پټې دي، نه د CD په څېر ګرد.
    b.canvas.drawPath(
      seal,
      Paint()
        ..shader = ui.Gradient.linear(
          box.topRight,
          c + Offset(-r * 0.35, r * 0.35),
          const [
            Color(0xFFBFE6FF),
            Color(0xFFE2D2FF),
            Color(0xFFFFD0E6),
            Color(0xFFFFEBC2),
            Color(0xFFCFF7DC),
            Color(0xFFBDF1F2),
          ],
          const [0, 0.2, 0.4, 0.6, 0.8, 1],
          TileMode.mirror,
        ),
    );
    b.canvas.save();
    b.canvas.clipPath(seal);
    for (final (at, wd) in const [(-0.62, 0.20), (0.1, 0.12), (0.7, 0.26)]) {
      final x = c.dx + r * at;
      b.canvas.drawPath(
        Path()
          ..moveTo(x + r * 0.7, c.dy - r)
          ..lineTo(x + r * (0.7 + wd), c.dy - r)
          ..lineTo(x + r * (wd - 0.7), c.dy + r)
          ..lineTo(x - r * 0.7, c.dy + r)
          ..close(),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.3),
      );
    }
    b.canvas.restore();
    final net = _cached(
      'holo-$r',
      () => _weave(
        inner: (a) => r * 0.70,
        outer: (a) => r * (0.90 + 0.03 * _cos(20 * a)),
        waves: 20,
        lines: 8,
        steps: 960,
      ),
    );
    final book = _cached('book-${r * 0.68}', () => _reliefBook(r * 0.68));
    _at(b, c, () {
      final pen = _iris(
        [b.p.main, b.p.accent2, b.p.accent],
        0.8,
        0.085,
        from: Offset(-r, -r),
        to: Offset(r, r),
      );
      b.canvas.drawPath(net, pen);
      b.canvas.drawPath(book, pen);
    });
    b.canvas.drawPath(
      ring((a) => edge(a) - 0.12),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.24
        ..shader = b.foilShader(box),
    );
  }

  // ═══════════════════════════════════════════════════════
  //  ۴. ساده — بې نقشه
  // ═══════════════════════════════════════════════════════

  Paint _solid(_Brush b, Rect r) => Paint()
    ..shader = ui.Gradient.linear(r.topRight, r.bottomLeft, [
      Color(b.p.main),
      Color.lerp(Color(b.p.main), Color(b.p.deep), 0.55)!,
    ]);

  void _bar(_Brush b, Rect r) => b.canvas.drawRect(r, _solid(b, r));

  void _plainTop(_Brush b, Rect? photo, double radius, Rect? qr, bool back) {
    b.fill(const Color(0xFFFFFFFF));
    _bar(b, Rect.fromLTRB(0, 0, _w, back ? 11.4 : 29));
    _bar(b, const Rect.fromLTRB(0, 84, _w, _h));
    if (photo != null) _portrait(b, photo, radius, line: false);
    if (qr != null) _qrPlate(b, qr, corners: false);
  }

  void _plainSide(_Brush b, Rect? photo, double radius, Rect? qr, bool back) {
    b.fill(const Color(0xFFFFFFFF));
    // پټه پر شا مخ بلې خوا ته ده — لکه کتاب چې واړوې.
    final x = back ? 0.0 : _w - 3.4;
    _bar(b, Rect.fromLTRB(x, 0, x + 3.4, _h));
    if (photo != null) _portrait(b, photo, radius, line: false);
    if (qr != null) _qrPlate(b, qr, corners: false);
  }

  void _plainBase(_Brush b, Rect? photo, double radius, Rect? qr, bool back) {
    b.fill(const Color(0xFFFFFFFF));
    _bar(b, Rect.fromLTRB(0, back ? 66 : 61, _w, _h));
    if (photo != null) _portrait(b, photo, radius);
    if (qr != null) _qrPlate(b, qr, corners: false);
  }

  // ═══════════════════════════════════════════════════════
  //  ۵. سند — شاګرد
  // ═══════════════════════════════════════════════════════

  void _diploma(_Brush b, Rect? photo, double radius, Rect? qr) {
    final p = b.p;
    _paperGround(b, [
      (const Offset(0, 0), 44, p.bright, 0.24),
      (const Offset(_w, _h), 40, p.accent, 0.10),
    ]);
    b.canvas.drawPath(
      _cached('silk-diploma', () => _silk(step: 1.05, amp: 2.4)),
      _iris(
        [p.main, p.accent, p.main, p.main],
        0.15,
        0.075,
        to: const Offset(12, _h),
        fade: const [1, 0.7, 0.18, 0.3],
      ),
    );
    _rosette(b, const Offset(2, 13), 17, colors: [p.main, p.accent]);
    _bar(b, const Rect.fromLTRB(0, 0, _w, 1.5));
    _bar(b, const Rect.fromLTRB(0, 83.4, _w, _h));
    _micro(b, 82.6, 0, _w, Color(p.main).withValues(alpha: 0.6));
    if (photo != null) _portrait(b, photo, radius);
    if (qr != null) _qrPlate(b, qr);
  }

  // ═══════════════════════════════════════════════════════
  //  ۶. بانکنوټ — استاد
  // ═══════════════════════════════════════════════════════

  void _banknote(
    _Brush b,
    Rect? photo,
    double radius,
    Rect? qr, {
    required bool back,
  }) {
    final p = b.p;
    double fx(double x) => back ? _w - x : x;
    _paperGround(b, [
      (Offset(fx(0), 6), 44, p.bright, 0.24),
      (Offset(fx(_w), _h), 44, p.accent, 0.15),
    ]);
    b.canvas.drawPath(
      _cached(
        'silk-note',
        () => _silk(step: 0.95, amp: 1.6, drift: 0.1, lean: 0.26),
      ),
      _iris(
        [p.main, p.main, p.accent],
        0.15,
        0.07,
        from: Offset(fx(0), 0),
        to: Offset(fx(_w), _h * 0.8),
        fade: const [1, 0.35, 0.3],
      ),
    );
    _rosette(b, Offset(fx(_w - 2), _h - 2), 17, colors: [p.accent, p.main]);
    _micro(b, 82.6, 0, _w, Color(p.main).withValues(alpha: 0.6));
    if (photo != null) _portrait(b, photo, radius);
    _thread(b, back ? _w - 3.7 : 2.9);
    if (qr != null) _qrPlate(b, qr);
  }

  // ═══════════════════════════════════════════════════════
  //  ۷. پاسپورټ — کارمند
  // ═══════════════════════════════════════════════════════

  void _passport(
    _Brush b,
    Rect? photo,
    double radius,
    Rect? qr, {
    required bool back,
  }) {
    final p = b.p;
    final head = back ? 10.4 : 12.8;
    _paperGround(b, [
      (const Offset(0, 40), 44, p.accent, 0.12),
      (const Offset(_w, _h), 40, p.bright, 0.18),
    ]);
    // یوازې یوه کورنۍ کرښې، له یوه کونجه — د بل خوا ته ورکېږي.
    _at(b, Offset(back ? 46 : 12, 70), () {
      b.canvas.drawPath(
        _cached('contours', () => _contours(rings: 46, step: 1.15, seed: 0.7)),
        _iris(
          [p.main, p.accent, p.main],
          0.16,
          0.075,
          from: const Offset(0, 16),
          to: const Offset(0, -58),
          fade: const [1, 0.5, 0.12],
        ),
      );
    });
    final top = Rect.fromLTRB(0, 0, _w, head);
    _bar(b, top);
    _bar(b, const Rect.fromLTRB(0, 83.4, _w, _h));
    _micro(b, 82.6, 0, _w, Color(p.main).withValues(alpha: 0.6));
    if (photo != null) _portrait(b, photo, radius);
    if (qr != null) _qrPlate(b, qr);
    if (!back) _hologram(b, const Offset(15.2, 69), 7);
  }
}
