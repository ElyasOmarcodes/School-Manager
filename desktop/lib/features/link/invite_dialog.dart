import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../data/db/database.dart';
import '../../link/homes.dart';
import '../../link/link_hub.dart';
import '../../link/link_store.dart';
import 'invite_slips.dart';
import 'link_status.dart';

String childrenText(Home h) => h.children.map((c) => c.name).join('، ');

InviteSlip slipOf(LinkHub hub, Home h, Ticket t) => InviteSlip(
  link: hub.linkOf(t)!,
  code: t.code,
  title: childrenText(h),
  detail: [
    ?h.children.first.className,
    tr('سرپرست: {0}', [h.name]),
  ].join('  ·  '),
  until: t.invite.expiresAt,
);

/// **یو کور** — تلیفونونه يې، او د نوي تلیفون بلنه.
class HomeDialog extends StatelessWidget {
  final LinkHub hub;
  final Home home;
  final int guardianId;
  final int? byUserId;
  final Letterhead head;
  final DateTime Function() now;
  const HomeDialog({
    super.key,
    required this.hub,
    required this.home,
    required this.guardianId,
    required this.byUserId,
    required this.head,
    required this.now,
  });

  @override
  Widget build(BuildContext context) => _LinkDialog(
    hub: hub,
    now: now,
    color: AppColors.modLeave,
    icon: Icons.family_restroom_rounded,
    title: childrenText(home),
    hint: tr('سرپرست: {0}', [home.name]),
    mine: (d) => d.guardianId == guardianId,
    ticket: (fresh) async => (await hub.inviteParents(
      [guardianId],
      byUserId: byUserId,
      fresh: fresh,
    )).single,
    steps: [
      tr(
        'کور دې د تلیفون په کمره دا نښه وګوري — یا لاندې لینک ورته په واټساپ کې ولېږئ.',
      ),
      tr('اپ نصبوي او پرانیزي — ماشومان يې پخپله ښکاري.'),
      tr(
        'پلار، مور او نور: هر یو په خپل تلیفون کې همدا کوډ کارولی شي (تر {0} تلیفونونو).',
        [S.of(context).locale.num(LinkStore.parentPhones)],
      ),
    ],
    message: (link, code) => tr(
      '{0}\n\nد {1} حاضري، نمرې او خبرتیاوې په خپل تلیفون کې وګورئ:\n{2}\n\nکوډ: {3}',
      [head.name, childrenText(home), link, code],
    ),
    onPrint: (t) => printInviteSlips([slipOf(hub, home, t)], head: head),
  );
}

/// **د مدیر، سرمعلم یا استاد خپل تلیفون.** کوډ يې یوازې یو تلیفون مني او
/// دوه ورځې کار کوي — ځکه چې د ټول ښوونځي معلومات ښیي.
class MyPhoneDialog extends StatelessWidget {
  final LinkHub hub;
  final int userId;
  final String name;
  final DateTime Function() now;
  const MyPhoneDialog({
    super.key,
    required this.hub,
    required this.userId,
    required this.name,
    required this.now,
  });

  @override
  Widget build(BuildContext context) => _LinkDialog(
    hub: hub,
    now: now,
    color: AppColors.primary,
    icon: Icons.admin_panel_settings_rounded,
    title: tr('زما تلیفون'),
    hint: name,
    mine: (d) => d.userId == userId,
    ticket: (_) => hub.inviteManager(userId, byUserId: userId),
    steps: [
      tr('د خپل تلیفون په کمره دا نښه وګورئ.'),
      tr('اپ نصب کړئ او پرانیزئ — نور څه نه غواړي.'),
      tr('دا کوډ یوازې یو تلیفون مني. بل چا ته يې مه ښیئ.'),
    ],
  );
}

class _LinkDialog extends StatefulWidget {
  final LinkHub hub;
  final DateTime Function() now;
  final IconData icon;
  final Color color;
  final String title;
  final String? hint;
  final bool Function(Device) mine;
  final Future<Ticket> Function(bool fresh) ticket;
  final List<String> steps;
  final String Function(String link, String code)? message;
  final Future<void> Function(Ticket)? onPrint;
  const _LinkDialog({
    required this.hub,
    required this.now,
    required this.icon,
    required this.color,
    required this.title,
    required this.mine,
    required this.ticket,
    required this.steps,
    this.hint,
    this.message,
    this.onPrint,
  });

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> with LiveReload<_LinkDialog> {
  List<Device>? _phones;
  Ticket? _ticket;
  bool _busy = false;

  /// د دې کړکۍ له پرانیستلو وروسته نوی تلیفون راغی.
  String? _joined;

  LinkHub get hub => widget.hub;

  @override
  void initState() {
    super.initState();
    watchTables(hub.db, [hub.db.devices], _load);
    _load();
    // کارن همدلته ولاړ دی او تلیفون همدا اوس نښه لولي — ژر ژر وګوره.
    _look = Timer.periodic(const Duration(seconds: 5), (t) {
      if (t.tick > 120) return t.cancel();
      if (_ticket != null && hub.hasRelay) unawaited(hub.sync());
    });
  }

  late final Timer _look;

  @override
  void dispose() {
    _look.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final list = (await hub.store.devices()).where(widget.mine).toList();
    if (!mounted) return;
    final before = _phones;
    setState(() {
      if (before != null) {
        final known = {for (final d in before) d.id};
        final fresh = list.where((d) => !known.contains(d.id)).firstOrNull;
        if (fresh != null) {
          _joined = fresh.name;
          _ticket = null;
        }
      }
      _phones = list;
    });
    if (before == null && list.isEmpty) await _invite(false);
  }

  Future<void> _invite(bool fresh) async {
    setState(() => _busy = true);
    final t = await widget.ticket(fresh);
    if (!mounted) return;
    setState(() {
      _ticket = t;
      _joined = null;
      _busy = false;
    });
  }

  Future<void> _revoke(Device d) async {
    final go = await confirmDialog(
      context,
      title: tr('دا تلیفون لرې شي؟'),
      detail: tr(
        '«{0}» به نور هېڅ معلومات نه اخلي. که بیا پکار شي، نوی کوډ غواړي.',
        [d.name],
      ),
      yes: tr('لرې يې کړه'),
      icon: Icons.phonelink_erase_rounded,
    );
    if (!go) return;
    await hub.store.revoke(d.id, now: widget.now());
    unawaited(hub.sync());
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phones = _phones;
    final ticket = _ticket;
    return AppDialog(
      icon: widget.icon,
      color: widget.color,
      title: widget.title,
      hint: widget.hint,
      width: 640,
      viewOnly: true,
      extraActions: [
        if (ticket != null && widget.onPrint != null)
          TextButton.icon(
            onPressed: () => widget.onPrint!(ticket),
            icon: const Icon(Icons.print_rounded, size: 17),
            label: Text(tr('پاڼه چاپ کړه')),
          ),
        if (ticket != null)
          TextButton.icon(
            onPressed: _busy ? null : () => _invite(true),
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: Text(tr('نوی کوډ')),
          ),
      ],
      child: phones == null
          ? const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_joined != null) ...[
                  _note(
                    tr('«{0}» ونښلول شو. اوس هر څه پخپله رسېږي.', [_joined]),
                    AppColors.success,
                    Icons.check_circle_rounded,
                  ),
                  const SizedBox(height: 14),
                ],
                for (final d in phones) _phone(d, p),
                if (phones.isNotEmpty && ticket == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _invite(false),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(tr('بل تلیفون ونښلوه')),
                    ),
                  ),
                if (ticket != null) ...[
                  if (phones.isNotEmpty) const SizedBox(height: 16),
                  _invitation(ticket, p),
                ] else if (_busy && phones.isEmpty)
                  const SizedBox(
                    height: 220,
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
    );
  }

  Widget _note(String text, Color color, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.7,
              color: context.palette.ink,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _phone(Device d, AppPalette p) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsetsDirectional.fromSTEB(13, 9, 6, 9),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      border: Border.all(color: p.line),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.phone_android_rounded,
          size: 19,
          color: AppColors.success,
        ),
        const SizedBox(width: 11),
        Expanded(
          child: TwoLine(
            d.name,
            d.lastSeenAt == null
                ? tr('نښلول شوی: {0}', [context.cal.long(d.pairedAt)])
                : tr('وروستی ځل: {0}', [
                    agoText(context, d.lastSeenAt!, widget.now()),
                  ]),
          ),
        ),
        IconButton(
          tooltip: tr('لرې يې کړه'),
          onPressed: () => _revoke(d),
          icon: Icon(Icons.phonelink_erase_rounded, size: 18, color: p.muted),
        ),
      ],
    ),
  );

  Widget _invitation(Ticket t, AppPalette p) {
    final link = hub.linkOf(t);
    if (link == null) {
      return _note(
        tr(
          'دا کمپیوټر لا نه په Wi‑Fi کې دی او نه د انټرنټ پوست‌بکس لري — تلیفون به يې ونه مومي.',
        ),
        AppColors.warning,
        Icons.wifi_off_rounded,
      );
    }
    final code = t.pretty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.line),
              ),
              child: QrImageView(
                data: link,
                size: 188,
                padding: EdgeInsets.zero,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF1B1F2A),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF1B1F2A),
                ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, s) in widget.steps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 10.5,
                            backgroundColor: widget.color.withValues(
                              alpha: 0.13,
                            ),
                            child: Text(
                              S.of(context).locale.num(i + 1),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: widget.color,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              s,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.7,
                                color: p.inkSoft,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (widget.message != null)
                        FilledButton.icon(
                          onPressed: () =>
                              copyText(context, widget.message!(link, code)),
                          icon: const Icon(Icons.chat_rounded, size: 16),
                          label: Text(tr('د واټساپ پیغام کاپي')),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => copyText(context, link),
                        icon: const Icon(Icons.link_rounded, size: 17),
                        label: Text(tr('یوازې لینک')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.surfaceAlt,
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          ),
          child: Row(
            children: [
              Text(
                tr('یا کوډ:'),
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
              const SizedBox(width: 12),
              Expanded(child: CodeText(t.code)),
              const SizedBox(width: 12),
              Text(
                tr('تر {0}', [context.cal.long(t.invite.expiresAt)]),
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ],
          ),
        ),
        if (!hub.hasRelay) ...[
          const SizedBox(height: 10),
          _note(
            tr(
              'دا بلنه یوازې هغه وخت کار کوي چې تلیفون د ښوونځي په Wi‑Fi کې وي.',
            ),
            AppColors.warning,
            Icons.wifi_rounded,
          ),
        ],
      ],
    );
  }
}
