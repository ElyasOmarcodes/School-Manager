import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:school_link/school_link.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../link/link_hub.dart';
import '../../link/relay_sync.dart';

/// «همدا اوس»، «۱۲ دقیقې مخکې»، یا نېټه.
String agoText(BuildContext context, DateTime at, DateTime now) {
  final locale = S.of(context).locale;
  final d = now.difference(at);
  if (d.inMinutes < 2) return tr('همدا اوس');
  if (d.inMinutes < 60) {
    return tr('{0} دقیقې مخکې', [locale.num(d.inMinutes)]);
  }
  if (d.inHours < 24) {
    return tr('{0} {0|ساعت|ساعته} مخکې', [locale.num(d.inHours)]);
  }
  if (d.inDays < 30) return tr('{0} مخکې', [locale.days(d.inDays)]);
  return context.cal.long(at);
}

/// څه پېښ دي، او څه باید وشي — په ساده ژبه.
({String title, String fix}) relayTrouble(
  BuildContext context,
  RelayFailure e,
) => switch (e.problem) {
  RelayProblem.offline => (
    title: tr('انټرنټ نشته'),
    fix: tr(
      'هېڅ شی نه ورکېږي: خبرتیاوې انتظار کوي او کله چې انټرنټ راشي، پخپله ځي. د ښوونځي په Wi‑Fi کې تلیفونونه همدا اوس هم کار کوي.',
    ),
  ),
  RelayProblem.clock => (
    title: tr('د کمپیوټر نېټه یا ساعت غلط دی'),
    fix: tr(
      'د ویندوز نېټه او ساعت سم کړئ — بیا پخپله نښلي. (د زاړه کمپیوټر بېټرۍ ډېر وخت همدا ستونزه جوړوي.)',
    ),
  ),
  RelayProblem.strange => (
    title: tr('دا پته د ښوونځي پوست‌بکس نه دی'),
    fix: tr('پته بیا وګورئ — ښايي یو توری پکې غلط وي.'),
  ),
  RelayProblem.refused => (
    title: tr('پوست‌بکس دا ښوونځی نه مني'),
    fix: tr(
      'د پوست‌بکس پته باید د ثبت له کلي سره ولیکل شي. له هغه چا يې وغواړئ چې پوست‌بکس يې جوړ کړی.',
    ),
  ),
  RelayProblem.otherComputer => (
    title: tr('همدا ډیټابیس پر بل کمپیوټر هم کار کوي'),
    fix: e.seen == null
        ? tr(
            'یوازې یو کمپیوټر کورونو ته خبر لېږلی شي. که دا اوس ستاسو اصلي کمپیوټر وي، لاندې يې ومنئ.',
          )
        : tr(
            'هغه بل کمپیوټر وروستی ځل په {0} وصل و. یوازې یو کمپیوټر کورونو ته خبر لېږلی شي. که دا اوس ستاسو اصلي کمپیوټر وي، لاندې يې ومنئ.',
            [context.cal.long(e.seen!)],
          ),
  ),
  RelayProblem.busy => (
    title: tr('پوست‌بکس اوس بوخت دی'),
    fix: tr('څو دقیقې وروسته پخپله بیا هڅه کېږي.'),
  ),
};

/// **د اړیکې ژوندۍ نقشه** — کمپیوټر، پوست‌بکس، کورونه. یو نظر بس دی چې
/// پوه شئ چېرته کار ودرېد.
class LinkMap extends StatelessWidget {
  final LinkHub hub;
  final DateTime now;
  final int linked;
  final bool busy;

  /// `null` = اجازه نه لري.
  final VoidCallback? onToggle, onSettings, onTakeover;

  const LinkMap({
    super.key,
    required this.hub,
    required this.now,
    required this.linked,
    this.busy = false,
    this.onToggle,
    this.onSettings,
    this.onTakeover,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = S.of(context).locale;
    final e = hub.relayError;
    final on = hub.isOn;
    final trouble = on && e != null ? relayTrouble(context, e) : null;

    final Color color;
    final String title, body;
    if (!on) {
      color = p.muted;
      title = tr('اړیکه بنده ده');
      body = tr(
        'یو ځل يې چالان کړئ — بیا د هرې ورځې حاضري، نمرې او خبرتیاوې پخپله د کورونو تلیفونونو ته ځي.',
      );
    } else if (trouble != null) {
      color = AppColors.warning;
      title = trouble.title;
      body = trouble.fix;
    } else if (!hub.hasRelay) {
      color = AppColors.warning;
      title = tr('یوازې د ښوونځي په Wi‑Fi کې کار کوي');
      body = tr(
        'کور له لرې خبرتیا نه شي اخیستلای. د دې لپاره یو ځل د انټرنټ پوست‌بکس وټاکئ.',
      );
    } else if (hub.lastSync == null) {
      color = AppColors.info;
      title = tr('نښلول روان دي…');
      body = tr('یوه شېبه — ستاسو پوست‌بکس ډکېږي.');
    } else {
      color = AppColors.success;
      title = tr('هر څه کار کوي');
      body = tr(
        'کورونه له هر ځایه تازه معلومات اخلي — حتی کله چې دا کمپیوټر بند وي. وروستی لېږل: {0}.',
        [agoText(context, hub.lastSync!, now)],
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Node(
                icon: Icons.desktop_windows_rounded,
                title: tr('دا کمپیوټر'),
                sub: on ? tr('چالان') : tr('بند'),
                color: on ? AppColors.success : p.muted,
              ),
              _Wire(
                color: !on
                    ? p.line
                    : hub.online
                    ? AppColors.success
                    : hub.hasRelay
                    ? AppColors.warning
                    : p.line,
                broken: on && trouble != null,
                label: hub.syncing ? tr('لېږل کېږي…') : tr('انټرنټ'),
              ),
              _Node(
                icon: Icons.markunread_mailbox_rounded,
                title: tr('پوست‌بکس'),
                sub: hub.hasRelay
                    ? ltrText(hub.shared.relay!.host)
                    : tr('نه دی ټاکل شوی'),
                color: !hub.hasRelay || !on
                    ? p.muted
                    : trouble != null
                    ? AppColors.warning
                    : AppColors.success,
              ),
              _Wire(
                color: on && (hub.hasRelay || hub.server.isRunning)
                    ? AppColors.success
                    : p.line,
                label: on && hub.server.isRunning
                    ? tr('انټرنټ یا Wi‑Fi')
                    : tr('انټرنټ'),
              ),
              _Node(
                icon: Icons.phone_android_rounded,
                title: tr('د کورونو تلیفونونه'),
                sub: tr('{0} {0|کور|کورونه} نښلول شوي', [
                  locale.grouped(linked),
                ]),
                color: linked > 0 ? AppColors.success : p.muted,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(AppTheme.radius),
            ),
            child: Row(
              children: [
                Icon(
                  !on
                      ? Icons.power_settings_new_rounded
                      : trouble != null
                      ? Icons.info_outline_rounded
                      : hub.online
                      ? Icons.check_circle_rounded
                      : Icons.wifi_rounded,
                  size: 21,
                  color: color,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.7,
                          color: p.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (on && e?.problem == RelayProblem.otherComputer)
                  _action(tr('همدا اصلي کمپیوټر دی'), onTakeover)
                else if (on && !hub.hasRelay)
                  _action(tr('پوست‌بکس وټاکئ'), onSettings),
                if (on)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: TextButton(
                      onPressed: busy ? null : onToggle,
                      child: Text(tr('بند يې کړه')),
                    ),
                  )
                else
                  FilledButton.icon(
                    onPressed: busy ? null : onToggle,
                    icon: const Icon(
                      Icons.power_settings_new_rounded,
                      size: 17,
                    ),
                    label: Text(tr('چالان يې کړه')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(String label, VoidCallback? go) =>
      FilledButton(onPressed: busy ? null : go, child: Text(label));
}

class _Node extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final Color color;
  const _Node({
    required this.icon,
    required this.title,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.11),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, size: 22, color: color),
        ),
        const SizedBox(width: 11),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 168),
          child: TwoLine(title, sub),
        ),
      ],
    );
  }
}

class _Wire extends StatelessWidget {
  final Color color;
  final String label;
  final bool broken;
  const _Wire({required this.color, required this.label, this.broken = false});

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      height: 50,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              Expanded(child: _line()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  broken ? Icons.link_off_rounded : Icons.sync_alt_rounded,
                  size: 17,
                  color: color,
                ),
              ),
              Expanded(child: _line()),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: context.palette.muted),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _line() => Container(
    height: 2.5,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

/// د ۱۶ شمېرو کوډ: غټ، څلور ډلې، تل له کیڼ لوري.
class CodeText extends StatelessWidget {
  final String code;
  final double size;
  const CodeText(this.code, {super.key, this.size = 22});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      InviteCode.pretty(code),
      textDirection: TextDirection.ltr,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.5,
        color: context.palette.ink,
      ),
    ),
  );
}

Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showToast(context, tr('کاپي شو.'));
}
