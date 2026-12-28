import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/utils/text_search.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../data/repositories/user_repository.dart' show Perm;
import '../../link/homes.dart';
import '../../link/link_hub.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import 'invite_dialog.dart';
import 'invite_slips.dart';
import 'link_settings.dart';
import 'link_status.dart';

/// **والدین او موبایل** — د ښوونځي او کور ترمنځ لار، په یوه پاڼه کې.
///
/// درې پوښتنې ځوابوي: ایا کار کوي؟ څوک لا نه دي نښلول شوي؟ دا کور څنګه
/// ونښلوم؟ هېڅ شبکه‌يي کلمه (پورټ، IP) نه غواړي — هغه د «تنظیمات» شاته دي.
class PhonesPage extends StatefulWidget {
  final LinkHub hub;
  final Session session;
  final AppConfig config;
  final ValueChanged<AppConfig> onConfigChanged;
  final Letterhead head;
  final DateTime Function() clock;
  const PhonesPage({
    super.key,
    required this.hub,
    required this.session,
    required this.config,
    required this.onConfigChanged,
    required this.head,
    required this.clock,
  });

  @override
  State<PhonesPage> createState() => _PhonesPageState();
}

class _PhonesPageState extends State<PhonesPage> with LiveReload<PhonesPage> {
  late final HomeRepository _repo = HomeRepository(hub.db);
  final _search = TextEditingController();
  List<Home>? _homes;
  int? _section;
  HomeState? _state;
  bool _quiet = false;
  bool _open = false, _busy = false;
  int _offset = 0;
  Timer? _tick;
  static const _page = 50;

  LinkHub get hub => widget.hub;
  bool get _admin => widget.session.permissions.can('settings', Perm.edit);
  bool get _canInvite =>
      widget.session.permissions.can('messages', Perm.create);

  @override
  void initState() {
    super.initState();
    final db = hub.db;
    hub.addListener(_changed);
    watchTables(db, [
      db.devices,
      db.linkInvites,
      db.guardians,
      db.studentGuardians,
      db.students,
      db.enrollments,
    ], _load);
    // «۳ دقیقې مخکې» باید رښتیا پاتې شي.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _changed());
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    hub.removeListener(_changed);
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final homes = await _repo.list(now: widget.clock());
    if (mounted) setState(() => _homes = homes);
  }

  bool _isQuiet(Home h) =>
      h.phones > 0 &&
      h.lastSeen != null &&
      widget.clock().difference(h.lastSeen!).inDays >= 7;

  List<Home> _shown(List<Home> all, {bool state = true}) => [
    for (final h in all)
      if ((_section == null ||
              h.children.any((c) => c.sectionId == _section)) &&
          (!state || _state == null || h.state == _state) &&
          (!_quiet || _isQuiet(h)) &&
          textHit(h.searchText, _search.text))
        h,
  ];

  void _filter(VoidCallback change) => setState(() {
    change();
    _offset = 0;
  });

  // ── کارونه ──────────────────────────────────────────────

  Future<void> _toggle() async {
    setState(() => _busy = true);
    hub.isOn ? await hub.stop() : await hub.start();
    widget.onConfigChanged(widget.config.copyWith(serverOn: hub.isOn));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _takeover() async {
    final go = await confirmDialog(
      context,
      title: tr('همدا اصلي کمپیوټر شي؟'),
      detail: tr(
        'له دې وروسته یوازې دا کمپیوټر کورونو ته خبر لېږي. په هغه بل کمپیوټر کې به همدا پیغام ښکاره شي. تلیفونونه بیا نښلولو ته اړتیا نه لري.',
      ),
      yes: tr('هو، همدا دی'),
      danger: false,
      icon: Icons.desktop_windows_rounded,
    );
    if (go) await hub.sync(takeover: true);
  }

  Future<void> _settings() => showDialog<void>(
    context: context,
    builder: (_) => LinkSettingsDialog(hub: hub),
  );

  /// بلنه بې له چالانې اړیکې کار نه کوي — پوښتنه همدلته، نه په بله پاڼه کې.
  Future<bool> _ensureOn() async {
    if (hub.isOn) return true;
    if (!_admin) {
      showToast(
        context,
        tr('اړیکه بنده ده — مدیر دې يې چالانه کړي.'),
        color: AppColors.warning,
      );
      return false;
    }
    final go = await confirmDialog(
      context,
      title: tr('اړیکه چالانه شي؟'),
      detail: tr(
        'بلنه یوازې هغه وخت کار کوي چې اړیکه چالانه وي. ویندوز ښايي د شبکې د اجازې پوښتنه وکړي — «Allow» ووهئ.',
      ),
      yes: tr('چالان يې کړه'),
      danger: false,
      icon: Icons.power_settings_new_rounded,
    );
    if (!go) return false;
    await _toggle();
    return hub.isOn;
  }

  Future<void> _openHome(Home h) async {
    if (!_canInvite || !await _ensureOn()) return;
    final id = (await _repo.guardiansOf([h])).single;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => HomeDialog(
        hub: hub,
        home: h,
        guardianId: id,
        byUserId: widget.session.userId,
        head: widget.head,
        now: widget.clock,
      ),
    );
  }

  Future<void> _myPhone() async {
    if (!await _ensureOn() || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => MyPhoneDialog(
        hub: hub,
        userId: widget.session.userId,
        name: widget.session.fullName,
        now: widget.clock,
      ),
    );
  }

  Future<void> _printSlips(List<Home> shown) async {
    final homes = [
      for (final h in shown)
        if (h.state != HomeState.linked) h,
    ];
    if (homes.isEmpty) {
      showToast(context, tr('په دې لیست کې ټول کورونه نښلول شوي دي.'));
      return;
    }
    if (!await _ensureOn() || !mounted) return;
    if (hub.shared.base == null) {
      showToast(
        context,
        tr('لومړی Wi‑Fi ونښلوئ یا د انټرنټ پوست‌بکس وټاکئ.'),
        color: AppColors.warning,
      );
      return;
    }
    final go = await confirmDialog(
      context,
      title: tr('{0} پاڼې چاپ شي؟', [
        S.of(context).locale.grouped(homes.length),
      ]),
      detail: tr(
        'د هر کور لپاره یوه: QR، کوډ او درې ګامونه. په یوه A4 کې اته ځایېږي — غوڅ يې کړئ او شاګردانو ته يې ورکړئ. هغه کورونه چې لا دمخه نښلول شوي، پکې نشته.',
      ),
      yes: tr('چاپ يې کړه'),
      danger: false,
      icon: Icons.print_rounded,
    );
    if (!go) return;
    setState(() => _busy = true);
    try {
      final ids = await _repo.guardiansOf(homes);
      final tickets = await hub.inviteParents(
        ids,
        byUserId: widget.session.userId,
      );
      await printInviteSlips([
        for (final (i, h) in homes.indexed) slipOf(hub, h, tickets[i]),
      ], head: widget.head);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── بڼه ─────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final homes = _homes;
    final all = homes ?? const <Home>[];
    final base = _shown(all, state: false);
    int count(HomeState s) => base.where((h) => h.state == s).length;
    final shown = _shown(all);
    final active = (_state == null ? 0 : 1) + (_quiet ? 1 : 0);
    final linked = all.where((h) => h.phones > 0).length;
    final classes = <int, String>{
      for (final h in all)
        for (final c in h.children)
          if (c.sectionId != null) c.sectionId!: c.className ?? '',
    };

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinkMap(
            hub: hub,
            now: widget.clock(),
            linked: linked,
            busy: _busy,
            onToggle: _admin ? _toggle : null,
            onSettings: _admin ? _settings : null,
            onTakeover: _admin ? _takeover : null,
          ),
          const SizedBox(height: 14),
          StatRow(
            children: [
              for (final (s, icon, color, label) in [
                (
                  HomeState.linked,
                  Icons.check_circle_rounded,
                  AppColors.success,
                  tr('نښلول شوي کورونه'),
                ),
                (
                  HomeState.invited,
                  Icons.mark_email_unread_rounded,
                  AppColors.warning,
                  tr('بلل شوي، لا نه دي نښتي'),
                ),
                (
                  HomeState.none,
                  Icons.person_add_alt_1_rounded,
                  AppColors.info,
                  tr('لا نه دي بلل شوي'),
                ),
              ])
                StatTile(
                  icon: icon,
                  color: color,
                  value: locale.grouped(count(s)),
                  label: label,
                  selected: _state == s,
                  onTap: () => _filter(() => _state = _state == s ? null : s),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _filter(() {}),
            searchHint: tr('شاګرد، سرپرست یا تلیفون…'),
            searchWidth: 260,
            primary: [
              QuickFilter<int>(
                label: tr('ټول ټولګي'),
                value: _section,
                options: [
                  for (final e in classes.entries)
                    (value: e.key, label: e.value),
                ],
                onChanged: (v) => _filter(() => _section = v),
              ),
            ],
            activeCount: active,
            open: _open,
            onToggle: () => setState(() => _open = !_open),
            actions: [
              if (_admin)
                IconButton(
                  tooltip: tr('د اړیکې تنظیمات'),
                  onPressed: _settings,
                  icon: const Icon(Icons.settings_rounded, size: 19),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _myPhone,
                icon: const Icon(Icons.phone_android_rounded, size: 17),
                label: Text(tr('زما تلیفون')),
              ),
              if (_canInvite)
                FilledButton.icon(
                  onPressed: _busy || homes == null
                      ? null
                      : () => _printSlips(shown),
                  icon: const Icon(Icons.print_rounded, size: 17),
                  label: Text(tr('د بلنې پاڼې')),
                ),
            ],
          ),
          FilterSheet(
            open: _open,
            activeCount: active,
            onClear: () => _filter(() {
              _state = null;
              _quiet = false;
            }),
            children: [
              FilterField(
                label: tr('حالت'),
                child: QuickFilter<HomeState>(
                  label: tr('ټول حالتونه'),
                  expand: true,
                  value: _state,
                  options: [
                    for (final s in HomeState.values)
                      (value: s, label: _stateLabel(s)),
                  ],
                  onChanged: (v) => _filter(() => _state = v),
                ),
              ),
              FilterField(
                label: tr('وروستی ځل'),
                child: QuickFilter<bool>(
                  label: tr('هر وخت'),
                  expand: true,
                  value: _quiet ? true : null,
                  options: [(value: true, label: tr('یوه اونۍ نه دي راغلي'))],
                  onChanged: (v) => _filter(() => _quiet = v ?? false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: DataTableView<Home>(
              loading: homes == null,
              rows: shown.skip(_offset).take(_page).toList(),
              emptyIcon: Icons.family_restroom_rounded,
              emptyTitle: all.isEmpty
                  ? tr('لا هېڅ شاګرد نشته')
                  : tr('هېڅ کور د دې فلټر سره سمون نه خوري'),
              onRowTap: _canInvite ? _openHome : null,
              columns: [
                TableColumn(
                  title: tr('کور'),
                  flex: 4,
                  cell: (context, h) => PersonCell(
                    name: childrenText(h),
                    detail: {
                      for (final c in h.children) ?c.className,
                    }.join('، '),
                    color: AppColors.modLeave,
                  ),
                ),
                TableColumn(
                  title: tr('سرپرست'),
                  flex: 3,
                  cell: (context, h) => TwoLine(
                    h.name,
                    h.phone == null || h.phone!.isEmpty
                        ? tr('تلیفون نه دی لیکل شوی')
                        : locale.serial(h.phone!),
                  ),
                ),
                TableColumn(
                  title: tr('حالت'),
                  flex: 2,
                  cell: (context, h) => StatusChip(
                    label: h.phones > 1
                        ? tr('{0} تلیفونونه', [locale.num(h.phones)])
                        : _stateLabel(h.state),
                    color: switch (h.state) {
                      HomeState.linked => AppColors.success,
                      HomeState.invited => AppColors.warning,
                      HomeState.none => AppColors.modSettings,
                    },
                  ),
                ),
                TableColumn(
                  title: tr('وروستی ځل'),
                  flex: 2,
                  cell: (context, h) => Text(
                    h.lastSeen != null
                        ? agoText(context, h.lastSeen!, widget.clock())
                        : '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _isQuiet(h)
                          ? AppColors.warning
                          : Theme.of(context).textTheme.bodyMedium?.color,
                    ),
                  ),
                ),
                if (_canInvite)
                  TableColumn(
                    title: '',
                    width: 118,
                    align: AlignmentDirectional.centerEnd,
                    cell: (context, h) => TextButton.icon(
                      onPressed: () => _openHome(h),
                      icon: Icon(
                        h.state == HomeState.linked
                            ? Icons.phone_android_rounded
                            : Icons.qr_code_2_rounded,
                        size: 17,
                      ),
                      label: Text(
                        h.state == HomeState.linked
                            ? tr('تلیفونونه')
                            : tr('بلنه'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (shown.length > _page) ...[
            const SizedBox(height: 10),
            PagerBar(
              offset: _offset,
              limit: _page,
              total: shown.length,
              onOffsetChanged: (v) => setState(() => _offset = v),
            ),
          ],
        ],
      ),
    );
  }

  static String _stateLabel(HomeState s) => switch (s) {
    HomeState.linked => tr('نښلول شوی'),
    HomeState.invited => tr('بلل شوی'),
    HomeState.none => tr('نه دی نښلول شوی'),
  };
}
