import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/text_search.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/hostel_repository.dart';
import '../../data/repositories/people_search.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/teacher_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// **لیلیه** — هره خونه یو کارت، هر بستر یوه خانه.
class HostelPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Future<void> Function(ReportTable) onPrint;
  const HostelPage({
    super.key,
    required this.db,
    required this.session,
    required this.onPrint,
  });

  @override
  State<HostelPage> createState() => _HostelPageState();
}

class _HostelPageState extends State<HostelPage> with LiveReload<HostelPage> {
  late final _repo = HostelRepository(widget.db);
  final _search = TextEditingController();
  List<RoomRow>? _rooms;
  List<({int id, String name, String? className})> _unplaced = const [];
  List<Teacher> _teachers = const [];
  String? _building;
  bool _onlyFree = false;

  bool get _canAdd => widget.session.can('hostel', Perm.create);
  bool get _canEdit => widget.session.can('hostel', Perm.edit);

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.hostelRooms,
      widget.db.hostelStays,
      widget.db.students,
      widget.db.enrollments,
    ], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await _repo.rooms();
    final u = await _repo.unplaced();
    final t = await TeacherRepository(widget.db).activeTeachers();
    if (mounted) {
      setState(() {
        _rooms = r;
        _unplaced = u;
        _teachers = t;
      });
    }
  }

  void _room([RoomRow? r]) => showDialog<void>(
    context: context,
    builder: (_) => _RoomDialog(
      repo: _repo,
      session: widget.session,
      row: r,
      teachers: _teachers,
    ),
  );

  void _assign({RoomRow? room, int? bed, PersonHit? who}) => showDialog<void>(
    context: context,
    builder: (_) => _AssignDialog(
      db: widget.db,
      session: widget.session,
      rooms: _rooms!,
      room: room,
      bed: bed,
      who: who,
    ),
  );

  ReportTable _table() {
    final cal = context.cal;
    return ReportTable(
      title: tr('د لیلیې لیست'),
      subtitle: cal.long(appNow()),
      columns: [tr('خونه'), tr('بستر'), tr('نوم'), tr('ټولګی'), tr('له کله')],
      rows: [
        for (final r in _rooms!)
          for (final o in r.occupants)
            [
              r.room.name,
              '${o.bedNo ?? '—'}',
              o.name,
              o.className ?? '—',
              cal.short(o.since),
            ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final rooms = _rooms;
    if (rooms == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    final p = context.palette;

    if (rooms.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.bed_rounded,
          text: tr('لا هېڅ خونه نشته'),
          hint: _unplaced.isEmpty
              ? tr('لومړی خونې جوړې کړئ، بیا شاګردان بسترونو ته وټاکئ.')
              : tr('{0} لیلیه شاګردان خونې ته په تمه دي.', [
                  l.num(_unplaced.length),
                ]),
          action: _canAdd
              ? FilledButton.icon(
                  onPressed: _room,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('لومړۍ خونه جوړه کړئ')),
                )
              : null,
        ),
      );
    }

    final beds = rooms.fold(0, (a, r) => a + r.room.capacity);
    final used = rooms.fold(0, (a, r) => a + r.occupants.length);
    final buildings = {for (final r in rooms) ?r.room.building};
    final shown = rooms.where((r) {
      if (_building != null && r.room.building != _building) return false;
      if (_onlyFree && r.isFull) return false;
      return textHit(r.room.name, _search.text) ||
          r.occupants.any((o) => textHit(o.name, _search.text));
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatRow(
            children: [
              StatTile(
                icon: Icons.meeting_room_rounded,
                color: AppColors.modHostel,
                value: l.num(rooms.length),
                label: tr('خونې'),
              ),
              StatTile(
                icon: Icons.bed_rounded,
                color: AppColors.info,
                value: '${l.num(used)} / ${l.num(beds)}',
                label: tr('ډک بسترونه'),
              ),
              StatTile(
                icon: Icons.event_seat_rounded,
                color: AppColors.success,
                value: l.num(beds - used),
                label: tr('خالي بسترونه'),
                selected: _onlyFree,
                onTap: () => setState(() => _onlyFree = !_onlyFree),
              ),
              StatTile(
                icon: Icons.person_search_rounded,
                color: AppColors.warning,
                value: l.num(_unplaced.length),
                label: tr('لیلیه، خو بې‌خونې'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => setState(() {}),
            searchHint: tr('د خونې یا شاګرد نوم…'),
            primary: [
              if (buildings.isNotEmpty)
                QuickFilter<String>(
                  label: tr('ټولې ودانۍ'),
                  icon: Icons.apartment_rounded,
                  value: _building,
                  options: [for (final b in buildings) (value: b, label: b)],
                  onChanged: (v) => setState(() => _building = v),
                ),
            ],
            countLabel: tr('{0} خونې', [l.num(shown.length)]),
            actions: [
              OutlinedButton.icon(
                onPressed: used == 0 ? null : () => widget.onPrint(_table()),
                icon: const Icon(Icons.print_rounded, size: 17),
                label: Text(tr('لیست')),
              ),
              if (_canAdd)
                OutlinedButton.icon(
                  onPressed: _room,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوې خونه')),
                ),
              if (_canAdd)
                FilledButton.icon(
                  onPressed: used >= beds ? null : _assign,
                  icon: const Icon(Icons.person_add_rounded, size: 18),
                  label: Text(tr('شاګرد ځای پر ځای کړه')),
                ),
            ],
          ),
          if (_unplaced.isNotEmpty) ...[
            const SizedBox(height: 14),
            Panel(
              icon: Icons.person_search_rounded,
              color: AppColors.warning,
              title: tr('دې شاګردانو ته خونه وټاکئ'),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final u in _unplaced.take(24))
                    ActionChip(
                      onPressed: !_canAdd
                          ? null
                          : () => _assign(
                              who: PersonHit(
                                kind: 'student',
                                id: u.id,
                                name: u.name,
                                detail: u.className ?? '',
                                code: '',
                              ),
                            ),
                      avatar: const Icon(Icons.add_rounded, size: 15),
                      label: Text(
                        '${u.name}'
                        '${u.className == null ? '' : ' · ${u.className}'}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  if (_unplaced.length > 24)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        tr('او {0} نور', [l.num(_unplaced.length - 24)]),
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (_, c) {
              final per = (c.maxWidth / 380).floor().clamp(1, 4);
              final w = (c.maxWidth - 14 * (per - 1)) / per;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final r in shown)
                    SizedBox(width: w, child: _roomCard(r, l)),
                ],
              );
            },
          ),
          if (shown.isEmpty)
            EmptyState(
              icon: Icons.search_off_rounded,
              text: tr('هېڅ خونه ونه موندل شوه'),
            ),
        ],
      ),
    );
  }

  Widget _roomCard(RoomRow r, AppLocale l) {
    final p = context.palette;
    return Panel(
      icon: Icons.bed_rounded,
      color: r.isFull ? AppColors.warning : AppColors.modHostel,
      title: r.room.name,
      subtitle: [
        if (r.room.building != null) r.room.building!,
        if (r.supervisor != null) tr('مسوول: {0}', [r.supervisor]),
      ].join(' · ').nullIfEmpty,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      actions: [
        StatusChip(
          label: r.isFull ? tr('ډکه') : tr('{0} خالي', [l.num(r.free)]),
          color: r.isFull ? AppColors.warning : AppColors.success,
        ),
        if (_canEdit)
          RowMenu(
            items: [
              (
                key: 'edit',
                label: tr('سمول'),
                icon: Icons.edit_rounded,
                danger: false,
              ),
              (
                key: 'delete',
                label: tr('ړنګول'),
                icon: Icons.delete_outline_rounded,
                danger: true,
              ),
            ],
            onSelected: (k) async {
              if (k == 'edit') return _room(r);
              final ok = await confirmDialog(
                context,
                title: tr('د {0} خونه ړنګه شي؟', [r.room.name]),
                detail: tr('د پخوانیو اوسېدونکو تاریخچه پاتې کېږي.'),
                yes: tr('ړنګه يې کړه'),
              );
              if (!ok) return;
              final err = await _repo.removeRoom(
                r.room.id,
                by: widget.session.actor,
              );
              if (err != null && mounted) {
                showToast(context, l.num(err), color: AppColors.danger);
              }
            },
          ),
      ],
      child: Column(
        children: [
          for (var bed = 1; bed <= r.room.capacity; bed++)
            () {
              final o = r.occupants.where((x) => x.bedNo == bed).firstOrNull;
              return InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: o == null && _canAdd
                    ? () => _assign(room: r, bed: bed)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: o == null
                              ? p.surfaceAlt
                              : AppColors.modHostel.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          l.num(bed),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: o == null ? p.muted : AppColors.modHostel,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: o == null
                            ? Text(
                                _canAdd ? tr('+ خالي بستر') : tr('خالي'),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: p.muted,
                                ),
                              )
                            : TwoLine(o.name, o.className),
                      ),
                      if (o != null && _canEdit)
                        RowMenu(
                          items: [
                            (
                              key: 'move',
                              label: tr('بلې خونې ته لېږد'),
                              icon: Icons.swap_horiz_rounded,
                              danger: false,
                            ),
                            (
                              key: 'out',
                              label: tr('له لیلیې وتل'),
                              icon: Icons.logout_rounded,
                              danger: true,
                            ),
                          ],
                          onSelected: (k) => _occupantMenu(k, o),
                        ),
                    ],
                  ),
                ),
              );
            }(),
        ],
      ),
    );
  }

  Future<void> _occupantMenu(String k, Occupant o) async {
    if (k == 'move') {
      return _assign(
        who: PersonHit(
          kind: 'student',
          id: o.studentId,
          name: o.name,
          detail: o.className ?? '',
          code: '',
          photoPath: o.photoPath,
        ),
      );
    }
    final ok = await confirmDialog(
      context,
      title: tr('{0} له لیلیې ووځي؟', [o.name]),
      detail: tr('بستر يې خالي کېږي او شاګرد «نهاري» کېږي.'),
      yes: tr('هو، ویې باسه'),
    );
    if (ok) await _repo.vacate(o.studentId, by: widget.session.actor);
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

class _RoomDialog extends StatefulWidget {
  final HostelRepository repo;
  final Session session;
  final RoomRow? row;
  final List<Teacher> teachers;
  const _RoomDialog({
    required this.repo,
    required this.session,
    required this.teachers,
    this.row,
  });

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  late final r = widget.row?.room;
  late final _name = TextEditingController(text: r?.name);
  late final _building = TextEditingController(text: r?.building);
  late final _cap = TextEditingController(
    text: Numerals.local('${r?.capacity ?? 8}'),
  );
  late int? _sup = widget.teachers.any((t) => t.id == r?.supervisorTeacherId)
      ? r?.supervisorTeacherId
      : null;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _building.dispose();
    _cap.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = S.of(context).locale;
    if (_name.text.trim().isEmpty) {
      return setState(() => _error = tr('د خونې نوم یا نمبر ولیکئ.'));
    }
    final cap = parseInt(_cap.text) ?? 0;
    if (cap < 1 || cap > 60) {
      return setState(() => _error = tr('بسترونه باید له ۱ تر ۶۰ وي.'));
    }
    final top = widget.row?.occupants.fold(
      0,
      (a, o) => (o.bedNo ?? 0) > a ? o.bedNo! : a,
    );
    if (top != null && cap < top) {
      return setState(
        () => _error = tr('{0}م بستر نیول شوی دی — لومړی هغه شاګرد ولېږدوئ.', [
          l.num(top),
        ]),
      );
    }
    await widget.repo.saveRoom(
      id: r?.id,
      name: _name.text,
      building: _building.text,
      capacity: cap,
      supervisorTeacherId: _sup,
      note: r?.note,
      by: widget.session.actor,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: Icons.bed_rounded,
    color: AppColors.modHostel,
    title: r == null ? tr('نوې خونه') : tr('خونه سمول'),
    error: _error,
    onSave: _save,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          flex: const [2, 1],
          children: [
            LabeledField(
              label: tr('د خونې نوم یا نمبر'),
              required: true,
              child: TextBox(
                controller: _name,
                autofocus: true,
                hint: tr('لکه: ۱۰۱'),
              ),
            ),
            LabeledField(
              label: tr('بسترونه'),
              child: TextBox(controller: _cap, number: true),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FieldRow(
          children: [
            LabeledField(
              label: tr('ودانۍ / پوړ'),
              child: TextBox(controller: _building, hint: tr('اختیاري')),
            ),
            LabeledField(
              label: tr('مسوول استاد'),
              child: DropdownButtonFormField<int?>(
                initialValue: _sup,
                isExpanded: true,
                items: [
                  DropdownMenuItem(child: Text(tr('نه دی ټاکل شوی'))),
                  for (final t in widget.teachers)
                    DropdownMenuItem(
                      value: t.id,
                      child: Text(t.fullName, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _sup = v),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _AssignDialog extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final List<RoomRow> rooms;
  final RoomRow? room;
  final int? bed;
  final PersonHit? who;
  const _AssignDialog({
    required this.db,
    required this.session,
    required this.rooms,
    this.room,
    this.bed,
    this.who,
  });

  @override
  State<_AssignDialog> createState() => _AssignDialogState();
}

class _AssignDialogState extends State<_AssignDialog> {
  late PersonHit? _who = widget.who;
  late int? _roomId = widget.room?.room.id;
  late int? _bed = widget.bed;
  String? _error;

  RoomRow? get _room =>
      widget.rooms.where((r) => r.room.id == _roomId).firstOrNull;

  Future<void> _save() async {
    if (_who == null) return setState(() => _error = tr('شاګرد وټاکئ.'));
    if (_roomId == null) return setState(() => _error = tr('خونه وټاکئ.'));
    final err = await HostelRepository(widget.db).assign(
      studentId: _who!.id,
      roomId: _roomId!,
      bedNo: _bed,
      by: widget.session.actor,
    );
    if (!mounted) return;
    if (err != null) return setState(() => _error = err);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final p = context.palette;
    final room = _room;
    final taken = {
      for (final o in room?.occupants ?? const <Occupant>[]) o.bedNo,
    };
    return AppDialog(
      icon: Icons.person_add_rounded,
      color: AppColors.modHostel,
      title: tr('شاګرد ځای پر ځای کول'),
      hint: tr('که لا بله خونه لري، هغه بستر پخپله خالي کېږي.'),
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('شاګرد'),
            required: true,
            child: PersonPicker(
              db: widget.db,
              value: _who,
              autofocus: _who == null,
              onChanged: (v) => setState(() => _who = v),
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('خونه'),
            required: true,
            child: ChipChoice<int>(
              value: _roomId,
              onChanged: (v) => setState(() {
                _roomId = v;
                _bed = null;
              }),
              options: [
                for (final r in widget.rooms)
                  if (!r.isFull)
                    (
                      value: r.room.id,
                      label: tr('{0} ({1} خالي)', [r.room.name, l.num(r.free)]),
                      color: AppColors.modHostel,
                      icon: null,
                    ),
              ],
            ),
          ),
          if (room != null) ...[
            const SizedBox(height: 16),
            LabeledField(
              label: tr('بستر'),
              help: tr('که ونه ټاکئ، لومړی خالي بستر ورکول کېږي.'),
              child: Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (var i = 1; i <= room.room.capacity; i++)
                    InkWell(
                      onTap: taken.contains(i)
                          ? null
                          : () => setState(() => _bed = _bed == i ? null : i),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      child: Container(
                        width: 40,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _bed == i
                              ? AppColors.modHostel
                              : taken.contains(i)
                              ? p.surfaceAlt
                              : p.surface,
                          border: Border.all(
                            color: _bed == i ? AppColors.modHostel : p.line,
                          ),
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusSm,
                          ),
                        ),
                        child: Text(
                          l.num(i),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            decoration: taken.contains(i)
                                ? TextDecoration.lineThrough
                                : null,
                            color: _bed == i
                                ? Colors.white
                                : taken.contains(i)
                                ? p.faint
                                : p.ink,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
