import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../link/link_hub.dart';
import '../../link/relay_sync.dart';
import '../../server/local_server.dart';
import 'link_status.dart';

/// **د اړیکې تنظیمات** — یو ځل، د هغه چا لپاره چې پوست‌بکس يې جوړ کړی.
/// نور کارکوونکي دې کړکۍ ته هېڅ اړتیا نه لري.
class LinkSettingsDialog extends StatefulWidget {
  final LinkHub hub;
  const LinkSettingsDialog({super.key, required this.hub});

  @override
  State<LinkSettingsDialog> createState() => _LinkSettingsDialogState();
}

class _LinkSettingsDialogState extends State<LinkSettingsDialog> {
  final _relay = TextEditingController();
  bool _busy = false, _saved = false;
  String? _error;

  LinkHub get hub => widget.hub;

  @override
  void initState() {
    super.initState();
    _relay.text = hub.routes.relay?.toString() ?? '';
  }

  @override
  void dispose() {
    _relay.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _relay.text.trim();
    if (text.isNotEmpty && LinkHub.parseRelay(text) == null) {
      setState(
        () => _error = tr('پته باید داسې وي: {0}', [
          ltrText('https://post.example.com'),
        ]),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    try {
      await hub.setRelay(text);
      if (!mounted) return;
      setState(() => _saved = true);
    } on RelayFailure catch (e) {
      if (!mounted) return;
      final t = relayTrouble(context, e);
      setState(() => _error = '${t.title}. ${t.fix}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// د ویندوز فایروال قاعده — د ویندوز پوښتنې (UAC) ته کارن «هو» وايي.
  Future<void> _firewall() async {
    setState(() => _busy = true);
    try {
      final r = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        "Start-Process cmd -ArgumentList '/c ${hub.server.firewallCommand()}'"
            ' -Verb RunAs -Wait',
      ]);
      if (!mounted) return;
      showToast(
        context,
        r.exitCode == 0
            ? tr('قاعده زیاته شوه — اوس له تلیفونه بیا هڅه وکړئ.')
            : tr('قاعده زیاته نه شوه. لاندې کرښه پخپله وځغلوئ.'),
        color: r.exitCode == 0 ? AppColors.success : AppColors.warning,
      );
    } on Object catch (e) {
      if (mounted) showToast(context, '$e', color: AppColors.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = S.of(context).locale;
    final server = hub.server;
    final stats = server.stats;
    final text = TextStyle(fontSize: 12.5, height: 1.8, color: p.inkSoft);
    return AppDialog(
      icon: Icons.settings_input_antenna_rounded,
      title: tr('د اړیکې تنظیمات'),
      hint: tr('یو ځل يې تنظیم کړئ — نور کارکوونکي ورته اړتیا نه لري.'),
      width: 620,
      viewOnly: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(Icons.markunread_mailbox_rounded, tr('د انټرنټ پوست‌بکس'), p),
          Text(
            tr(
              'دا په انټرنټ کې یو کوچنی خوندي ځای دی، د ښوونځي په خپل نامه. کمپیوټر پکې تړلي پاکټونه ږدي او یوازې د هماغه کور تلیفون يې پرانیستلی شي — پوست‌بکس پخپله نه نومونه لوستلی شي او نه نمرې.',
            ),
            style: text,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _relay,
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => setState(() {
                    _error = null;
                    _saved = false;
                  }),
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    hintText: 'https://post.example.com',
                    hintTextDirection: TextDirection.ltr,
                    prefixIcon: const Icon(Icons.link_rounded, size: 18),
                    isDense: true,
                    errorText: _error,
                    errorMaxLines: 4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(
                  _busy ? tr('ازمویل کېږي…') : tr('وازمویه او وساته'),
                ),
              ),
            ],
          ),
          if (_saved)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                hub.hasRelay
                    ? tr('پوست‌بکس ځواب ورکوي او وساتل شو.')
                    : tr('لرې شو — اوس یوازې د ښوونځي Wi‑Fi پاتې دی.'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.success,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            tr('د جوړولو لارښود د پروګرام په اسنادو کې دی: {0}', [
              ltrText('docs/MOBILE-CLOUD.md'),
            ]),
            style: TextStyle(fontSize: 11.5, color: p.muted),
          ),
          const SizedBox(height: 18),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 16),
          _head(Icons.wifi_rounded, tr('د ښوونځي په Wi‑Fi کې'), p),
          Text(
            !hub.isOn
                ? tr('اړیکه بنده ده.')
                : hub.lanError != null
                ? tr('دروازه پرانیستل نه شوه — بل پروګرام يې کاروي: {0}', [
                    hub.lanError,
                  ])
                : stats.silent
                ? tr(
                    'لا هېڅ تلیفون په Wi‑Fi کې نه دی راغلی. که تلیفون په همدې Wi‑Fi کې وي او بیا هم نه راځي، ډېر وخت د ویندوز فایروال لامل وي.',
                  )
                : tr('{0} تلیفونونه نېغ له کمپیوټر سره نښلېدلي — کار کوي.', [
                    locale.num(stats.clientIps.length),
                  ]),
            style: text,
          ),
          if (hub.routes.lan.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final u in hub.routes.lan)
                  ActionChip(
                    avatar: const Icon(Icons.copy_rounded, size: 14),
                    label: Text('$u', textDirection: TextDirection.ltr),
                    onPressed: () => copyText(context, '$u'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (Platform.isWindows) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _firewall,
                icon: const Icon(Icons.shield_rounded, size: 17),
                label: Text(tr('د فایروال قاعده زیاته کړه')),
              ),
            ),
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Row(
                textDirection: TextDirection.ltr,
                children: [
                  Expanded(
                    child: Text(
                      server.firewallCommand(port: LocalServer.defaultPort),
                      textDirection: TextDirection.ltr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: p.muted),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('کاپي'),
                    onPressed: () =>
                        copyText(context, server.firewallCommand()),
                    icon: Icon(Icons.copy_rounded, size: 15, color: p.muted),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            hub.appFile() == null
                ? tr(
                    'د اپ فایل ({0}) د ډیټابیس تر څنګ کېږدئ — بیا يې والدین له همدې کمپیوټره بې انټرنټه نصبولی شي.',
                    [ltrText('school-app.apk')],
                  )
                : tr(
                    'د اپ فایل شته — والدین يې په Wi‑Fi کې له همدې کمپیوټره نصبولی شي.',
                  ),
            style: TextStyle(fontSize: 11.5, height: 1.8, color: p.muted),
          ),
        ],
      ),
    );
  }

  Widget _head(IconData icon, String title, AppPalette p) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: p.ink,
          ),
        ),
      ],
    ),
  );
}
