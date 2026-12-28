import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/engine.dart';
import '../core/model.dart';
import '../core/tr.dart';

/// انجن له هرې پاڼې لاس ته راځي؛ هر بدلون پاڼه بیا رسموي.
class Engine extends InheritedNotifier<LinkEngine> {
  const Engine({super.key, required LinkEngine engine, required super.child})
    : super(notifier: engine);
  static LinkEngine of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<Engine>()!.notifier!;
  static LinkEngine read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<Engine>()!.notifier!;
}

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

// ── د حاضرۍ حالت: یو رنګ، یوه نښه، یو نوم — هر ځای یو شان ─────────

extension StatusLook on String {
  Color get statusColor => switch (this) {
    'present' || 'approved' || 'paid' || 'passed' => M.success,
    'late' || 'pending' || 'partial' || 'unpaid' => M.warning,
    'absent' || 'rejected' || 'failed' => M.danger,
    'leave' => M.info,
    _ => const Color(0xFF8A90A6),
  };
  IconData get statusIcon => switch (this) {
    'present' || 'approved' || 'paid' || 'passed' => Icons.check_rounded,
    'late' || 'pending' => Icons.schedule_rounded,
    'absent' || 'rejected' || 'failed' => Icons.close_rounded,
    'leave' => Icons.event_available_rounded,
    _ => Icons.remove_rounded,
  };
}

String attWord(String s) => switch (s) {
  'present' => tr('حاضر'),
  'late' => tr('ناوخته'),
  'absent' => tr('غیرحاضر'),
  'leave' => tr('رخصت'),
  _ => tr('نه ده ثبت شوې'),
};

/// د پاڼې د پیل خوا — کله چې د متن خپل لوری بل وي.
TextAlign startOf(BuildContext c) => Directionality.of(c) == TextDirection.rtl
    ? TextAlign.right
    : TextAlign.left;

/// لاتیني نومونه په «» کې (د تلیفون تڼۍ) د پښتو جملې په منځ کې نه ماتېږي.
String keepNames(String s) => s.replaceAllMapped(
  RegExp('([«“])([^»”]*[A-Za-z][^»”]*)([»”])'),
  (m) => '${m[1]}${ltr(m[2]!)}${m[3]}',
);

// ── چوکاټونه ─────────────────────────────────────────────

/// یوه پاڼه د سر له نوم سره.
class PageFrame extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? bottom;

  /// `child` پخپله لیست دی (خپل scroll لري).
  final bool list;
  const PageFrame({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.bottom,
    this.list = false,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    bottomNavigationBar: bottom == null
        ? null
        : SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                12 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: bottom,
            ),
          ),
    body: SafeArea(
      child: list
          ? child
          : ListView(padding: const EdgeInsets.all(16), children: [child]),
    ),
  );
}

class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  const Box({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Material(
      color: color ?? p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(M.radiusLg),
        side: color == null ? BorderSide(color: p.line) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class Heading extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const Heading(this.text, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, top: 22, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: context.pal.ink,
            ),
          ),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                action!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// رنګه وړه نښه له لیکنې سره.
class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill(this.text, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = Color.lerp(color, dark ? Colors.white : Colors.black, 0.22)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: ink),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.6,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class IconMark extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconMark(this.icon, this.color, {super.key, this.size = 42});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(size * 0.32),
    ),
    child: Icon(icon, size: size * 0.52, color: color),
  );
}

/// د لیست کرښه: نښه، نوم، تفصیل، پای.
class Line extends StatelessWidget {
  final Widget? lead;
  final String title;
  final String? detail;
  final Widget? trail;
  final VoidCallback? onTap;
  final int detailLines;

  /// متن د ښوونځي دی (پیغام، خبرتیا) — په خپل لوري لوستل کېږي، که اپ په
  /// بله ژبه هم وي.
  final bool told;
  const Line({
    super.key,
    this.lead,
    required this.title,
    this.detail,
    this.trail,
    this.onTap,
    this.detailLines = 2,
    this.told = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            if (lead != null) ...[lead!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  if (detail != null && detail!.isNotEmpty)
                    Text(
                      detail!,
                      maxLines: detailLines,
                      textDirection: told ? directionOf(detail!) : null,
                      textAlign: startOf(context),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.6,
                        color: p.muted,
                      ),
                    ),
                ],
              ),
            ),
            if (trail != null) ...[const SizedBox(width: 10), trail!],
          ],
        ),
      ),
    );
  }
}

/// څو کرښې په یوه چوکاټ کې، د نریو کرښو سره.
class Lines extends StatelessWidget {
  final List<Widget> children;
  const Lines(this.children, {super.key});

  @override
  Widget build(BuildContext context) => Box(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const Divider(indent: 14, endIndent: 14),
          c,
        ],
      ],
    ),
  );
}

class Nothing extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  const Nothing(this.icon, this.title, {super.key, this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 20),
      child: Column(
        children: [
          IconMark(icon, p.faint, size: 64),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          if (text != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, height: 1.8, color: p.muted),
              ),
            ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 16), child: action),
        ],
      ),
    );
  }
}

/// د ماشوم انځور، یا د نوم لومړی توری.
class Face extends StatelessWidget {
  final String name;
  final Child? child;
  final double size;
  const Face(this.name, {super.key, this.child, this.size = 46});

  @override
  Widget build(BuildContext context) {
    final photo = child?.photo;
    final r = BorderRadius.circular(size * 0.34);
    if (photo != null) {
      return ClipRRect(
        borderRadius: r,
        child: Image.memory(
          photo,
          width: size,
          height: size,
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.3),
          gaplessPlayback: true,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        ),
      );
    }
    final t = name.trim();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: const LinearGradient(colors: M.gradIndigo),
      ),
      child: Text(
        t.isEmpty ? '؟' : String.fromCharCode(t.runes.first),
        style: TextStyle(
          fontSize: size * 0.42,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// پرمختګ — نرمه کرښه.
class Meter extends StatelessWidget {
  final double value;
  final Color color;
  const Meter(this.value, {super.key, required this.color});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: LinearProgressIndicator(
      value: value.clamp(0, 1),
      minHeight: 7,
      color: color,
      backgroundColor: color.withValues(alpha: 0.14),
    ),
  );
}

// ── اړیکه: یوه کرښه چې تل رښتیا وايي ─────────────────────

/// «۵ دقیقې مخکې تازه شو» — یا ښکاره ستونزه، په ساده ژبه.
class FreshLine extends StatelessWidget {
  final PhoneLink link;
  final Color? color;
  const FreshLine(this.link, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final now = e.now();
    final t = e.trouble(link);
    final waiting = link.queue.length;
    final seen = link.schoolSeen;
    // تلیفون روغ دی، خو د ښوونځي کمپیوټر له ډېره وخته نه دی وصل شوی.
    final quiet =
        t == null &&
        !e.viaLan(link) &&
        seen != null &&
        now.difference(seen).inHours >= 24;
    final (icon, text, tint) = link.revoked
        ? (Icons.link_off_rounded, tr('ښوونځي دا تلیفون لرې کړی'), M.danger)
        : t != null
        ? (
            Icons.cloud_off_rounded,
            link.syncedAt == null
                ? tr('انټرنټ نشته')
                : tr('انټرنټ نشته · تازه: {0}', [agoWord(link.syncedAt!, now)]),
            M.warning,
          )
        : quiet
        ? (
            Icons.history_rounded,
            tr('ښوونځي وروستی ځل معلومات لېږلي: {0}', [dayWord(seen, now)]),
            M.warning,
          )
        : e.busy(link) && link.syncedAt == null
        ? (Icons.sync_rounded, tr('معلومات راځي…'), M.info)
        : (
            e.viaLan(link) ? Icons.wifi_rounded : Icons.cloud_done_rounded,
            link.syncedAt == null
                ? tr('نښلول شوی')
                : tr('تازه: {0}', [agoWord(link.syncedAt!, now)]),
            M.success,
          );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: tint),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            waiting > 0 && t != null
                ? '$text · ${tr('{0} غوښتنې په تمه', [waiting])}'
                : text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: color ?? context.pal.muted),
          ),
        ),
      ],
    );
  }
}

/// ښوونځي دا تلیفون لرې کړی — ښکاره، له حل سره.
class RevokedNote extends StatelessWidget {
  final VoidCallback onJoin;
  const RevokedNote({super.key, required this.onJoin});

  @override
  Widget build(BuildContext context) => Box(
    color: M.danger.withValues(alpha: 0.1),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('ښوونځي دا تلیفون لرې کړی'),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: context.pal.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          tr(
            'نوي معلومات نه راځي. که دا تېروتنه وي، له ښوونځي نوې بلنه وغواړئ.',
          ),
          style: TextStyle(
            fontSize: 13.5,
            height: 1.8,
            color: context.pal.inkSoft,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: onJoin, child: Text(tr('نوې بلنه لرم'))),
      ],
    ),
  );
}

/// ښکته راښکل = تازه کول، په هره پاڼه کې.
class Pull extends StatelessWidget {
  final PhoneLink link;
  final List<Widget> children;
  final EdgeInsets padding;
  const Pull({
    super.key,
    required this.link,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 28),
  });

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {
      final e = Engine.read(context);
      final ok = await e.refresh(link);
      if (!ok && context.mounted) say(context, troubleWord(e.trouble(link)));
    },
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      children: children,
    ),
  );
}

// ── خبرې ─────────────────────────────────────────────────

void say(BuildContext context, String text, {bool good = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: const TextStyle(fontFamily: M.fontFamily, fontSize: 14),
        ),
        backgroundColor: good ? const Color(0xFF0B7F59) : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

String troubleWord(LinkFailure? e) => switch (e?.problem) {
  null => tr('ونه شو. بیا هڅه وکړئ.'),
  LinkProblem.offline => tr(
    'انټرنټ نشته. وروستي معلومات پر ځای دي؛ کله چې انټرنټ راشي، پخپله تازه کېږي.',
  ),
  LinkProblem.unknownCode => tr(
    'دا کوډ ونه پېژندل شو، یا يې وخت تېر دی. له ښوونځي نوی کوډ وغواړئ.',
  ),
  LinkProblem.usedUp => tr('دا بلنه دمخه کارول شوې ده. له ښوونځي بله وغواړئ.'),
  LinkProblem.revoked => tr('ښوونځي دا تلیفون لرې کړی'),
  LinkProblem.unknownPhone => tr('ښوونځی دا تلیفون نه پېژني. نوې بلنه وغواړئ.'),
  LinkProblem.busy => tr(
    'ډېرې غوښتنې یوځای راغلې. یوه دقیقه وروسته بیا هڅه وکړئ.',
  ),
  LinkProblem.strange => tr('هلته ښوونځی ونه موندل شو. پته یا انټرنټ وګورئ.'),
};

/// هغه چې ښوونځي ځواب کې وویل (`why`).
String whyWord(String? why) => switch (why) {
  'dates' => tr('نېټې سمې نه دي.'),
  'gone' => tr('دا نور نشته.'),
  'decided' => tr('ښوونځي دمخه پرېکړه کړې ده.'),
  'permission' => tr('ستاسو حساب دا اجازه نه لري.'),
  'empty' => tr('متن تش دی.'),
  'nobody' => tr('هېڅ نښلول شوی کور ونه موندل شو.'),
  'child' => tr('دا ماشوم ستاسو په تړاو کې نشته.'),
  _ => tr('ښوونځي دا کار ونه کړ. بیا هڅه وکړئ.'),
};

Future<void> call(BuildContext context, String phone) async {
  final u = Uri(scheme: 'tel', path: latinDigits(phone).replaceAll(' ', ''));
  try {
    if (await launchUrl(u)) return;
  } on Object {
    // لاندې.
  }
  if (context.mounted) say(context, num_(phone));
}

/// یوه پوښتنه: هو / نه.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String yes,
  bool danger = false,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => Sheet(
        title: title,
        children: [
          Text(
            text,
            style: TextStyle(fontSize: 14, height: 1.8, color: c.pal.inkSoft),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(backgroundColor: M.danger)
                : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('نه')),
          ),
        ],
      ),
    ) ??
    false;

class Sheet extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const Sheet({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.pal.line,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: context.pal.ink,
              ),
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    ),
  );
}
