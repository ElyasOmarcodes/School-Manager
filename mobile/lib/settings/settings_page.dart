import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:school_link/school_link.dart';

import '../core/alerts.dart';
import '../core/design.dart';
import '../core/engine.dart';
import '../core/notices.dart';
import '../core/tr.dart';
import '../join/join_page.dart';
import '../shared/kit.dart';

const appVersion = '1.0.0';

Future<void> openJoin(BuildContext context) =>
    push(context, const JoinPage(more: true));

/// د تلیفون هغه حالت چې خبرتیا پرې تړلې ده.
class PhoneState {
  final bool allowed, battery;
  final String maker;
  const PhoneState({
    required this.allowed,
    required this.battery,
    required this.maker,
  });

  /// په ازموینو کې بدلېږي.
  static Future<PhoneState> Function() load = _load;
  static const _channel = MethodChannel('school/phone');

  static Future<PhoneState> _load() async => PhoneState(
    allowed: await Alerts.allowed(),
    battery: await Alerts.freeOfBattery(),
    maker: !Alerts.supported
        ? ''
        : await _channel.invokeMethod<String>('maker') ?? '',
  );

  static Future<void> openBattery() async {
    if (Alerts.supported) await _channel.invokeMethod<void>('battery');
  }

  /// د هر شرکت تلیفون دا په بل نوم او بل ځای کې لري — همدا د خبرتیاوو د
  /// ناوخته کېدو تر ټولو عام دلیل دی.
  List<String> get steps => switch (maker) {
    'xiaomi' || 'redmi' || 'poco' => [
      tr('د دې اپ پر نښه ګوته ټینګه ونیسئ، بیا «App info».'),
      tr('«Autostart» چالان کړئ.'),
      tr('«Battery saver» کې «No restrictions» وټاکئ.'),
    ],
    'huawei' || 'honor' => [
      tr('د تلیفون «Settings › Battery › App launch» پرانیزئ.'),
      tr('دا اپ ومومئ او «Manage manually» ته يې واړوئ.'),
      tr(
        'درېواړه تڼۍ («Auto-launch»، «Secondary launch»، «Run in background») چالان کړئ.',
      ),
    ],
    'samsung' => [
      tr('د تلیفون «Settings › Battery › Background usage limits» پرانیزئ.'),
      tr('«Never sleeping apps» ته دا اپ ورزیات کړئ.'),
    ],
    'oppo' || 'realme' || 'oneplus' || 'vivo' || 'iqoo' => [
      tr('د دې اپ پر نښه ګوته ټینګه ونیسئ، بیا «App info».'),
      tr('«Battery usage» کې «Allow background activity» چالان کړئ.'),
      tr('که «Auto launch» وي، هغه هم چالان کړئ.'),
    ],
    'tecno' || 'infinix' || 'itel' || 'transsion' => [
      tr('د «Phone Master» اپ کې «Auto-start management» پرانیزئ.'),
      tr('دا اپ چالان کړئ.'),
    ],
    _ => [
      tr(
        'لاندې تڼۍ ووهئ، دا اپ ومومئ، او «Not optimized» یا «Unrestricted» وټاکئ.',
      ),
    ],
  };
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  PhoneState? _phone;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// د تلیفون له تنظیماتو بېرته راغلو — نوی حالت.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _look();
  }

  Future<void> _look() async {
    final s = await PhoneState.load();
    if (mounted) setState(() => _phone = s);
  }

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final p = context.pal;
    final s = _phone;
    final parent = e.links.any((l) => !l.isManager);
    return PageFrame(
      title: tr('تنظیمات'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(tr('ژبه')),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: LangChips(),
          ),
          Heading(tr('خبرتیاوې')),
          if (s != null && !s.allowed)
            Box(
              color: M.warning.withValues(alpha: 0.13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr('خبرتیاوې بندې دي'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    tr('تاسو به د غیرحاضرۍ او پیغامونو څخه خبر نه شئ.'),
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.8,
                      color: p.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () async {
                      await Alerts.askAllowed();
                      await _look();
                    },
                    child: Text(tr('خبرتیاوې چالان کړئ')),
                  ),
                ],
              ),
            ),
          if (s != null && s.allowed)
            Lines([
              if (parent)
                for (final k in NoticeKind.parent)
                  _Toggle(
                    k.label,
                    on: !e.prefs.muted.contains(k.name),
                    onChange: (v) => e.edit(
                      (x) => v ? x.muted.remove(k.name) : x.muted.add(k.name),
                    ),
                  ),
              Line(
                lead: IconMark(
                  Icons.battery_charging_full_rounded,
                  s.battery ? M.success : M.warning,
                  size: 38,
                ),
                title: s.battery
                    ? tr('خبرتیاوې پر وخت راځي')
                    : tr('خبرتیاوې ناوخته راځي؟'),
                detail: s.battery
                    ? tr('تلیفون دې اپ ته په شا کې اجازه ورکړې.')
                    : tr(
                        'ځینې تلیفونونه د بټرۍ لپاره اپونه ویده کوي. دلته يې سم کړئ.',
                      ),
                trail: const Icon(Icons.chevron_right_rounded),
                onTap: () => push(context, BatteryPage(phone: s)),
              ),
            ]),
          Heading(tr('بڼه')),
          SegmentedButton<String?>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: null, label: Text(tr('د تلیفون په څېر'))),
              ButtonSegment(value: 'light', label: Text(tr('روښانه'))),
              ButtonSegment(value: 'dark', label: Text(tr('تیاره'))),
            ],
            selected: {e.prefs.theme},
            onSelectionChanged: (v) => e.edit((x) => x.theme = v.first),
          ),
          Heading(tr('نښلول شوي ښوونځي')),
          Lines([
            for (final l in e.links)
              Line(
                lead: IconMark(
                  l.isManager
                      ? Icons.admin_panel_settings_rounded
                      : Icons.family_restroom_rounded,
                  l.id == e.current?.id ? M.primary : p.faint,
                ),
                title: l.schoolName,
                detail: l.revoked
                    ? tr('ښوونځي دا تلیفون لرې کړی')
                    : [
                        l.isManager ? tr('مدیر') : tr('کور'),
                        if (l.person.isNotEmpty) l.person,
                      ].join(' · '),
                onTap: () {
                  e.select(l);
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
                trail: IconButton(
                  tooltip: tr('تړاو لرې کړئ'),
                  onPressed: () => _remove(context, e, l),
                  icon: Icon(Icons.link_off_rounded, color: p.muted),
                ),
              ),
            Line(
              lead: const IconMark(Icons.add_link_rounded, M.success),
              title: tr('بل ښوونځی ونښلوئ'),
              onTap: () => openJoin(context),
            ),
          ]),
          const SizedBox(height: 22),
          Text(
            '${tr('نسخه {0}', [num_(appVersion)])}\n'
            '${tr('ستاسو معلومات یوازې په همدې تلیفون او د ښوونځي په کمپیوټر کې دي.')}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.8, color: p.faint),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, LinkEngine e, PhoneLink l) async {
    if (!await confirm(
      context,
      title: tr('له {0} تړاو لرې شي؟', [l.schoolName]),
      text: tr(
        'له دې وروسته به خبرتیاوې نه راځي. د بیا نښلولو لپاره به نوې بلنه پکار وي.',
      ),
      yes: tr('هو، لرې يې کړئ'),
      danger: true,
    )) {
      return;
    }
    await e.remove(l);
    if (context.mounted && e.links.isEmpty) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }
}

class _Toggle extends StatelessWidget {
  final String text;
  final bool on;
  final void Function(bool) onChange;
  const _Toggle(this.text, {required this.on, required this.onChange});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChange(!on),
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 5, 8, 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr(text),
              style: TextStyle(fontSize: 14.5, color: context.pal.ink),
            ),
          ),
          Switch(value: on, onChanged: onChange),
        ],
      ),
    ),
  );
}

/// «خبرتیاوې ناوخته راځي؟» — د همدې تلیفون د شرکت لپاره دقیق ګامونه.
class BatteryPage extends StatelessWidget {
  final PhoneState phone;
  const BatteryPage({super.key, required this.phone});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return PageFrame(
      title: tr('خبرتیاوې پر وخت'),
      bottom: FilledButton(
        onPressed: PhoneState.openBattery,
        child: Text(tr('د تلیفون تنظیمات پرانیزئ')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(
              'تلیفون د بټرۍ د ساتلو لپاره ځینې اپونه ویده کوي، نو خبرتیا ناوخته رسېږي. دا یو ځل سم کړئ:',
            ),
            style: TextStyle(fontSize: 14.5, height: 1.9, color: p.inkSoft),
          ),
          const SizedBox(height: 16),
          for (final (i, t) in phone.steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Box(
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: M.primary.withValues(alpha: 0.13),
                      child: Text(
                        num_(i + 1),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        keepNames(t),
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.8,
                          color: p.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// له لومړي نښلولو وروسته یو ځل: ولې خبرتیا، بیا د اندروید پوښتنه.
Future<void> askAlertsOnce(BuildContext context) async {
  final e = Engine.read(context);
  if (e.prefs.askedAlerts || !Alerts.supported) return;
  await e.edit((p) => p.askedAlerts = true);
  if (await Alerts.allowed() || !context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    builder: (_) => const AlertsSheet(),
  );
}

class AlertsSheet extends StatelessWidget {
  const AlertsSheet({super.key});

  @override
  Widget build(BuildContext context) => Sheet(
    title: tr('خبرتیاوې چالان کړئ'),
    children: [
      for (final (icon, color, t) in [
        (
          Icons.person_off_rounded,
          M.danger,
          tr('که ماشوم ښوونځي ته ونه رسېږي — سمدلاسه'),
        ),
        (Icons.campaign_rounded, M.primary, tr('د ښوونځي اعلانونه')),
        (Icons.workspace_premium_rounded, M.success, tr('د ازموینو نمرې')),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              IconMark(icon, color, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.6,
                    color: context.pal.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () async {
          await Alerts.askAllowed();
          if (context.mounted) Navigator.pop(context);
        },
        child: Text(tr('هو، خبر مې کړئ')),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('اوس نه')),
      ),
    ],
  );
}
