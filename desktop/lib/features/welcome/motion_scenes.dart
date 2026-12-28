import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/qr_token.dart';
import '../id_cards/card_canvas.dart';
import '../id_cards/card_templates.dart';
import 'motion_stage.dart';

/// د معرفي ټولې صحنې، په روانه ژبه.
List<MotionScene> motionScenes() => [
  MotionScene(
    title: tr('حاضري په یوه سکین'),
    text: tr(
      'کارت سکینر ته ونیسئ — پاتې کار د پروګرام دی. د غیرحاضر شاګرد پلار ته خبر ځي.',
    ),
    build: (_, t) => _Attendance(t),
  ),
  MotionScene(
    title: tr('کور هر چېرته وي، خبر ورته رسېږي'),
    text: tr(
      'مور او پلار یو ځل سکین کوي — بیا حاضري، نمرې او اعلانونه په خپل تلیفون ګوري.',
    ),
    build: (_, t) => _Families(t),
  ),
  MotionScene(
    title: tr('مهالویش بې ټکره'),
    text: tr(
      'یو استاد په دوو ټولګیو کې؟ پروګرام يې سمدلاسه نښه کوي او تش ساعت وړاندې کوي.',
    ),
    build: (_, t) => _Timetable(t),
  ),
  MotionScene(
    title: tr('ازموینې د افغانستان د نصاب سره سمې'),
    text: tr(
      'څلورنیم‌میاشتنۍ ۴۰، کلنۍ ۶۰ — مجموعه، مقام، کامیاب او ناکام پخپله شمېرل کېږي.',
    ),
    build: (_, t) => _Exams(t),
  ),
  MotionScene(
    title: tr('فیسونه، معاشونه او صندوق'),
    text: tr('هره تادیه رسید لري، او د هرې افغانۍ حساب روښانه دی.'),
    build: (_, t) => _Money(t),
  ),
  MotionScene(
    title: tr('مسلکي کارتونه، د چاپ لپاره چمتو'),
    text: tr('شاګرد، استاد او کارمند — دوه مخیز کارتونه، ستاسو په نښان.'),
    build: (_, t) => _Cards(t),
  ),
  MotionScene(
    title: tr('برېښنا لاړه شي، معلومات نه ځي'),
    text: tr(
      'هر ثبت سمدلاسه پر ډیسک لیکل کېږي، او هره ورځ پخپله بیک‌اپ اخیستل کېږي.',
    ),
    build: (_, t) => _Safety(t),
  ),
  MotionScene(
    title: tr('څلور ژبې، درې کلیزونه'),
    text: tr('پښتو، دري، انګلیسي او عربي — په یوه کلیک، له چاپ سره یوځای.'),
    build: (_, t) => _Languages(t),
  ),
];

// ═══════════════════════════════════════════════════════════
//  ګډې ټوټې
// ═══════════════════════════════════════════════════════════

const _ink = Color(0xFF1E1B3A);
const _muted = Color(0xFF7C7A99);
const _line = Color(0xFFE9E8F4);

String _n(num v) => appLocale.num(v);
CalendarSystem get _calendar => activeCalendarSystem ?? CalendarSystem.jalali;

/// سپینه پاڼه، له نرم سیوري سره.
class _Sheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Sheet({required this.child, required this.padding});

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x40080626),
          blurRadius: 30,
          offset: Offset(0, 14),
        ),
      ],
    ),
    child: child,
  );
}

/// د یوې ټوټې نرم راتګ: یو څه پورته خوځېږي او ښکاره کېږي.
class _In extends StatelessWidget {
  final double t;
  final double at;
  final double dy;
  final Widget child;
  const _In(this.t, this.at, {required this.child, this.dy = 14});

  @override
  Widget build(BuildContext context) {
    final v = seg(t, at);
    return Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, dy * (1 - v)), child: child),
    );
  }
}

class _T extends StatelessWidget {
  final String text;
  final double size;
  final FontWeight weight;
  final Color color;
  final TextAlign? align;
  const _T(
    this.text, {
    this.size = 13,
    this.weight = FontWeight.w600,
    this.color = _ink,
    this.align,
  });

  /// اوږده ژباړه کوچنۍ کېږي — نه پرې کېږي.
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: align == TextAlign.center
        ? Alignment.center
        : AlignmentDirectional.centerStart,
    child: Text(
      text,
      maxLines: 1,
      style: TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.5,
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const _Pill(this.text, this.color, {this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: _T(text, size: 11.5, weight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final int index;
  final double size;
  const _Avatar(this.name, this.index, {this.size = 30});

  static const _colors = [
    AppColors.modStudents,
    AppColors.modClasses,
    AppColors.modTimetable,
    AppColors.modTeachers,
    AppColors.modHifz,
  ];

  @override
  Widget build(BuildContext context) {
    final c = _colors[index % _colors.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Text(
        name.characters.first,
        style: TextStyle(
          fontSize: size * 0.44,
          fontWeight: FontWeight.w800,
          color: c,
          height: 1.2,
        ),
      ),
    );
  }
}

List<String> _names() => [
  tr('احمد'),
  tr('یوسف'),
  tr('زبیر'),
  tr('حمزه'),
  tr('بلال'),
];

// ═══════════════════════════════════════════════════════════
//  ۱. حاضري
// ═══════════════════════════════════════════════════════════

class _Attendance extends StatelessWidget {
  final double t;
  const _Attendance(this.t);

  /// (شاګرد، د سکین شېبه، رارسېدل). زبیر (۲) نه راځي.
  static const _scans = [
    (0, 0.9, '7:41'),
    (1, 1.7, '7:42'),
    (3, 2.5, '7:44'),
    (4, 3.3, '7:46'),
  ];

  @override
  Widget build(BuildContext context) {
    final names = _names();
    final done = _scans.where((s) => t >= s.$2).length;
    final now = _scans.lastWhere(
      (s) => t >= s.$2 - 0.55,
      orElse: () => _scans[0],
    );
    final absent = seg(t, 4.1);

    return Stack(
      children: [
        PositionedDirectional(
          start: 0,
          top: 0,
          width: 318,
          height: 360,
          child: _In(
            t,
            0.1,
            child: _Sheet(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _T(
                          tr('د نن حاضري'),
                          size: 15,
                          weight: FontWeight.w800,
                        ),
                      ),
                      _Pill(
                        '${_n(done)} / ${_n(names.length)}',
                        AppColors.success,
                        icon: Icons.how_to_reg_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      minHeight: 5,
                      value: _scans.fold<double>(
                        0,
                        (v, s) => v + seg(t, s.$2, 0.4) / names.length,
                      ),
                      color: AppColors.success,
                      backgroundColor: _line,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < names.length; i++)
                    Expanded(child: _row(names[i], i, absent)),
                ],
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: 0,
          top: 0,
          width: 222,
          height: 206,
          child: _In(t, 0.3, child: _scanner(names, now)),
        ),
        PositionedDirectional(
          end: 0,
          bottom: 0,
          width: 222,
          height: 134,
          child: _In(t, 4.3, dy: 22, child: _message(names[2])),
        ),
      ],
    );
  }

  Widget _row(String name, int i, double absent) {
    final scan = _scans.where((s) => s.$1 == i).firstOrNull;
    final v = scan == null ? 0.0 : seg(t, scan.$2, 0.35);
    return DecoratedBox(
      decoration: BoxDecoration(
        // د سکین په شېبه کې کرښه یو ځل نرمه رڼا کوي.
        color: scan == null
            ? AppColors.danger.withValues(alpha: 0.07 * absent)
            : AppColors.success.withValues(
                alpha: 0.13 * v * (1 - seg(t, scan.$2 + 0.35, 0.6)),
              ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            _Avatar(name, i),
            const SizedBox(width: 10),
            Expanded(child: _T(name)),
            const SizedBox(width: 6),
            if (scan != null)
              Opacity(
                opacity: v,
                child: Row(
                  children: [
                    _T(
                      appLocale.serial(scan.$3),
                      size: 11.5,
                      weight: FontWeight.w500,
                      color: _muted,
                    ),
                    const SizedBox(width: 8),
                    _Pill(tr('حاضر'), AppColors.success),
                  ],
                ),
              )
            else
              Opacity(
                opacity: absent,
                child: _Pill(tr('غیرحاضر'), AppColors.danger),
              ),
          ],
        ),
      ),
    );
  }

  /// هماغه کارت چې سکینر ته نیول شوی. QR ریښتینی دی — د پروګرام له
  /// خپل انجنه.
  Widget _scanner(List<String> names, (int, double, String) now) {
    final (i, at, _) = now;
    final arrive = seg(t, at - 0.5, 0.35);
    final ok = seg(t, at, 0.25) * (1 - seg(t, at + 0.55, 0.2));
    final beam = seg(t, at - 0.35, 0.4, Curves.easeInOut);
    return _Sheet(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SizedBox.square(
                dimension: 132,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Opacity(
                          opacity: arrive,
                          child: RepaintBoundary(
                            child: QrImageView(
                              key: ValueKey(i),
                              padding: EdgeInsets.zero,
                              data: QrToken.encode(
                                admissionNo: '1405-000${i + 1}',
                                cardVersion: 1,
                                schoolKey: 'demo',
                              ),
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: _ink,
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: _ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _FinderPainter(beam: beam, ok: ok),
                      ),
                    ),
                    if (ok > 0)
                      Center(
                        child: Opacity(
                          opacity: ok,
                          child: const CircleAvatar(
                            radius: 21,
                            backgroundColor: AppColors.success,
                            child: Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Opacity(
            opacity: arrive,
            child: _T(
              names[i],
              weight: FontWeight.w800,
              align: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(String name) => _Sheet(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.smartphone_rounded,
              size: 17,
              color: AppColors.modMessages,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _T(
                tr('پلار ته خبر'),
                size: 12,
                weight: FontWeight.w800,
                color: AppColors.modMessages,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            width: double.infinity,
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF2F6FF),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              tr('{0} نن ښوونځي ته نه دی راغلی.', [name]),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: _ink, height: 1.6),
            ),
          ),
        ),
      ],
    ),
  );
}

/// د سکینر څلور کونجونه او د رڼا کرښه.
class _FinderPainter extends CustomPainter {
  final double beam;
  final double ok;
  const _FinderPainter({required this.beam, required this.ok});

  @override
  void paint(Canvas canvas, Size size) {
    final color = Color.lerp(AppColors.primary, AppColors.success, ok)!;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    const l = 20.0, r = 9.0;
    final w = size.width, h = size.height;
    for (final (x, y, sx, sy) in [
      (0.0, 0.0, 1.0, 1.0),
      (w, 0.0, -1.0, 1.0),
      (0.0, h, 1.0, -1.0),
      (w, h, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + sy * l)
          ..lineTo(x, y + sy * r)
          ..quadraticBezierTo(x, y, x + sx * r, y)
          ..lineTo(x + sx * l, y),
        p,
      );
    }
    if (beam > 0 && beam < 1) {
      final y = 8 + (h - 16) * beam;
      final box = Rect.fromLTWH(6, y - 14, w - 12, 14);
      canvas.drawRect(
        box,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.primary.withValues(alpha: 0),
              AppColors.primary.withValues(alpha: 0.28),
            ],
          ).createShader(box),
      );
      canvas.drawLine(
        Offset(6, y),
        Offset(w - 6, y),
        Paint()
          ..color = AppColors.primary
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_FinderPainter old) => old.beam != beam || old.ok != ok;
}

// ═══════════════════════════════════════════════════════════
//  ۲. لرې کورونه
// ═══════════════════════════════════════════════════════════

/// د ښوونځي کمپیوټر ← تړلي پاکټونه د انټرنټ له لارې ← د پلار تلیفون؛ او د
/// رخصتۍ غوښتنه له کوره بېرته.
class _Families extends StatelessWidget {
  final double t;
  const _Families(this.t);

  /// د هر پاکټ د روانېدو شېبه؛ لار [_trip] ثانیې نیسي.
  static const _leaves = [0.8, 1.8, 2.8];
  static const _asks = 4.1;
  static const _trip = 0.85;

  static const _from = 190.0;
  static const _to = 372.0;
  static const _y = 172.0;

  @override
  Widget build(BuildContext context) {
    final news = [
      (
        Icons.event_busy_rounded,
        AppColors.danger,
        tr('غیرحاضر'),
        tr('زبیر نن ښوونځي ته نه دی راغلی.'),
      ),
      (
        Icons.workspace_premium_rounded,
        AppColors.modHifz,
        tr('پایله'),
        tr('زبیر: ۹۱ له ۱۰۰'),
      ),
      (
        Icons.campaign_rounded,
        AppColors.modTimetable,
        tr('د ښوونځي اعلان'),
        tr('سبا د والدینو غونډه ده.'),
      ),
    ];
    return Stack(
      children: [
        // ── لار ─────────────────────────────────────────────
        Positioned.fill(
          child: _In(
            t,
            0.3,
            dy: 0,
            child: CustomPaint(
              painter: _RoadPainter(from: _from, to: _to, y: _y, t: t),
            ),
          ),
        ),
        PositionedDirectional(
          start: (_from + _to) / 2 - 34,
          top: _y - 34,
          width: 68,
          height: 68,
          child: _In(
            t,
            0.35,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF4A3BB8),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white54, width: 1.4),
              ),
              child: const Icon(
                Icons.cloud_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          ),
        ),
        PositionedDirectional(
          start: _from + 6,
          top: _y + 50,
          width: _to - _from - 12,
          child: _In(
            t,
            0.5,
            child: _T(
              tr('تړلی — یوازې همدا کور يې لولي'),
              size: 12,
              color: Colors.white,
              align: TextAlign.center,
            ),
          ),
        ),
        // ── ښوونځی ──────────────────────────────────────────
        PositionedDirectional(
          start: 0,
          top: 44,
          width: 186,
          height: 268,
          child: _In(
            t,
            0.1,
            child: _Sheet(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.modStudents.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.desktop_windows_rounded,
                      color: AppColors.modStudents,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _T(tr('ښوونځی'), size: 15, weight: FontWeight.w800),
                  const SizedBox(height: 6),
                  for (var i = 0; i < news.length; i++)
                    Expanded(child: _sent(news[i], _leaves[i])),
                  Expanded(child: _request()),
                ],
              ),
            ),
          ),
        ),
        // ── د پلار تلیفون ───────────────────────────────────
        PositionedDirectional(
          end: 0,
          top: 0,
          width: 184,
          height: 360,
          child: _In(t, 0.2, child: _phone(news)),
        ),
        // ── پاکټونه د لارې پر سر ────────────────────────────
        for (var i = 0; i < news.length; i++)
          _packet(_leaves[i], news[i].$2, news[i].$1),
        _packet(_asks, AppColors.success, Icons.luggage_rounded, back: true),
      ],
    );
  }

  Widget _sent((IconData, Color, String, String) n, double at) {
    final gone = seg(t, at, 0.3);
    return Row(
      children: [
        Icon(n.$1, size: 15, color: n.$2),
        const SizedBox(width: 7),
        Expanded(child: _T(n.$3, size: 11.5, color: _muted)),
        Opacity(
          opacity: gone,
          child: const Icon(
            Icons.check_circle_rounded,
            size: 15,
            color: AppColors.success,
          ),
        ),
      ],
    );
  }

  Widget _request() {
    final here = seg(t, _asks + _trip, 0.35);
    return Opacity(
      opacity: here,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.luggage_rounded,
              size: 15,
              color: AppColors.success,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _T(
                tr('د رخصتۍ غوښتنه'),
                size: 11.5,
                weight: FontWeight.w700,
                color: AppColors.success,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _phone(List<(IconData, Color, String, String)> news) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF14122E),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40080626),
            blurRadius: 30,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFF4F3FB),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 12, 11, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9D7EA),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.home_rounded,
                      size: 17,
                      color: AppColors.modStudents,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _T(
                        tr('د پلار تلیفون'),
                        size: 12.5,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < news.length; i++) ...[
                  _In(t, _leaves[i] + _trip, child: _bubble(news[i])),
                  const SizedBox(height: 8),
                ],
                const Spacer(),
                Opacity(
                  opacity: seg(t, _asks - 0.5, 0.35),
                  child: Container(
                    height: 34,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        AppColors.modStudents,
                        AppColors.success,
                        seg(t, _asks, 0.3),
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: _T(
                      tr('رخصتي وغواړئ'),
                      size: 12,
                      weight: FontWeight.w700,
                      color: Colors.white,
                      align: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubble((IconData, Color, String, String) n) => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _line),
    ),
    child: Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: n.$2.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(n.$1, size: 16, color: n.$2),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _T(n.$3, size: 11.5, weight: FontWeight.w800, color: n.$2),
              Text(
                n.$4,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// یو تړلی پاکټ د لارې پر سر — له ښوونځي کور ته، یا [back].
  Widget _packet(double at, Color color, IconData icon, {bool back = false}) {
    final v = seg(t, at, _trip, Curves.easeInOutCubic);
    if (v == 0 || v == 1) return const SizedBox.shrink();
    final x = back ? _to - (_to - _from) * v : _from + (_to - _from) * v;
    // په پیل او پای کې نرم ښکاره او نرم ورک.
    final show = math.min(1.0, math.min(v, 1 - v) * 7);
    return PositionedDirectional(
      start: x - 17,
      top: _y - 17 - math.sin(v * math.pi) * 46,
      width: 34,
      height: 34,
      child: Opacity(
        opacity: show,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: color, width: 2),
          ),
          child: Icon(
            // پر لاره تړلی دی: څه پکې دي، یوازې دواړه خواوې پوهېږي.
            v > 0.14 && v < 0.86 ? Icons.lock_rounded : icon,
            size: 17,
            color: color,
          ),
        ),
      ),
    );
  }
}

/// د ښوونځي او کور ترمنځ نقطه‌يي لار؛ نقطې ورو د کور خوا ته ځي.
class _RoadPainter extends CustomPainter {
  final double from, to, y, t;
  const _RoadPainter({
    required this.from,
    required this.to,
    required this.y,
    required this.t,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rtl = appLocale.direction == TextDirection.rtl;
    final dot = Paint()..color = const Color(0x8CFFFFFF);
    const gap = 11.0;
    for (var x = from + (t * 14) % gap; x < to; x += gap) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(rtl ? size.width - x : x, y),
            width: 4,
            height: 3,
          ),
          const Radius.circular(1.5),
        ),
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.t != t;
}

// ═══════════════════════════════════════════════════════════
//  ۳. مهالویش
// ═══════════════════════════════════════════════════════════

class _Timetable extends StatelessWidget {
  final double t;
  const _Timetable(this.t);

  static const _dayW = 74.0, _cellW = 85.0, _cellH = 46.0, _gap = 5.0;

  @override
  Widget build(BuildContext context) {
    final subjects = [
      (tr('نحو'), AppColors.modStudents),
      (tr('فقه'), AppColors.modHifz),
      (tr('ریاضي'), AppColors.modClasses),
      (tr('حدیث'), AppColors.modTimetable),
      (tr('منطق'), AppColors.modTeachers),
    ];
    // د ټکر ټوټه: لومړی پر ډکه خانه (۱،۲) ولاړه ده، بیا تشې (۳،۳) ته ځي.
    const from = (1, 2), to = (3, 3);
    final clash = seg(t, 1.9, 0.35) * (1 - seg(t, 3.5, 0.4));
    final move = seg(t, 3.1, 0.75, Curves.easeInOutCubic);
    final solved = seg(t, 3.9, 0.4);

    double left(num c) => _dayW + c * (_cellW + _gap);
    double top(num r) => r * (_cellH + _gap);

    final pieces = <Widget>[];
    for (var r = 0; r < 5; r++) {
      pieces.add(
        PositionedDirectional(
          start: 0,
          top: top(r),
          width: _dayW - 8,
          height: _cellH,
          child: Opacity(
            opacity: seg(t, 0.2 + r * 0.05),
            child: _T(
              tr(weekdayNames[r]),
              size: 12,
              weight: FontWeight.w700,
              color: _muted,
            ),
          ),
        ),
      );
      for (var c = 0; c < 5; c++) {
        if ((r, c) == to) {
          pieces.add(
            PositionedDirectional(
              start: left(c),
              top: top(r),
              width: _cellW,
              height: _cellH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F7FC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _line, width: 1.4),
                ),
              ),
            ),
          );
          continue;
        }
        final s = subjects[(r * 2 + c) % subjects.length];
        final hot = (r, c) == from ? clash : 0.0;
        pieces.add(
          PositionedDirectional(
            start: left(c),
            top: top(r),
            width: _cellW,
            height: _cellH,
            child: _In(
              t,
              0.3 + (r + c) * 0.09,
              dy: -12,
              child: _piece(s.$1, s.$2, hot),
            ),
          ),
        );
      }
    }
    final moving = subjects[4];
    pieces.add(
      PositionedDirectional(
        start: left(from.$2 + (to.$2 - from.$2) * move) + 9 * (1 - move),
        top: top(from.$1 + (to.$1 - from.$1) * move) + 9 * (1 - move),
        width: _cellW,
        height: _cellH,
        child: _In(
          t,
          1.6,
          dy: -16,
          child: _piece(moving.$1, moving.$2, clash, lifted: true),
        ),
      ),
    );

    return _In(
      t,
      0,
      child: _Sheet(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
        child: Column(
          children: [
            SizedBox(
              height: 38,
              child: Row(
                children: [
                  Expanded(
                    child: _T(
                      tr('درسي مهالویش'),
                      size: 15,
                      weight: FontWeight.w800,
                    ),
                  ),
                  Stack(
                    alignment: AlignmentDirectional.centerEnd,
                    children: [
                      Opacity(
                        opacity: clash,
                        child: _Pill(
                          tr('ټکر: یو استاد، دوه ټولګي'),
                          AppColors.danger,
                          icon: Icons.warning_amber_rounded,
                        ),
                      ),
                      Opacity(
                        opacity: solved,
                        child: _Pill(
                          tr('هېڅ ټکر نشته'),
                          AppColors.success,
                          icon: Icons.check_circle_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  const SizedBox(width: _dayW),
                  for (var c = 0; c < 5; c++)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: _gap),
                      child: SizedBox(
                        width: _cellW,
                        child: _T(
                          tr('ساعت {0}', [_n(c + 1)]),
                          size: 11,
                          color: _muted,
                          align: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Stack(clipBehavior: Clip.none, children: pieces),
            ),
          ],
        ),
      ),
    );
  }

  Widget _piece(String name, Color color, double hot, {bool lifted = false}) {
    final c = Color.lerp(color, AppColors.danger, hot)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.lerp(Colors.white, c, lifted ? 0.2 : 0.13),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.25 + 0.6 * hot)),
        boxShadow: hot > 0
            ? [
                BoxShadow(
                  color: AppColors.danger.withValues(alpha: 0.22 * hot),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: _T(
        name,
        size: 12.5,
        weight: FontWeight.w700,
        color: Color.lerp(c, _ink, 0.25)!,
        align: TextAlign.center,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ۴. ازموینې
// ═══════════════════════════════════════════════════════════

class _Exams extends StatelessWidget {
  final double t;
  const _Exams(this.t);

  static const _marks = [(31, 44), (38, 57), (25, 21), (36, 54), (33, 51)];
  static const _rowH = 59.0;

  @override
  Widget build(BuildContext context) {
    final names = _names();
    final count = seg(t, 0.7, 1.7, Curves.easeOut);
    final sort = seg(t, 2.8, 0.9, Curves.easeInOutCubic);
    final ranked = seg(t, 3.7, 0.4);

    final order = List.generate(_marks.length, (i) => i)
      ..sort(
        (a, b) => (_marks[b].$1 + _marks[b].$2).compareTo(
          _marks[a].$1 + _marks[a].$2,
        ),
      );
    final place = [for (var i = 0; i < _marks.length; i++) order.indexOf(i)];

    return _In(
      t,
      0,
      child: _Sheet(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
        child: Column(
          children: [
            SizedBox(
              height: 30,
              child: Row(
                children: [
                  const SizedBox(width: 38),
                  Expanded(flex: 5, child: _head(tr('شاګرد'))),
                  Expanded(flex: 3, child: _head(_n(40))),
                  Expanded(flex: 3, child: _head(_n(60))),
                  Expanded(flex: 6, child: _head(tr('مجموعه'))),
                  SizedBox(width: 84, child: _head(tr('پایله'))),
                ],
              ),
            ),
            Container(height: 1.2, color: _line),
            const SizedBox(height: 6),
            Expanded(
              child: Stack(
                children: [
                  for (var i = 0; i < _marks.length; i++)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: _rowH * (i + (place[i] - i) * sort),
                      height: _rowH,
                      child: _In(
                        t,
                        0.25 + i * 0.08,
                        child: _row(names[i], i, place[i], count, ranked),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _head(String s) =>
      _T(s, size: 11.5, weight: FontWeight.w700, color: _muted);

  Widget _row(String name, int i, int place, double count, double ranked) {
    final (a, b) = _marks[i];
    final total = (a + b) * count;
    final pass = a + b >= 50;
    const medals = [Color(0xFFF2B01E), Color(0xFF9CA3AF), Color(0xFFC98350)];
    final medal = place < 3 ? medals[place] : _muted;
    return Row(
      children: [
        SizedBox(
          width: 38,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Opacity(
              opacity: ranked,
              child: Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: medal.withValues(alpha: place < 3 ? 1 : 0.14),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _n(place + 1),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: place < 3 ? Colors.white : _muted,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          flex: 5,
          child: Row(
            children: [
              _Avatar(name, i, size: 28),
              const SizedBox(width: 8),
              Expanded(child: _T(name)),
            ],
          ),
        ),
        Expanded(flex: 3, child: _T(_n((a * count).round()))),
        Expanded(flex: 3, child: _T(_n((b * count).round()))),
        Expanded(
          flex: 6,
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: _T(_n(total.round()), weight: FontWeight.w800),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    value: total / 100,
                    color: pass ? AppColors.primary : AppColors.danger,
                    backgroundColor: _line,
                  ),
                ),
              ),
              const SizedBox(width: 14),
            ],
          ),
        ),
        SizedBox(
          width: 84,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Opacity(
              opacity: ranked,
              child: pass
                  ? _Pill(tr('کامیاب'), AppColors.success)
                  : _Pill(tr('ناکام'), AppColors.danger),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ۵. پیسې
// ═══════════════════════════════════════════════════════════

class _Money extends StatelessWidget {
  final double t;
  const _Money(this.t);

  static const _months = [64, 72, 69, 83, 91, 108];

  @override
  Widget build(BuildContext context) {
    final cal = AppCalendar(system: _calendar, locale: appLocale);
    final grow = seg(t, 0.6, 1.4);
    return Stack(
      children: [
        PositionedDirectional(
          start: 0,
          top: 0,
          width: 332,
          height: 360,
          child: _In(
            t,
            0,
            child: _Sheet(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _T(tr('د میاشتې عاید'), size: 12.5, color: _muted),
                  _T(
                    tr('{0} افغانۍ', [
                      appLocale.grouped((_months.last * 1000 * grow).round()),
                    ]),
                    size: 24,
                    weight: FontWeight.w800,
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < _months.length; i++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                              ),
                              child: _bar(i, cal),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: 0,
          top: 0,
          width: 208,
          height: 360,
          child: _receipt(cal),
        ),
      ],
    );
  }

  Widget _bar(int i, AppCalendar cal) {
    final last = i == _months.length - 1;
    final v = seg(t, 0.5 + i * 0.12, 0.7);
    // وروستۍ شپږ میاشتې، د ټاکل شوي کلیز په نومونو.
    final month = appNow().subtract(
      Duration(days: 30 * (_months.length - 1 - i)),
    );
    return LayoutBuilder(
      builder: (context, box) {
        const label = 24.0;
        final h = (box.maxHeight - label) * (_months[i] / _months.last) * v;
        return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              height: h,
              decoration: BoxDecoration(
                color: last
                    ? AppColors.success
                    : AppColors.success.withValues(alpha: 0.32),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(5),
                ),
              ),
            ),
            SizedBox(
              height: label,
              child: _T(
                cal.monthYear(month).split(' ').first,
                size: 10.5,
                color: _muted,
                align: TextAlign.center,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _receipt(AppCalendar cal) {
    // کاغذ له چاپګره راوځي: کرښې یوه یوه، بیا مهر.
    final out = seg(t, 1.3, 1.1, Curves.easeInOutCubic);
    final stamp = seg(t, 3.2, 0.35);
    final rows = [
      (tr('شاګرد'), tr('احمد')),
      (tr('فیس'), tr('میاشتنی')),
      (tr('نېټه'), cal.short(appNow())),
      (tr('مبلغ'), tr('{0} افغانۍ', [appLocale.grouped(1500)])),
    ];
    return Column(
      children: [
        _In(
          t,
          0.9,
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF14123A),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 160,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
        Expanded(
          child: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              child: Transform.translate(
                offset: Offset(0, -290 * (1 - out)),
                child: Container(
                  width: 172,
                  height: 284,
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(8),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _T(
                        tr('د تادیې رسید'),
                        size: 14,
                        weight: FontWeight.w800,
                        align: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Container(height: 1, color: _line),
                      const SizedBox(height: 8),
                      for (final (k, v) in rows)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Flexible(child: _T(k, size: 11, color: _muted)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: _T(
                                    v,
                                    size: 11.5,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const Spacer(),
                      Center(
                        child: Opacity(
                          opacity: stamp,
                          child: Transform.rotate(
                            angle: -0.14,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: AppColors.success,
                                  width: 2.4,
                                ),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: _T(
                                tr('تادیه شو'),
                                size: 16,
                                weight: FontWeight.w800,
                                color: AppColors.success,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ۶. کارتونه — د پروګرام خپلې کینډۍ
// ═══════════════════════════════════════════════════════════

class _Cards extends StatelessWidget {
  final double t;
  const _Cards(this.t);

  static CardValues _values(String audience) => CardValues(
    schoolName: tr('د نور مدرسه'),
    fullName: switch (audience) {
      'student' => tr('احمد'),
      'teacher' => tr('یوسف'),
      _ => tr('حمزه'),
    },
    fatherName: tr('بلال'),
    idNo: '1405-0001',
    className: tr('درجه ثانیه'),
    jobTitle: audience == 'teacher' ? tr('استاد') : tr('محاسب'),
    yearLabel: '1405',
    qrPayload: QrToken.encode(
      admissionNo: '1405-0001',
      cardVersion: 1,
      schoolKey: 'demo',
    ),
    issuedOn: appNow(),
    expiresOn: appNow().add(const Duration(days: 365)),
  );

  static Widget _card(
    String audience, {
    bool back = false,
    double width = 268,
  }) {
    final template = builtInCardTemplates(audience).first;
    final layout = back ? template.layout.back! : template.layout;
    return RepaintBoundary(
      child: CardCanvas(
        layout: layout,
        values: _values(audience),
        locale: appLocale,
        width: template.isPortrait ? width * 0.63 : width,
        aspect: template.widthMm / template.heightMm,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = seg(t, 0.6, 0.9, Curves.easeInOutCubic);
    // د شاګرد کارت د خپل محور پر شا اوړي — دوه مخیز دی.
    final turn = seg(t, 2.6, 0.9, Curves.easeInOutCubic) * math.pi;
    final back = turn > math.pi / 2;

    Widget at(double dx, double dy, double angle, double delay, Widget card) =>
        Center(
          child: _In(
            t,
            delay,
            dy: 26,
            child: Transform.translate(
              offset: Offset(dx * open, dy * open),
              child: Transform.rotate(angle: angle * open, child: card),
            ),
          ),
        );

    return Stack(
      children: [
        at(-158, 66, -0.09, 0.15, _card('teacher')),
        at(158, 66, 0.09, 0.25, _card('staff')),
        at(
          0,
          -54,
          0,
          0.35,
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0011)
              ..rotateY(turn),
            child: back
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationY(math.pi),
                    child: _card('student', back: true, width: 306),
                  )
                : _card('student', width: 306),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ۷. خوندیتوب
// ═══════════════════════════════════════════════════════════

class _Safety extends StatelessWidget {
  final double t;
  const _Safety(this.t);

  @override
  Widget build(BuildContext context) {
    final cal = AppCalendar(system: _calendar, locale: appLocale);
    // برېښنا په ۲.۴ کې ځي او په ۳.۶ کې بېرته راځي — نرمه تیاره، نه رپېدل.
    final dark = seg(t, 2.4, 0.35) * (1 - seg(t, 3.6, 0.6));
    final back = seg(t, 4.0, 0.4);
    // تر برېښنا تللو پورې ثبتونه زیاتېږي؛ وروسته هماغه شمېر پر ځای دی.
    final records = 1204 + (44 * seg(t, 0.4, 1.9, Curves.linear)).round();

    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 214,
          child: _In(
            t,
            0,
            child: _Sheet(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
              child: Row(
                children: [
                  Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.storage_rounded,
                      size: 48,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 26),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _T(tr('ثبت شوي معلومات'), size: 13.5, color: _muted),
                        _T(
                          appLocale.grouped(records),
                          size: 44,
                          weight: FontWeight.w800,
                        ),
                        const SizedBox(height: 6),
                        Opacity(
                          opacity: back,
                          child: _Pill(
                            tr('هر ثبت پر خپل ځای دی'),
                            AppColors.success,
                            icon: Icons.verified_rounded,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // د تیارې پرده — یوازې پر همدې پاڼه.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 214,
          child: IgnorePointer(
            child: Opacity(
              opacity: dark,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xE60B0A24),
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.power_off_rounded,
                      color: AppColors.accent,
                      size: 30,
                    ),
                    const SizedBox(width: 12),
                    _T(
                      tr('برېښنا لاړه'),
                      size: 20,
                      weight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 122,
          child: Row(
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: _In(t, 0.5 + i * 0.22, child: _backup(i, cal))),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _backup(int i, AppCalendar cal) {
    final day = appNow().subtract(Duration(days: 4 - i));
    return _Sheet(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inventory_2_rounded,
            size: 24,
            color: i == 4 ? AppColors.success : AppColors.primaryLight,
          ),
          const SizedBox(height: 7),
          _T(
            cal.dayMonth(day),
            size: 12,
            weight: FontWeight.w800,
            align: TextAlign.center,
          ),
          _T(
            i == 4 ? tr('نن') : tr('بیک‌اپ'),
            size: 10.5,
            color: _muted,
            align: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ۸. ژبې او کلیزونه
// ═══════════════════════════════════════════════════════════

class _Languages extends StatelessWidget {
  final double t;
  const _Languages(this.t);

  /// له روانې ژبې پیل کوي، بیا نورې؛ په پای کې بېرته خپلې ژبې ته.
  static List<AppLocale> _order() => [
    ...AppLocale.values.where((l) => l != appLocale),
    appLocale,
  ];

  @override
  Widget build(BuildContext context) {
    final order = _order();
    const each = 1.15;
    final k = ((t - 0.5) / each).floor().clamp(0, order.length - 1);
    final l = order[k];
    final v = k == 0 && t < 0.5 ? 1.0 : seg(t, 0.5 + k * each, 0.35);
    String w(String ps) => trIn(l, ps);
    final today = appNow();

    return Directionality(
      textDirection: l.direction,
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: Row(
              // د ژبو ترتیب ثابت دی — یوازې پاڼه اوړي.
              textDirection: TextDirection.rtl,
              children: [
                for (final x in AppLocale.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: x == l
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: _T(
                          x.label,
                          weight: FontWeight.w700,
                          color: x == l ? AppColors.primaryDark : Colors.white,
                          align: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _Sheet(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: Opacity(
                opacity: v,
                child: Row(
                  children: [
                    _Avatar(w('احمد'), 0, size: 82),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _T(w('احمد'), size: 21, weight: FontWeight.w800),
                          const SizedBox(height: 6),
                          for (final (a, b) in [
                            (w('ټولګی'), w('درجه ثانیه')),
                            (
                              w('حاضري'),
                              '${l.num(96)}${l == AppLocale.en ? '%' : '٪'}',
                            ),
                            (w('مقام'), l.num(1)),
                          ])
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 100,
                                    child: _T(a, color: _muted),
                                  ),
                                  Expanded(
                                    child: _T(b, weight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 92,
            child: Row(
              children: [
                for (final (i, c) in CalendarSystem.values.indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(
                    child: _In(
                      t,
                      0.3 + i * 0.15,
                      child: _Sheet(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: Opacity(
                          opacity: v,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _T(
                                AppCalendar(system: c, locale: l).label,
                                size: 11,
                                color: _muted,
                                align: TextAlign.center,
                              ),
                              const SizedBox(height: 3),
                              _T(
                                AppCalendar(system: c, locale: l).long(today),
                                weight: FontWeight.w800,
                                align: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
