import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/inventory_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// **ګدام** — څه لرو، څو دي، او چېرته لاړل.
class InventoryPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Future<void> Function(ReportTable) onPrint;
  const InventoryPage({
    super.key,
    required this.db,
    required this.session,
    required this.onPrint,
  });

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage>
    with LiveReload<InventoryPage> {
  late final _repo = InventoryRepository(widget.db);
  final _search = TextEditingController();
  List<ItemRow>? _all;
  List<ItemRow> _rows = const [];
  List<String> _cats = const [];
  String? _cat;
  bool _onlyLow = false;

  bool get _canAdd => widget.session.can('inventory', Perm.create);
  bool get _canEdit => widget.session.can('inventory', Perm.edit);

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.inventoryItems,
      widget.db.inventoryMoves,
    ], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final all = await _repo.items();
    final rows = await _repo.items(query: _search.text, category: _cat);
    final cats = await _repo.categories();
    if (mounted) {
      setState(() {
        _all = all;
        _rows = rows;
        _cats = cats;
      });
    }
  }

  void _edit([ItemRow? r]) => showDialog<void>(
    context: context,
    builder: (_) => _ItemDialog(
      repo: _repo,
      session: widget.session,
      row: r,
      categories: _cats,
    ),
  );

  void _move(ItemRow r, String reason) => showDialog<void>(
    context: context,
    builder: (_) => _MoveDialog(
      repo: _repo,
      session: widget.session,
      row: r,
      reason: reason,
    ),
  );

  void _history(ItemRow r) => showDialog<void>(
    context: context,
    builder: (_) => _HistoryDialog(repo: _repo, row: r),
  );

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    final p = context.palette;
    final low = all.where((r) => r.isLow).length;
    final rows = _onlyLow ? _rows.where((r) => r.isLow).toList() : _rows;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatRow(
            children: [
              StatTile(
                icon: Icons.inventory_2_rounded,
                color: AppColors.modInventory,
                value: l.num(all.length),
                label: tr('توکي'),
              ),
              StatTile(
                icon: Icons.warning_amber_rounded,
                color: AppColors.warning,
                value: l.num(low),
                label: tr('کم پاتې دي'),
                note: low > 0 ? tr('پېرودل غواړي') : null,
                selected: _onlyLow,
                onTap: () => setState(() => _onlyLow = !_onlyLow),
              ),
              StatTile(
                icon: Icons.category_rounded,
                color: AppColors.info,
                value: l.num(_cats.length),
                label: tr('کټګورۍ'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: tr('د توکي نوم یا ځای…'),
            primary: [
              QuickFilter<String>(
                label: tr('ټولې کټګورۍ'),
                icon: Icons.category_rounded,
                value: _cat,
                options: [for (final c in _cats) (value: c, label: c)],
                onChanged: (v) {
                  _cat = v;
                  _load();
                },
              ),
            ],
            countLabel: tr('{0} توکي', [l.num(rows.length)]),
            actions: [
              OutlinedButton.icon(
                onPressed: rows.isEmpty
                    ? null
                    : () => widget.onPrint(
                        ReportTable(
                          title: tr('د ګدام لیست'),
                          subtitle: context.cal.long(appNow()),
                          columns: [
                            tr('توکی'),
                            tr('کټګوري'),
                            tr('ځای'),
                            tr('شمېر'),
                            tr('واحد'),
                            tr('لږ تر لږه'),
                          ],
                          rows: [
                            for (final r in rows)
                              [
                                r.item.name,
                                r.item.category ?? '—',
                                r.item.location ?? '—',
                                '${r.quantity}',
                                r.item.unit,
                                '${r.item.minQuantity}',
                              ],
                          ],
                        ),
                      ),
                icon: const Icon(Icons.print_rounded, size: 17),
                label: Text(tr('لیست')),
              ),
              if (_canAdd)
                FilledButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوی توکی')),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<ItemRow>(
              rows: rows,
              onRowTap: _history,
              emptyIcon: Icons.inventory_2_rounded,
              emptyTitle: all.isEmpty
                  ? tr('ګدام تش دی')
                  : tr('هېڅ توکی ونه موندل شو'),
              emptyHint: all.isEmpty
                  ? tr(
                      'هغه شیان ولیکئ چې شمېر يې مهم دی: مېزونه، کتابچې، کمپلې…',
                    )
                  : null,
              columns: [
                TableColumn(
                  title: tr('توکی'),
                  flex: 3,
                  cell: (_, r) => TwoLine(r.item.name, r.item.category),
                ),
                TableColumn(
                  title: tr('ځای'),
                  flex: 2,
                  cell: (_, r) => Text(
                    r.item.location ?? '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
                TableColumn(
                  title: tr('په لاس کې'),
                  flex: 2,
                  cell: (_, r) => Row(
                    children: [
                      Text(
                        l.grouped(r.quantity),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        r.item.unit,
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                      const SizedBox(width: 10),
                      if (r.isLow)
                        Pill(
                          icon: Icons.warning_amber_rounded,
                          color: AppColors.warning,
                          text: tr('کم دی'),
                        ),
                    ],
                  ),
                ),
                TableColumn(
                  title: tr('وروستی خوځښت'),
                  flex: 2,
                  cell: (_, r) => Text(
                    r.lastMove == null ? '—' : context.cal.long(r.lastMove!),
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                ),
                TableColumn(
                  title: '',
                  width: 230,
                  cell: (_, r) => !_canEdit
                      ? const SizedBox.shrink()
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              onPressed: () => _move(r, 'purchase'),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: Text(
                                tr('راغلل'),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: r.quantity == 0
                                  ? null
                                  : () => _move(r, 'use'),
                              icon: const Icon(Icons.remove_rounded, size: 16),
                              label: Text(
                                tr('ووتل'),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            RowMenu(
                              items: [
                                (
                                  key: 'count',
                                  label: tr('له سره شمېرل'),
                                  icon: Icons.fact_check_rounded,
                                  danger: false,
                                ),
                                (
                                  key: 'history',
                                  label: tr('تاریخچه'),
                                  icon: Icons.history_rounded,
                                  danger: false,
                                ),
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
                                switch (k) {
                                  case 'count':
                                    _move(r, 'count');
                                  case 'history':
                                    _history(r);
                                  case 'edit':
                                    _edit(r);
                                  case 'delete':
                                    final ok = await confirmDialog(
                                      context,
                                      title: tr('«{0}» ړنګ شي؟', [r.item.name]),
                                      detail: tr(
                                        'له لیسته وځي؛ تاریخچه يې پاتې کېږي.',
                                      ),
                                      yes: tr('ړنګ يې کړه'),
                                    );
                                    if (ok) {
                                      await _repo.remove(
                                        r.item.id,
                                        by: widget.session.actor,
                                      );
                                    }
                                }
                              },
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemDialog extends StatefulWidget {
  final InventoryRepository repo;
  final Session session;
  final ItemRow? row;
  final List<String> categories;
  const _ItemDialog({
    required this.repo,
    required this.session,
    required this.categories,
    this.row,
  });

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final i = widget.row?.item;
  late final _name = TextEditingController(text: i?.name);
  late final _cat = TextEditingController(text: i?.category);
  late final _unit = TextEditingController(text: i?.unit ?? tr('دانه'));
  late final _loc = TextEditingController(text: i?.location);
  late final _min = TextEditingController(
    text: Numerals.local('${i?.minQuantity ?? 0}'),
  );
  final _open = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _cat, _unit, _loc, _min, _open]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      return setState(() => _error = tr('د توکي نوم ولیکئ.'));
    }
    await widget.repo.save(
      id: i?.id,
      name: _name.text,
      category: _cat.text,
      unit: _unit.text,
      location: _loc.text,
      minQuantity: parseInt(_min.text) ?? 0,
      note: i?.note,
      openingQuantity: parseInt(_open.text) ?? 0,
      by: widget.session.actor,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: Icons.inventory_2_rounded,
    color: AppColors.modInventory,
    title: i == null ? tr('نوی توکی') : tr('توکی سمول'),
    error: _error,
    onSave: _save,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          flex: const [2, 1],
          children: [
            LabeledField(
              label: tr('نوم'),
              required: true,
              child: TextBox(
                controller: _name,
                autofocus: true,
                hint: tr('لکه: مېز، کتابچه، کمپله'),
              ),
            ),
            LabeledField(
              label: tr('واحد'),
              child: TextBox(controller: _unit, hint: tr('دانه، کارتن، کیلو')),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: tr('کټګوري'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextBox(
                controller: _cat,
                hint: tr('لکه: فرنیچر، قرطاسیه، پخلنځی'),
              ),
              if (widget.categories.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ChipChoice<String>(
                    dense: true,
                    value: _cat.text,
                    onChanged: (v) => setState(() => _cat.text = v),
                    options: [
                      for (final c in widget.categories.take(8))
                        (value: c, label: c, color: null, icon: null),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: tr('ځای'),
          child: TextBox(controller: _loc, hint: tr('لکه: د اول پوړ ګدام')),
        ),
        const SizedBox(height: 14),
        FieldRow(
          children: [
            if (i == null)
              LabeledField(
                label: tr('اوس څو دي؟'),
                child: TextBox(controller: _open, number: true, hint: tr('۰')),
              ),
            LabeledField(
              label: tr('خبرداری، کله چې تر دې کم شي'),
              child: TextBox(controller: _min, number: true),
            ),
          ],
        ),
      ],
    ),
  );
}

class _MoveDialog extends StatefulWidget {
  final InventoryRepository repo;
  final Session session;
  final ItemRow row;
  final String reason;
  const _MoveDialog({
    required this.repo,
    required this.session,
    required this.row,
    required this.reason,
  });

  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  late String _reason = widget.reason;
  final _qty = TextEditingController();
  final _person = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = appNow();
  String? _error;

  List<String> get _reasons => switch (widget.reason) {
    'count' => const ['count'],
    'use' => const ['use', 'damage'],
    _ => const ['purchase', 'donation'],
  };

  @override
  void dispose() {
    _qty.dispose();
    _person.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = S.of(context).locale;
    final q = parseInt(_qty.text);
    if (q == null) return setState(() => _error = tr('شمېر ولیکئ.'));
    final err = await widget.repo.move(
      itemId: widget.row.item.id,
      quantity: q,
      reason: _reason,
      date: _date,
      person: _person.text,
      note: _note.text,
      by: widget.session.actor,
    );
    if (!mounted) return;
    if (err != null) return setState(() => _error = l.num(err));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final count = widget.reason == 'count';
    final out = widget.reason == 'use';
    return AppDialog(
      icon: count
          ? Icons.fact_check_rounded
          : out
          ? Icons.remove_circle_outline_rounded
          : Icons.add_circle_outline_rounded,
      color: AppColors.modInventory,
      title:
          '${widget.row.item.name} — ${count
              ? tr('له سره شمېرل')
              : out
              ? trAs('ګدام', 'وتل')
              : tr('راتلل')}',
      hint: tr('اوس په ګدام کې: {0} {1}', [
        l.grouped(widget.row.quantity),
        widget.row.item.unit,
      ]),
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_reasons.length > 1) ...[
            LabeledField(
              label: tr('ولې؟'),
              child: ChipChoice<String>(
                value: _reason,
                onChanged: (v) => setState(() => _reason = v),
                options: [
                  for (final r in _reasons)
                    (
                      value: r,
                      label: moveReasons[r]!,
                      color: AppColors.modInventory,
                      icon: null,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          FieldRow(
            children: [
              LabeledField(
                label: count ? tr('ریښتینی شمېر') : tr('څو'),
                required: true,
                child: TextBox(
                  controller: _qty,
                  number: true,
                  autofocus: true,
                  suffix: widget.row.item.unit,
                ),
              ),
              LabeledField(
                label: tr('نېټه'),
                child: DateField(
                  value: _date,
                  last: appNow(),
                  onChanged: (d) => setState(() => _date = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: out ? tr('چا یووړل') : tr('له چا / چېرته'),
            child: TextBox(controller: _person, hint: tr('اختیاري')),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('یادونه'),
            child: TextBox(controller: _note, hint: tr('اختیاري')),
          ),
        ],
      ),
    );
  }
}

class _HistoryDialog extends StatelessWidget {
  final InventoryRepository repo;
  final ItemRow row;
  const _HistoryDialog({required this.repo, required this.row});

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final p = context.palette;
    final cal = context.cal;
    return AppDialog(
      icon: Icons.history_rounded,
      color: AppColors.modInventory,
      viewOnly: true,
      title: tr('د {0} تاریخچه', [row.item.name]),
      hint: tr('اوس: {0} {1}', [l.grouped(row.quantity), row.item.unit]),
      width: 560,
      child: FutureBuilder<List<InventoryMove>>(
        future: repo.moves(row.item.id),
        builder: (_, snap) {
          final m = snap.data;
          if (m == null) return const SizedBox(height: 80);
          if (m.isEmpty) {
            return EmptyState(
              icon: Icons.history_rounded,
              text: tr('لا هېڅ خوځښت نشته'),
            );
          }
          return Column(
            children: [
              for (final x in m)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 74,
                        child: Text(
                          '${x.quantity > 0 ? '+' : '−'} ${l.grouped(x.quantity.abs())}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: x.quantity > 0
                                ? AppColors.modHifz
                                : AppColors.modDiscipline,
                          ),
                        ),
                      ),
                      Expanded(
                        child: TwoLine(
                          moveReasons[x.reason] ?? x.reason,
                          [?x.person, ?x.note].join(' · '),
                        ),
                      ),
                      Text(
                        cal.long(x.date),
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
