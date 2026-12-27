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
import '../../data/db/database.dart';
import '../../data/repositories/payroll_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../auth/auth_service.dart';
import 'payroll_pdf.dart';
import '../../core/l10n/tr.dart';

(String, Color) _runLook(String status) => switch (status) {
  'paid' => (tr('ورکړل شوی'), AppColors.success),
  'approved' => (tr('تصویب شوی'), AppColors.info),
  _ => (tr('مسوده'), AppColors.warning),
};

/// د معاشاتو پاڼه — **درې ګامه:** جوړ کړه ← وګوره او تصویب ← ورکړه.
class PayrollPage extends StatefulWidget {
  final PayrollRepository payroll;
  final Session session;
  final Letterhead? head;

  const PayrollPage({
    super.key,
    required this.payroll,
    required this.session,
    this.head,
  });

  @override
  State<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends State<PayrollPage>
    with LiveReload<PayrollPage> {
  bool _loading = true;
  List<PayrollRunRow> _runs = const [];
  int? _openId;
  List<PayrollItem> _items = const [];

  PayrollRunRow? get _open =>
      _runs.where((r) => r.run.id == _openId).firstOrNull;
  bool get _canCreate => widget.session.can('payroll', Perm.create);
  bool get _canEdit => widget.session.can('payroll', Perm.edit);

  @override
  void initState() {
    super.initState();
    _load();
    final db = widget.payroll.db;
    watchTables(db, [db.payrollRuns, db.payrollItems], _load);
  }

  Future<void> _load() async {
    final runs = await widget.payroll.runs();
    final id = _openId;
    final items = id == null
        ? const <PayrollItem>[]
        : await widget.payroll.items(id);
    if (!mounted) return;
    setState(() {
      _runs = runs;
      _items = items;
      _loading = false;
    });
  }

  void _show(int? id) {
    setState(() {
      _openId = id;
      _items = const [];
    });
    _load();
  }

  Future<void> _newRun() async {
    final period = await showDialog<String>(
      context: context,
      builder: (_) =>
          _PeriodDialog(taken: {for (final r in _runs) r.run.period}),
    );
    if (period == null || !mounted) return;
    final id = await widget.payroll.createRun(
      period: period,
      byUserId: widget.session.userId,
    );
    // د غیرحاضرۍ کسر سمدلاسه — محاسب يې یوازې ګوري او که وغواړي سموي.
    await widget.payroll.applyAbsences(id);
    if (mounted) _show(id);
  }

  Future<void> _absences(int runId) async {
    final n = await widget.payroll.applyAbsences(runId);
    if (!mounted) return;
    showToast(
      context,
      n == 0
          ? tr('هر څه لا دمخه سم دي — هېڅ بدلون پکار نه و.')
          : tr('د {0} کارکوونکو غیرحاضرۍ نوې شوې.', [
              S.of(context).locale.num(n),
            ]),
    );
  }

  Future<void> _approve(PayrollRunRow r) async {
    final l = S.of(context).locale;
    final ok = await confirmDialog(
      context,
      title: tr('لیست تصویب شي؟'),
      detail: tr('خالص ورکړه {0} ده. وروسته له تصویبه کرښې نه سمېږي.', [
        money(l, r.summary.netTotal),
      ]),
      yes: tr('تصویب يې کړه'),
      danger: false,
    );
    if (ok) {
      await widget.payroll.approve(r.run.id, byUserId: widget.session.userId);
    }
  }

  Future<void> _pay(PayrollRunRow r) async {
    final l = S.of(context).locale;
    final ok = await confirmDialog(
      context,
      title: tr('معاشونه ورکړل شول؟'),
      detail: tr('{0} به د نن په نېټه د صندوق له لګښتونو سره ولیکل شي.', [
        money(l, r.summary.netTotal),
      ]),
      yes: tr('هو، ورکړل شول'),
      danger: false,
    );
    if (ok) await widget.payroll.markPaid(r.run.id);
  }

  Future<void> _remove(PayrollRunRow r) async {
    final ok = await confirmDialog(
      context,
      title: tr('مسوده ړنګه شي؟'),
      detail: tr('د {0} لیست به ورک شي. وروسته يې بیا جوړولی شئ.', [
        periodLabel(r.run.period, S.of(context).locale),
      ]),
      yes: tr('ړنګه يې کړه'),
    );
    if (!ok) return;
    await widget.payroll.removeDraft(r.run.id, by: widget.session.actor);
    if (mounted) _show(null);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: _open == null ? _runsView() : _itemsView(_open!),
  );

  Widget _runsView() {
    final p = context.palette;
    final l = S.of(context).locale;
    final last = _runs.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(
                  'هره میاشت درې ګامه: لیست جوړ کړئ، بیا يې وګورئ او تصویب کړئ، بیا ورکړه ثبت کړئ.',
                ),
                style: TextStyle(fontSize: 13, color: p.muted),
              ),
            ),
            if (_canCreate)
              FilledButton.icon(
                onPressed: _newRun,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(tr('د میاشتې لیست جوړ کړه')),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (last != null) ...[
          StatRow(
            children: [
              StatTile(
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.modPayroll,
                value: money(l, last.summary.netTotal),
                label: tr('وروستی لیست'),
                note: periodLabel(last.run.period, l),
              ),
              StatTile(
                icon: Icons.groups_rounded,
                color: AppColors.info,
                value: l.num(last.summary.headcount),
                label: tr('کارکوونکي'),
              ),
              StatTile(
                icon: Icons.pending_actions_rounded,
                color: AppColors.warning,
                value: l.num(_runs.where((r) => r.run.status != 'paid').length),
                label: tr('ناتمام لیستونه'),
                note: tr('چې لا نه دي ورکړل شوي'),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        Expanded(
          child: DataTableView<PayrollRunRow>(
            loading: _loading,
            rows: _runs,
            emptyIcon: Icons.account_balance_wallet_rounded,
            emptyTitle: tr('لا هېڅ لیست نه دی جوړ شوی'),
            emptyHint: tr(
              '«د میاشتې لیست جوړ کړه» کېکاږئ — د ټولو فعالو استادانو او کارمندانو معاشونه پخپله راځي.',
            ),
            onRowTap: (r) => _show(r.run.id),
            columns: [
              TableColumn(
                title: tr('میاشت'),
                flex: 3,
                cell: (_, r) => TwoLine(
                  periodLabel(r.run.period, l),
                  tr('{0} کارکوونکي', [l.num(r.summary.headcount)]),
                ),
              ),
              TableColumn(
                title: tr('اصلي معاش'),
                flex: 2,
                cell: (_, r) => Text(
                  l.grouped(r.summary.baseTotal),
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
              ),
              TableColumn(
                title: tr('کسرونه'),
                flex: 2,
                cell: (_, r) => Text(
                  r.summary.deductionTotal == 0
                      ? '—'
                      : l.grouped(r.summary.deductionTotal),
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
              ),
              TableColumn(
                title: tr('خالص'),
                flex: 2,
                cell: (_, r) => Text(
                  money(l, r.summary.netTotal),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
              ),
              TableColumn(
                title: tr('حالت'),
                width: 130,
                cell: (_, r) {
                  final (label, color) = _runLook(r.run.status);
                  return StatusChip(label: label, color: color);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _itemsView(PayrollRunRow row) {
    final p = context.palette;
    final l = S.of(context).locale;
    final s = row.summary;
    final draft = row.run.status == 'draft';
    final (label, color) = _runLook(row.run.status);
    final head = widget.head ?? const Letterhead(name: '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => _show(null),
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
              tooltip: tr('ټول لیستونه'),
            ),
            const SizedBox(width: 6),
            Text(
              tr('د {0} معاشونه', [periodLabel(row.run.period, l)]),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const SizedBox(width: 12),
            StatusChip(label: label, color: color),
            const Spacer(),
            RowMenu(
              items: [
                (
                  key: 'sheet',
                  label: tr('د لاسلیک لیست چاپول'),
                  icon: Icons.table_view_rounded,
                  danger: false,
                ),
                (
                  key: 'slips',
                  label: tr('د معاش پرچې چاپول'),
                  icon: Icons.receipt_rounded,
                  danger: false,
                ),
                if (draft && _canEdit)
                  (
                    key: 'absence',
                    label: tr('غیرحاضرۍ له سره وشمېره'),
                    icon: Icons.sync_rounded,
                    danger: false,
                  ),
                if (draft && _canEdit)
                  (
                    key: 'delete',
                    label: tr('مسوده ړنګول'),
                    icon: Icons.delete_outline_rounded,
                    danger: true,
                  ),
              ],
              onSelected: (k) => switch (k) {
                'sheet' => printPayrollSheet(
                  period: row.run.period,
                  items: _items,
                  head: head,
                ),
                'slips' => printPayslips(
                  period: row.run.period,
                  items: _items,
                  head: head,
                ),
                'absence' => _absences(row.run.id),
                _ => _remove(row),
              },
            ),
            const SizedBox(width: 8),
            if (draft && _canEdit)
              FilledButton.icon(
                onPressed: () => _approve(row),
                icon: const Icon(Icons.verified_rounded, size: 17),
                label: Text(tr('تصویب کړه')),
              ),
            if (row.run.status == 'approved' && _canEdit)
              FilledButton.icon(
                onPressed: () => _pay(row),
                icon: const Icon(Icons.payments_rounded, size: 17),
                label: Text(tr('ورکړه ثبت کړه')),
              ),
          ],
        ),
        const SizedBox(height: 14),
        StatRow(
          children: [
            StatTile(
              icon: Icons.payments_rounded,
              color: AppColors.info,
              value: money(l, s.baseTotal),
              label: tr('اصلي معاش'),
            ),
            StatTile(
              icon: Icons.add_circle_rounded,
              color: AppColors.success,
              value: money(l, s.allowanceTotal),
              label: tr('اضافي'),
            ),
            StatTile(
              icon: Icons.remove_circle_rounded,
              color: AppColors.danger,
              value: money(l, s.deductionTotal),
              label: tr('کسرونه'),
            ),
            StatTile(
              icon: Icons.account_balance_wallet_rounded,
              color: AppColors.modPayroll,
              value: money(l, s.netTotal),
              label: tr('خالص ورکړه'),
              note: s.paidCount == 0
                  ? null
                  : tr('{0} له {1} ورکړل شوي', [
                      l.num(s.paidCount),
                      l.num(s.headcount),
                    ]),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: DataTableView<PayrollItem>(
            loading: _loading,
            rows: _items,
            emptyIcon: Icons.person_off_rounded,
            emptyTitle: tr('هېڅ کارکوونکی نشته'),
            emptyHint: tr('لومړی استادان یا کارمندان ثبت کړئ.'),
            onRowTap: draft && _canEdit
                ? (i) => showDialog<void>(
                    context: context,
                    builder: (_) =>
                        _ItemDialog(payroll: widget.payroll, item: i),
                  )
                : null,
            columns: [
              TableColumn(
                title: tr('کارکوونکی'),
                flex: 4,
                cell: (_, i) => PersonCell(
                  name: i.employeeName,
                  detail:
                      i.jobTitle ??
                      (i.employeeKind == 'teacher'
                          ? tr('استاد')
                          : tr('کارمند')),
                  color: i.employeeKind == 'teacher'
                      ? AppColors.modTeachers
                      : AppColors.modStaff,
                ),
              ),
              TableColumn(
                title: tr('اصلي'),
                flex: 2,
                cell: (_, i) => i.baseSalary == 0
                    ? StatusChip(
                        label: tr('معاش نه دی ټاکل شوی'),
                        color: AppColors.warning,
                      )
                    : Text(
                        l.grouped(i.baseSalary),
                        style: TextStyle(fontSize: 13, color: p.inkSoft),
                      ),
              ),
              TableColumn(
                title: tr('اضافي'),
                flex: 2,
                cell: (_, i) => Text(
                  i.allowances == 0 ? '—' : l.grouped(i.allowances),
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
              ),
              TableColumn(
                title: tr('کسرونه'),
                flex: 2,
                cell: (_, i) {
                  final t = i.deductions + i.absenceDeduction;
                  return TwoLine(
                    t == 0 ? '—' : l.grouped(t),
                    i.absentDays == 0
                        ? null
                        : tr('{0} غیرحاضر', [l.days(i.absentDays)]),
                  );
                },
              ),
              TableColumn(
                title: tr('خالص'),
                flex: 2,
                cell: (_, i) => Text(
                  money(l, i.netPay),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
              ),
              TableColumn(
                title: '',
                width: 56,
                cell: (_, i) => i.paidAt != null
                    ? const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: AppColors.success,
                      )
                    : draft
                    ? Icon(Icons.edit_rounded, size: 16, color: p.muted)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        if (draft) ...[
          const SizedBox(height: 10),
          Text(
            tr(
              'پر یوه کس کېکاږئ چې اضافي یا کسر ورته ولیکئ. غیرحاضرۍ له حاضرۍ راځي؛ د یوې ورځې کسر د معاش دېرشمه برخه ده.',
            ),
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
        ],
      ],
    );
  }
}

class _PeriodDialog extends StatefulWidget {
  final Set<String> taken;
  const _PeriodDialog({required this.taken});

  @override
  State<_PeriodDialog> createState() => _PeriodDialogState();
}

class _PeriodDialogState extends State<_PeriodDialog> {
  String _period = periodOf(appNow());

  @override
  Widget build(BuildContext context) {
    final taken = widget.taken.contains(_period);
    return AppDialog(
      icon: Icons.account_balance_wallet_rounded,
      color: AppColors.modPayroll,
      title: tr('د میاشتې معاشونه'),
      hint: tr(
        'د ټولو فعالو استادانو او کارمندانو کرښې پخپله جوړېږي، د غیرحاضرۍ کسر سره.',
      ),
      saveLabel: taken ? tr('هغه لیست پرانیزه') : tr('لیست جوړ کړه'),
      onSave: () => Navigator.pop(context, _period),
      width: 460,
      child: Column(
        children: [
          PeriodStepper(
            period: _period,
            onChanged: (v) => setState(() => _period = v),
          ),
          if (taken) ...[
            const SizedBox(height: 12),
            Text(
              tr('د دې میاشتې لیست لا دمخه شته.'),
              style: TextStyle(fontSize: 12.5, color: context.palette.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _ItemDialog extends StatefulWidget {
  final PayrollRepository payroll;
  final PayrollItem item;
  const _ItemDialog({required this.payroll, required this.item});

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  static String _e(int v) => Numerals.local('$v');
  late final _i = widget.item;
  late final _allow = TextEditingController(text: _e(_i.allowances));
  late final _deduct = TextEditingController(text: _e(_i.deductions));
  late final _absence = TextEditingController(text: _e(_i.absenceDeduction));
  late final _days = TextEditingController(text: _e(_i.absentDays));
  late final _note = TextEditingController(text: _i.note);

  int _n(TextEditingController c) => parseInt(c.text) ?? 0;
  int get _net => _i.baseSalary + _n(_allow) - _n(_deduct) - _n(_absence);

  @override
  void dispose() {
    for (final c in [_allow, _deduct, _absence, _days, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    await widget.payroll.updateItem(
      itemId: _i.id,
      allowances: _n(_allow),
      deductions: _n(_deduct),
      absenceDeduction: _n(_absence),
      absentDays: _n(_days),
      note: _note.text.trim(),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    Widget box(String label, TextEditingController c, {VoidCallback? also}) =>
        LabeledField(
          label: label,
          child: TextBox(
            controller: c,
            number: true,
            suffix: also == null ? tr('؋') : tr('ورځې'),
            onChanged: (_) => setState(() => also?.call()),
          ),
        );
    return AppDialog(
      icon: Icons.person_rounded,
      color: AppColors.modPayroll,
      title: _i.employeeName,
      hint: tr('اصلي معاش: {0}', [money(l, _i.baseSalary)]),
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldRow(
            children: [
              box(tr('اضافي (انعام…)'), _allow),
              box(tr('کسر'), _deduct),
            ],
          ),
          const SizedBox(height: 16),
          FieldRow(
            children: [
              box(
                tr('غیرحاضرې ورځې'),
                _days,
                // ورځې بدلې شوې → کسر پخپله حسابېږي.
                also: () => _absence.text = _e(
                  PayrollRepository.absenceCut(_i.baseSalary, _n(_days)),
                ),
              ),
              box(tr('د غیرحاضرۍ کسر'), _absence),
            ],
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('یادونه'),
            child: TextBox(controller: _note, hint: tr('لکه: د اختر انعام')),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              color: AppColors.modPayroll.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Text(
                  tr('خالص معاش'),
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
                const Spacer(),
                Text(
                  money(l, _net < 0 ? 0 : _net),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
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
