import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_motion.dart';

/// ═══════════════════════════════════════════════════════════
///  **د پروګرام معرفي — یو خوځنده انځور چې یوازې کوډ دی.**
///
///  نه ویډیو، نه GIF: هره صحنه عادي ویجیټونه دي چې د وخت (`t`، په ثانیو)
///  له مخې خپل ځای مومي. نو په هره ژبه، هر کلیز او هره اندازه پخپله سمه
///  ده — او هغه کارت، QR او نېټې چې پکې ښکاري، د پروګرام خپل ریښتیني
///  انجنونه يې جوړوي.
///
///  **زاړه کمپیوټرونه:** تر ۳۰ عکسونو په ثانیه کې نه رسمېږي، له دوو
///  دورو وروسته پخپله درېږي (د موږک په خوځولو بیا پیلېږي)، او که کارن
///  په ویندوز کې انیمیشنونه بند کړي وي، ولاړ انځور ښکاري.
/// ═══════════════════════════════════════════════════════════

/// یوه صحنه: څه وایي، او څنګه ښکاري.
class MotionScene {
  final String title;
  final String text;

  /// هغه شېبه چې صحنه بشپړه ده — ولاړ انځور همدا ښیي.
  final double best;
  final Widget Function(BuildContext context, double t) build;

  const MotionScene({
    required this.title,
    required this.text,
    required this.build,
    this.best = 5.2,
  });
}

/// د صحنې ټاکلې اندازه — صحنې په همدې واحدونو کې لیکل کېږي، او ټوله
/// ټوټه بیا د کړکۍ له اندازې سره برابرېږي.
const Size motionCanvas = Size(560, 360);

/// د یوې صحنې اوږدوالی، په ثانیو.
const double sceneSeconds = 6.4;

/// ۰ ← ۱ د [from] له شېبې، په [length] ثانیو کې.
double seg(
  double t,
  double from, [
  double length = 0.5,
  Curve curve = Curves.easeOutCubic,
]) => curve.transform(((t - from) / length).clamp(0.0, 1.0));

class MotionStage extends StatefulWidget {
  final List<MotionScene> scenes;

  /// ولاړ انځور په دې شېبه (د ټولې کیسې ثانیې) — د عکسونو لپاره.
  final double? still;

  const MotionStage({super.key, required this.scenes, this.still});

  @override
  State<MotionStage> createState() => _MotionStageState();
}

class _MotionStageState extends State<MotionStage>
    with SingleTickerProviderStateMixin {
  static const _rounds = 2;
  static const _framesPerSecond = 30;

  late final Ticker _ticker = createTicker(_onTick);

  /// روانه شېبه. یوازې د ۱/۳۰ ثانیې په ګامونو بدلېږي.
  final _now = ValueNotifier<double>(0);
  double _startedAt = 0;
  bool _still = false;

  double get _total => widget.scenes.length * sceneSeconds;
  int get _scene => (_now.value ~/ sceneSeconds) % widget.scenes.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = widget.still != null || MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _ticker.stop();
      _now.value = widget.still ?? _bestOf(_scene);
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  double _bestOf(int scene) => scene * sceneSeconds + widget.scenes[scene].best;

  void _onTick(Duration elapsed) {
    final at = _startedAt + elapsed.inMicroseconds / 1e6;
    final frame = (at * _framesPerSecond).floor() / _framesPerSecond;
    if (frame == _now.value) return;
    if (at - _startedAt >= _total * _rounds) {
      _ticker.stop();
      _now.value = _bestOf(widget.scenes.length - 1);
      return;
    }
    _now.value = frame % _total;
  }

  void _play(double from) {
    _ticker.stop();
    _startedAt = from;
    _now.value = from;
    _ticker.start();
  }

  void _goTo(int scene) {
    if (_still) {
      setState(() => _now.value = _bestOf(scene));
    } else {
      _play(scene * sceneSeconds);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onHover: (_) {
        if (!_still && !_ticker.isActive) _play(0);
      },
      child: ValueListenableBuilder<double>(
        valueListenable: _now,
        builder: (context, now, _) {
          final i = _scene;
          final scene = widget.scenes[i];
          final t = now - i * sceneSeconds;
          // هره صحنه نرمه راځي او نرمه ځي.
          final show = _still
              ? 1.0
              : seg(t, 0, 0.45) * (1 - seg(t, sceneSeconds - 0.4, 0.4));
          return Column(
            children: [
              Expanded(
                child: SizedBox.expand(
                  child: FittedBox(
                    child: SizedBox.fromSize(
                      size: motionCanvas,
                      child: Opacity(
                        opacity: show,
                        child: scene.build(context, t),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 26),
              Opacity(
                opacity: show,
                child: _Caption(title: scene.title, text: scene.text),
              ),
              const SizedBox(height: 20),
              _Progress(
                count: widget.scenes.length,
                scene: i,
                done: _still ? 1 : (t / sceneSeconds).clamp(0.0, 1.0),
                titles: [for (final s in widget.scenes) s.title],
                onTap: _goTo,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  final String title;
  final String text;
  const _Caption({required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    // دوه کرښې تل نیول شوې دي — چې د اوږد متن له امله صحنه ونه خوځي.
    return SizedBox(
      height: 92,
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w800,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 13.5,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }
}

/// د صحنو کرښې — هره یوه کېکاږل کېږي.
class _Progress extends StatelessWidget {
  final int count;
  final int scene;
  final double done;
  final List<String> titles;
  final ValueChanged<int> onTap;

  const _Progress({
    required this.count,
    required this.scene,
    required this.done,
    required this.titles,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          Tooltip(
            message: titles[i],
            waitDuration: AppMotion.slow,
            child: Semantics(
              button: true,
              label: titles[i],
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 9,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: SizedBox(
                        width: 34,
                        height: 4,
                        child: LinearProgressIndicator(
                          value: i < scene ? 1 : (i == scene ? done : 0),
                          backgroundColor: Colors.white.withValues(alpha: 0.22),
                          color: Colors.white,
                        ),
                      ),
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

/// د ښودنې شاته ژور نیلي چوکاټ، له دوو نرمو رڼاوو سره. یو ځل رسمېږي —
/// blur نه لري، ځکه چې بې ګرافیکه کمپیوټر يې هره شېبه نه شي وړلای.
class MotionBackdrop extends StatelessWidget {
  final Widget child;
  final BorderRadius radius;
  const MotionBackdrop({
    super.key,
    required this.child,
    this.radius = const BorderRadius.all(Radius.circular(26)),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const RepaintBoundary(
            child: CustomPaint(painter: _BackdropPainter()),
          ),
          child,
        ],
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRect(
      box,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B1A4B), Color(0xFF3B2F9E), Color(0xFF5B3FC4)],
          stops: [0, 0.62, 1],
        ).createShader(box),
    );
    void glow(Alignment at, double radius, Color color) {
      canvas.drawRect(
        box,
        Paint()
          ..shader = RadialGradient(
            center: at,
            radius: radius,
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(box),
      );
    }

    glow(const Alignment(-0.85, -0.9), 0.95, const Color(0x5538BDF8));
    glow(const Alignment(0.95, 0.75), 0.9, const Color(0x55EC4899));

    // لویې نرمې کړۍ — ژوروالی، بې له دې چې سترګې ځانته راکاږي.
    //
    // د رنګ له بدلون جوړې دي، نه له کرښې: د لینکس Impeller لویه نرۍ کړۍ
    // (که `drawCircle` وي که `Path`) ډکه رسموي او ټول انځور خړوي.
    final c = Offset(size.width * 0.5, size.height * 0.40);
    const ring = Color(0x1CFFFFFF);
    const none = Color(0x00FFFFFF);
    for (var i = 1; i <= 4; i++) {
      final r = size.shortestSide * 0.22 * i;
      final edge = 1.1 / r;
      canvas.drawRect(
        box,
        Paint()
          ..shader = ui.Gradient.radial(
            c,
            r * (1 + edge),
            const [none, none, ring, none],
            [0, 1 - 2 * edge, 1 - edge, 1],
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) => false;
}

/// د پروګرام نښه او نوم — د چوکاټ په سر کې.
class MotionBrand extends StatelessWidget {
  const MotionBrand({super.key});

  @override
  Widget build(BuildContext context) {
    S.of(context); // چې د ژبې له بدلون سره یوځای تازه شي.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: const Icon(
            Icons.auto_stories_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          tr('د ښوونځي مدیریت'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
