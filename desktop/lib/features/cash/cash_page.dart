import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/cash_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import 'voucher_pdf.dart';
import '../../core/l10n/tr.dart';

/// **صندوق** — د ادارې ټولې پیسې په یوه کتاب کې.
class CashPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Letterhead head;
  final Future<void> Function(ReportTable) onPrint;
  final Future<void> Function(ReportTable) onExport;
  const CashPage({
    super.key,
    required this.db,
    required this.session,
    required this.head,
    required this.onPrint,
    required this.onExport,
  });

  @override
  State<CashPage> createState() => _CashPageState();
}

class _CashPageState extends State<CashPage> with LiveReload<CashPage> {
  late final _repo = CashRepository(widget.db);
  final _search = TextEditingController();
  String _period = periodOf(appNow());
  bool? _isIn;
  String? _category;
  List<LedgerRow>? _rows;
  CashSummary _sum = const CashSummary();
  int _balance = 0;
  int _zakat = 0;
  int _sadaqa = 0;

  @override
  void initState() {
    super.initState();
    _repo.seedCategories().then((_) => _load());
    watchTables(widget.db, [
      widget.db.cashEntries,
      widget.db.cashCategories,
      widget.db.feePayments,
      widget.db.payrollItems,
    ], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final r = periodRange(_period)!;
    final sum = await _repo.summary(from: r.from, to: r.to);
    final rows = await _repo.ledger(
      from: r.from,
      to: r.to,
      isIn: _isIn,
      category: _category,
      query: _search.text,
    );
    final b = await _repo.balance();
    final z = await _repo.balance(fund: 'zakat');
    final s = await _repo.balance(fund: 'sadaqa');
    if (!mounted) return;
    setState(() {
      _sum = sum;
      _rows = rows;
      _balance = b;
      _zakat = z;
      _sadaqa = s;
    });
  }

  void _entry({required bool isIn, LedgerRow? edit}) => showDialog<void>(
    context: context,
    builder: (_) => _EntryDialog(
      repo: _repo,
      session: widget.session,
      isIn: isIn,
      editId: edit?.sourceId,
    ),
  );

  ReportTable _table() {
    final l = S.of(context).locale;
    final cal = context.cal;
    return ReportTable(
      title: tr('د صندوق کتاب'),
      subtitle: periodLabel(_period, l),
      money: const {5, 6},
      columns: [
        tr('نېټه'),
        tr('نوعه'),
        tr('له چا / چا ته'),
        tr('یادونه'),
        trAs('صندوق', 'سند'),
        tr('راغلې'),
        tr('تللې'),
      ],
      rows: [
        for (final r in _rows!)
          [
            cal.short(r.date),
            r.category,
            r.party ?? '—',
            _note(r, l),
            r.voucherNo ?? '—',
            r.isIn ? '${r.amount}' : '',
            r.isIn ? '' : '${r.amount}',
          ],
      ],
      totals: [
        tr('ټول'),
        '',
        '',
        '',
        '',
        '${_rows!.where((r) => r.isIn).fold(0, (a, r) => a + r.amount)}',
        '${_rows!.where((r) => !r.isIn).fold(0, (a, r) => a + r.amount)}',
      ],
    );
  }

  /// د فیس یادونه «د میاشتې فیس 1405-02» ← «د میاشتې فیس — ثور ۱۴۰۵».
  static String _note(LedgerRow r, AppLocale l) {
    final n = r.note ?? '';
    final m = RegExp(r'(\d{4}-\d{1,2})$').firstMatch(n);
    final base = m == null
        ? n
        : '${n.substring(0, m.start).trim()} ${periodLabel(m[1]!, l)}'.trim();
    final fund = r.fund == null || r.fund == 'general'
        ? ''
        : fundLabels[r.fund] ?? '';
    return [if (fund.isNotEmpty) fund, if (base.isNotEmpty) base].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    final p = context.palette;
    final cal = context.cal;
    final canAdd = widget.session.can('cash', Perm.create);
    final canEdit = widget.session.can('cash', Perm.edit);
    final cats = {..._sum.incomeBy.keys, ..._sum.expenseBy.keys};

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PeriodStepper(
                period: _period,
                max: periodOf(appNow()),
                onChanged: (v) {
                  _period = v;
                  _category = null;
                  _load();
                },
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: rows.isEmpty ? null : () => widget.onPrint(_table()),
                icon: const Icon(Icons.print_rounded, size: 17),
                label: Text(tr('چاپ')),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: rows.isEmpty
                    ? null
                    : () => widget.onExport(_table()),
                icon: const Icon(Icons.table_view_rounded, size: 17),
                label: Text(tr('اکسل')),
              ),
              if (canAdd) ...[
                const SizedBox(width: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.modHifz,
                  ),
                  onPressed: () => _entry(isIn: true),
                  icon: const Icon(Icons.south_west_rounded, size: 18),
                  label: Text(tr('عاید')),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.modDiscipline,
                  ),
                  onPressed: () => _entry(isIn: false),
                  icon: const Icon(Icons.north_east_rounded, size: 18),
                  label: Text(tr('لګښت')),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          StatRow(
            children: [
              StatTile(
                icon: Icons.savings_rounded,
                color: AppColors.info,
                value: money(l, _balance),
                label: tr('اوس په صندوق کې'),
                note: [
                  if (_zakat > 0) tr('زکات {0}', [l.grouped(_zakat)]),
                  if (_sadaqa > 0) tr('صدقه {0}', [l.grouped(_sadaqa)]),
                ].join(' · ').ifEmpty,
              ),
              StatTile(
                icon: Icons.south_west_rounded,
                color: AppColors.success,
                value: money(l, _sum.income),
                label: tr('د میاشتې عواید'),
                selected: _isIn == true,
                onTap: () {
                  _isIn = _isIn == true ? null : true;
                  _load();
                },
              ),
              StatTile(
                icon: Icons.north_east_rounded,
                color: AppColors.danger,
                value: money(l, _sum.expense),
                label: tr('د میاشتې لګښتونه'),
                selected: _isIn == false,
                onTap: () {
                  _isIn = _isIn == false ? null : false;
                  _load();
                },
              ),
              StatTile(
                icon: Icons.balance_rounded,
                color: _sum.net < 0 ? AppColors.danger : AppColors.success,
                value: money(l, _sum.net),
                label: _sum.net < 0 ? tr('کمښت') : tr('سپما'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: tr('نوم، یادونه یا د سند نمبر…'),
            primary: [
              QuickFilter<String>(
                label: tr('ټول ډولونه'),
                icon: Icons.category_rounded,
                value: _category,
                options: [for (final c in cats) (value: c, label: c)],
                onChanged: (v) {
                  _category = v;
                  _load();
                },
              ),
            ],
            countLabel: tr('{0} کرښې', [l.num(rows.length)]),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 7,
                  child: DataTableView<LedgerRow>(
                    rows: rows,
                    emptyIcon: Icons.savings_rounded,
                    emptyTitle: tr('په دې میاشت کې هېڅ پیسې نه دي ثبت شوې'),
                    emptyHint: tr(
                      'فیس او معاش پخپله راځي؛ نور يې «عاید» یا «لګښت» کړئ.',
                    ),
                    columns: [
                      TableColumn(
                        title: tr('نېټه'),
                        width: 118,
                        cell: (_, r) => Text(
                          cal.dayMonth(r.date),
                          style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                        ),
                      ),
                      TableColumn(
                        title: tr('نوعه'),
                        flex: 3,
                        cell: (_, r) => Row(
                          children: [
                            Icon(
                              r.isIn
                                  ? Icons.south_west_rounded
                                  : Icons.north_east_rounded,
                              size: 15,
                              color: r.isIn
                                  ? AppColors.success
                                  : AppColors.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: TwoLine(r.category, _note(r, l))),
                          ],
                        ),
                      ),
                      TableColumn(
                        title: tr('له چا / چا ته'),
                        flex: 3,
                        cell: (_, r) => TwoLine(
                          r.party ?? '—',
                          r.voucherNo == null ? null : l.num(r.voucherNo!),
                        ),
                      ),
                      TableColumn(
                        title: tr('اندازه'),
                        width: 130,
                        cell: (_, r) => Text(
                          '${r.isIn ? '+' : '−'} ${money(l, r.amount)}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: r.isIn
                                ? AppColors.modHifz
                                : AppColors.modDiscipline,
                          ),
                        ),
                      ),
                      TableColumn(
                        title: '',
                        width: 40,
                        cell: (_, r) => !r.editable
                            ? Tooltip(
                                message: r.source == 'fee'
                                    ? tr('د فیس له پاڼې راغلی')
                                    : tr('د معاشاتو له پاڼې راغلی'),
                                child: Icon(
                                  Icons.link_rounded,
                                  size: 16,
                                  color: p.faint,
                                ),
                              )
                            : RowMenu(
                                items: [
                                  (
                                    key: 'voucher',
                                    label: tr('سند چاپول'),
                                    icon: Icons.receipt_long_rounded,
                                    danger: false,
                                  ),
                                  if (canEdit) ...[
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
                                ],
                                onSelected: (k) => _menu(k, r),
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        _breakdown(
                          tr('پیسې له کومه راغلې'),
                          _sum.incomeBy,
                          _sum.income,
                          AppColors.success,
                          l,
                          p,
                        ),
                        const SizedBox(height: 14),
                        _breakdown(
                          tr('پیسې چېرته لاړې'),
                          _sum.expenseBy,
                          _sum.expense,
                          AppColors.danger,
                          l,
                          p,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _breakdown(
    String title,
    Map<String, int> by,
    int total,
    Color color,
    AppLocale l,
    AppPalette p,
  ) => Panel(
    title: title,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: by.isEmpty
        ? Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              tr('هېڅ'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
          )
        : Column(
            children: [
              for (final e in by.entries.take(8))
                InkWell(
                  onTap: () {
                    _category = _category == e.key ? null : e.key;
                    _load();
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                e.key,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: _category == e.key
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: p.inkSoft,
                                ),
                              ),
                            ),
                            Text(
                              tr('{0} · {1}٪', [
                                l.grouped(e.value),
                                l.num((e.value / total * 100).round()),
                              ]),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: e.value / total,
                            minHeight: 6,
                            backgroundColor: p.surfaceAlt,
                            valueColor: AlwaysStoppedAnimation(color),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
  );

  Future<void> _menu(String key, LedgerRow r) async {
    switch (key) {
      case 'voucher':
        await printVoucher(row: r, head: widget.head);
      case 'edit':
        _entry(isIn: r.isIn, edit: r);
      case 'delete':
        final ok = await confirmDialog(
          context,
          title: tr('دا کرښه ړنګه شي؟'),
          detail: tr(
            '{0} — {1} به له حسابه ووځي. د سند نمبر يې بیا نه کارېږي.',
            [r.category, money(S.of(context).locale, r.amount)],
          ),
          yes: tr('ړنګه يې کړه'),
        );
        if (ok) await _repo.remove(r.sourceId, by: widget.session.actor);
    }
  }
}

extension on String {
  String? get ifEmpty => isEmpty ? null : this;
}

class _EntryDialog extends StatefulWidget {
  final CashRepository repo;
  final Session session;
  final bool isIn;
  final int? editId;
  const _EntryDialog({
    required this.repo,
    required this.session,
    required this.isIn,
    this.editId,
  });

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  final _amount = TextEditingController();
  final _party = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  final _newCat = TextEditingController();
  List<CashCategory> _cats = const [];
  int? _cat;
  bool _adding = false;
  String _method = 'cash';
  String _fund = 'general';
  DateTime _date = appNow();
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final cats = await widget.repo.categories(
      direction: widget.isIn ? 'in' : 'out',
    );
    final old = widget.editId == null
        ? null
        : await widget.repo.byId(widget.editId!);
    if (!mounted) return;
    setState(() {
      _cats = cats;
      if (old != null) {
        _cat = old.categoryId;
        _amount.text = Numerals.local('${old.amount}');
        _party.text = old.party ?? '';
        _phone.text = old.partyPhone ?? '';
        _note.text = old.note ?? '';
        _method = old.method;
        _fund = old.fund ?? 'general';
        _date = old.date;
      }
    });
  }

  @override
  void dispose() {
    for (final c in [_amount, _party, _phone, _note, _newCat]) {
      c.dispose();
    }
    super.dispose();
  }

  /// مرسته ډولونه لري: عامه، زکات، صدقه — هر یو خپل شرعي ځای لري.
  bool get _donation =>
      widget.isIn &&
      (_cats
              .where((c) => c.id == _cat)
              .firstOrNull
              ?.name
              .contains(tr('مرسته')) ??
          false);

  Future<void> _save() async {
    final amount = parseInt(_amount.text) ?? 0;
    if (_cat == null) return setState(() => _error = tr('ډول يې وټاکئ.'));
    if (amount <= 0) return setState(() => _error = tr('اندازه ولیکئ.'));
    final by = widget.session.actor;
    if (widget.editId == null) {
      await widget.repo.add(
        isIn: widget.isIn,
        categoryId: _cat!,
        amount: amount,
        date: _date,
        party: _party.text,
        partyPhone: _phone.text,
        method: _method,
        fund: _donation ? _fund : null,
        note: _note.text,
        by: by,
      );
    } else {
      await widget.repo.update(
        id: widget.editId!,
        categoryId: _cat!,
        amount: amount,
        date: _date,
        party: _party.text,
        partyPhone: _phone.text,
        method: _method,
        fund: _donation ? _fund : null,
        note: _note.text,
        by: by,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isIn ? AppColors.modHifz : AppColors.modDiscipline;
    return AppDialog(
      icon: widget.isIn ? Icons.south_west_rounded : Icons.north_east_rounded,
      color: color,
      title: widget.editId != null
          ? tr('سمول')
          : widget.isIn
          ? tr('نوی عاید')
          : tr('نوی لګښت'),
      hint: widget.isIn
          ? tr('فیس دلته مه لیکئ — د فیس له پاڼې پخپله راځي.')
          : tr('معاش دلته مه لیکئ — د معاشاتو له پاڼې پخپله راځي.'),
      width: 580,
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: widget.isIn ? tr('له کومه راغلې؟') : tr('پر څه ولګېدې؟'),
            required: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChipChoice<int>(
                  value: _cat,
                  onChanged: (v) => setState(() {
                    if (v == -1) {
                      _adding = true;
                    } else {
                      _cat = v;
                      _adding = false;
                    }
                  }),
                  options: [
                    for (final c in _cats)
                      (value: c.id, label: c.name, color: color, icon: null),
                    (
                      value: -1,
                      label: tr('بل ډول'),
                      color: null,
                      icon: Icons.add_rounded,
                    ),
                  ],
                ),
                if (_adding)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextBox(
                            controller: _newCat,
                            autofocus: true,
                            hint: tr('د نوي ډول نوم'),
                          ),
                        ),
                        const SizedBox(width: 9),
                        OutlinedButton(
                          onPressed: () async {
                            if (_newCat.text.trim().isEmpty) return;
                            final id = await widget.repo.addCategory(
                              _newCat.text,
                              widget.isIn ? 'in' : 'out',
                            );
                            _newCat.clear();
                            final cats = await widget.repo.categories(
                              direction: widget.isIn ? 'in' : 'out',
                            );
                            if (mounted) {
                              setState(() {
                                _cats = cats;
                                _cat = id;
                                _adding = false;
                              });
                            }
                          },
                          child: Text(tr('زیات کړه')),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (_donation) ...[
            const SizedBox(height: 16),
            LabeledField(
              label: tr('د مرستې ډول'),
              help: tr('زکات او صدقه بېل حسابېږي، چې په خپل ځای ولګېږي.'),
              child: ChipChoice<String>(
                value: _fund,
                onChanged: (v) => setState(() => _fund = v),
                options: [
                  for (final f in fundLabels.entries)
                    (value: f.key, label: f.value, color: color, icon: null),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          FieldRow(
            children: [
              LabeledField(
                label: tr('اندازه'),
                required: true,
                child: TextBox(
                  controller: _amount,
                  number: true,
                  suffix: tr('؋'),
                  hint: tr('۰'),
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
          FieldRow(
            flex: const [3, 2],
            children: [
              LabeledField(
                label: widget.isIn ? tr('له چا') : tr('چا ته'),
                child: TextBox(
                  controller: _party,
                  hint: widget.isIn
                      ? tr('د ورکوونکي نوم')
                      : tr('د دوکان یا کس نوم'),
                ),
              ),
              LabeledField(
                label: tr('تلیفون'),
                child: TextBox(controller: _phone, hint: tr('۰۷…')),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('څنګه'),
            child: ChipChoice<String>(
              dense: true,
              value: _method,
              onChanged: (v) => setState(() => _method = v),
              options: [
                for (final m in payMethods.entries)
                  (value: m.key, label: m.value, color: null, icon: null),
              ],
            ),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('یادونه'),
            child: TextBox(controller: _note),
          ),
        ],
      ),
    );
  }
}
