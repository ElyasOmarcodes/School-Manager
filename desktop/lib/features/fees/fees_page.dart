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
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/cash_repository.dart';
import '../../data/repositories/fee_repository.dart';
import '../../data/repositories/student_repository.dart' show Paged;
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../cash/voucher_pdf.dart';
import '../../core/l10n/tr.dart';

typedef Defaulter = ({
  Student student,
  String? className,
  int balance,
  int months,
});

Map<String, String> get feeFrequencies => {
  'monthly': tr('هره میاشت'),
  'term': tr('هر سمستر'),
  'annual': tr('کلنی'),
  'one_time': tr('یو ځلي'),
};

(String, Color) invoiceLook(FeeInvoice i, {bool overdue = false}) =>
    switch (i.status) {
      'paid' => (tr('ورکړل شوی'), AppColors.success),
      'partial' => (tr('نیمګړی'), AppColors.warning),
      'waived' => (tr('بښل شوی'), AppColors.modLeave),
      _ =>
        overdue
            ? (tr('وخت يې تېر'), AppColors.danger)
            : (tr('نه دی ورکړل'), AppColors.modUsers),
    };

String _full(Student s) =>
    [s.firstName, if ((s.lastName ?? '').isNotEmpty) s.lastName!].join(' ');

/// د فیس پاڼه — بلونه، تادیې، پوروړي.
class FeesPage extends StatefulWidget {
  final FeeRepository fees;
  final AcademicRepository academic;
  final Session session;
  final Letterhead? head;

  /// ۰ = بلونه، ۱ = پوروړي، ۲ = ډولونه.
  final int initialTab;

  /// پر نوم کېکاږل د شاګرد پروفایل پرانیزي.
  final ValueChanged<int>? onOpenStudent;

  const FeesPage({
    super.key,
    required this.fees,
    required this.academic,
    required this.session,
    this.head,
    this.initialTab = 0,
    this.onOpenStudent,
  });

  @override
  State<FeesPage> createState() => _FeesPageState();
}

class _FeesPageState extends State<FeesPage> with LiveReload<FeesPage> {
  static const int _pageSize = 50;

  late int _tab = widget.initialTab;
  bool _loading = true;
  int _offset = 0;

  List<String> _periods = const [];
  String? _period;
  bool _periodSet = false;
  String? _status;
  int? _section;

  Paged<InvoiceRow> _page = const Paged([], 0);
  CollectionSummary _summary = const CollectionSummary();
  List<Defaulter> _defaulters = const [];
  List<FeeType> _types = const [];
  List<Grade> _grades = const [];
  List<SectionOption> _sections = const [];

  final _search = TextEditingController();

  bool get _canPay => widget.session.can('fees', Perm.create);
  bool get _canEdit => widget.session.can('fees', Perm.edit);
  bool get _canDelete => widget.session.can('fees', Perm.delete);

  @override
  void initState() {
    super.initState();
    _boot();
    final db = widget.fees.db;
    watchTables(db, [
      db.feeInvoices,
      db.feePayments,
      db.feeTypes,
      db.students,
      db.enrollments,
    ], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    await widget.fees.seedDefaultTypes();
    await _load();
  }

  Future<void> _load() async {
    final periods = await widget.fees.periods();
    // لومړی ځل وروستۍ دوره؛ وروسته د کارن ټاکنه — «ټولې» هم پکې.
    if (!_periodSet && periods.isNotEmpty) {
      _period = periods.first;
      _periodSet = true;
    }
    final page = await widget.fees.list(
      period: _period,
      status: _status,
      sectionId: _section,
      query: _search.text,
      limit: _pageSize,
      offset: _offset,
    );
    final summary = await widget.fees.summary(
      period: _period,
      sectionId: _section,
    );
    final defaulters = await widget.fees.defaulters(
      query: _search.text,
      sectionId: _section,
    );
    final types = await widget.fees.types(activeOnly: false);
    final grades = await widget.academic.grades();
    final sections = await widget.academic.sections();

    if (!mounted) return;
    setState(() {
      _periods = periods;
      _page = page;
      _summary = summary;
      _defaulters = defaulters;
      _types = types;
      _grades = grades;
      _sections = sections;
      _loading = false;
    });
  }

  void _filter(VoidCallback change) {
    change();
    _offset = 0;
    _load();
  }

  Future<void> _generate() async {
    final year = await widget.academic.currentYear();
    if (year == null || !mounted) return;
    final draft = await showDialog<_GenerateDraft>(
      context: context,
      builder: (_) => _GenerateDialog(types: _types, sections: _sections),
    );
    if (draft == null || !mounted) return;
    final r = await widget.fees.generate(
      feeTypeId: draft.feeTypeId,
      period: draft.period,
      dueDate: draft.dueDate,
      sectionId: draft.sectionId,
      academicYearId: year.id,
      byUserId: widget.session.userId,
    );
    if (!mounted) return;
    _period = draft.period;
    _periodSet = true;
    _tab = 0;
    await _load();
    if (!mounted) return;
    final l = S.of(context).locale;
    showToast(
      context,
      r.created == 0
          ? tr('د دې میاشتې بلونه لا مخکې جوړ شوي وو — هېڅ دوه‌ځلي نه شول.')
          : tr('{0} بلونه جوړ شول{1}.', [
              l.num(r.created),
              r.skipped == 0 ? '' : tr('، {0} مخکې شته وو', [l.num(r.skipped)]),
            ]),
      color: r.created > 0 ? AppColors.success : AppColors.warning,
    );
  }

  Future<void> _collect(InvoiceRow row) async {
    final receipt = await widget.fees.nextReceiptNo();
    if (!mounted) return;
    final d = await showDialog<_PayDraft>(
      context: context,
      builder: (_) => _PayDialog(row: row, receiptNo: receipt),
    );
    if (d == null || !mounted) return;
    if (d.discount != row.invoice.discount) {
      await widget.fees.setDiscount(
        invoiceId: row.invoice.id,
        discount: d.discount,
        reason: d.note,
      );
    }
    if (d.amount > 0) {
      await widget.fees.pay(
        invoiceId: row.invoice.id,
        amount: d.amount,
        method: d.method,
        receiptNo: receipt,
        byUserId: widget.session.userId,
        note: d.note,
      );
    }
    if (!mounted) return;
    final l = S.of(context).locale;
    showToast(context, tr('تادیه ثبت شوه — رسید {0}', [l.num(receipt)]));
    if (d.print && d.amount > 0) {
      final pay = (await widget.fees.paymentsOf(
        row.invoice.id,
      )).firstWhere((x) => x.receiptNo == receipt);
      await _printReceipt(row, pay);
    }
  }

  Future<void> _printReceipt(InvoiceRow r, FeePayment pay) => printVoucher(
    head: widget.head ?? const Letterhead(name: ''),
    row: LedgerRow(
      source: 'fee',
      sourceId: pay.id,
      isIn: true,
      amount: pay.amount,
      date: pay.paidOn,
      category: '${r.feeName} — ${periodLabel(r.invoice.period, appLocale)}',
      method: pay.method,
      party: tr('{0} د {1} ({2})', [
        _full(r.student),
        r.student.fatherName,
        r.className ?? '—',
      ]),
      note: [
        ?pay.note,
        if (r.balance > 0)
          tr('پاتې پور: {0} افغانۍ', [appLocale.grouped(r.balance)]),
      ].join(' · '),
      voucherNo: pay.receiptNo,
    ),
  );

  Future<void> _menu(String key, InvoiceRow r) async {
    final l = S.of(context).locale;
    final by = widget.session.actor;
    switch (key) {
      case 'history':
        await showDialog<void>(
          context: context,
          builder: (_) => _HistoryDialog(
            fees: widget.fees,
            row: r,
            canDelete: _canDelete,
            session: widget.session,
            onPrint: (pay) => _printReceipt(r, pay),
          ),
        );
      case 'waive':
        final reason = TextEditingController();
        final ok = await showDialog<bool>(
          context: context,
          builder: (dialog) => AppDialog(
            icon: Icons.volunteer_activism_rounded,
            color: AppColors.modLeave,
            title: tr('بل وبښل شي؟'),
            hint: tr('{0} — {1} به نور نه غوښتل کېږي.', [
              _full(r.student),
              money(l, r.balance),
            ]),
            saveLabel: tr('هو، ویې بښه'),
            onSave: () => Navigator.of(dialog).pop(true),
            child: LabeledField(
              label: tr('ولې؟ (اختیاري)'),
              child: TextBox(
                controller: reason,
                autofocus: true,
                hint: tr('لکه: یتیم، بېوزلې کورنۍ'),
              ),
            ),
          ),
        );
        if (ok == true) {
          await widget.fees.waive(
            r.invoice.id,
            reason: reason.text.trim().isEmpty ? null : reason.text.trim(),
            byUserId: widget.session.userId,
          );
        }
      case 'unwaive':
        await widget.fees.unwaive(r.invoice.id, by: by);
      case 'delete':
        final ok = await confirmDialog(
          context,
          title: tr('بل ړنګ شي؟'),
          detail: tr('د {0} د {1} بل ({2}) به ورک شي.', [
            _full(r.student),
            periodLabel(r.invoice.period, l),
            money(l, r.payable),
          ]),
          yes: tr('ړنګ يې کړه'),
        );
        if (!ok) return;
        final err = await widget.fees.removeInvoice(r.invoice.id, by: by);
        if (err != null && mounted) {
          showToast(context, err, color: AppColors.danger);
        }
    }
  }

  void _typeDialog([FeeType? t]) => showDialog<void>(
    context: context,
    builder: (_) => _TypeDialog(fees: widget.fees, type: t, grades: _grades),
  );

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final s = _summary;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SegmentedChoice<int>(
                value: _tab,
                color: AppColors.modFees,
                onChanged: (v) => setState(() => _tab = v),
                options: [
                  (
                    value: 0,
                    label: tr('بلونه او تادیې'),
                    icon: Icons.receipt_long_rounded,
                  ),
                  (
                    value: 1,
                    label: tr('پوروړي'),
                    icon: Icons.person_search_rounded,
                  ),
                  (
                    value: 2,
                    label: tr('د فیس ډولونه'),
                    icon: Icons.category_rounded,
                  ),
                ],
              ),
              const Spacer(),
              if (_tab == 2 && _canEdit)
                FilledButton.icon(
                  onPressed: _typeDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوی ډول')),
                )
              else if (_canPay)
                FilledButton.icon(
                  onPressed: _generate,
                  icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  label: Text(tr('د میاشتې بلونه جوړ کړه')),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_tab != 2) ...[
            StatRow(
              children: [
                StatTile(
                  icon: Icons.request_quote_rounded,
                  color: AppColors.info,
                  value: money(l, s.payable),
                  label: tr('د ورکړې وړ'),
                  note: _period == null
                      ? tr('ټولې میاشتې')
                      : periodLabel(_period!, l),
                ),
                StatTile(
                  icon: Icons.check_circle_rounded,
                  color: AppColors.success,
                  value: money(l, s.collected),
                  label: tr('راټول شوی'),
                  note: tr('{0}٪ د ټولو', [l.num(s.percent.round())]),
                ),
                StatTile(
                  icon: Icons.pending_rounded,
                  color: s.outstanding > 0
                      ? AppColors.danger
                      : AppColors.success,
                  value: money(l, s.outstanding),
                  label: tr('پاتې'),
                ),
                StatTile(
                  icon: Icons.person_search_rounded,
                  color: AppColors.warning,
                  value: l.num(_defaulters.length),
                  label: tr('پوروړي کورنۍ'),
                  selected: _tab == 1,
                  onTap: () => setState(() => _tab = _tab == 1 ? 0 : 1),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilterBar(
              searchController: _search,
              onSearchChanged: (_) => _filter(() {}),
              searchHint: tr('نوم، د پلار نوم یا نمبر…'),
              primary: [
                QuickFilter<int>(
                  label: tr('ټول ټولګي'),
                  icon: Icons.meeting_room_rounded,
                  value: _section,
                  options: [
                    for (final x in _sections)
                      (value: x.sectionId, label: x.label),
                  ],
                  onChanged: (v) => _filter(() => _section = v),
                ),
                if (_tab == 0)
                  QuickFilter<String>(
                    label: tr('ټولې میاشتې'),
                    icon: Icons.calendar_month_rounded,
                    value: _period,
                    options: [
                      for (final x in _periods)
                        (value: x, label: periodLabel(x, l)),
                    ],
                    onChanged: (v) => _filter(() => _period = v),
                  ),
                if (_tab == 0)
                  QuickFilter<String>(
                    label: tr('ټول حالتونه'),
                    icon: Icons.filter_list_rounded,
                    value: _status,
                    options: [
                      (value: 'unpaid', label: tr('نه دي ورکړل شوي')),
                      (value: 'partial', label: tr('نیمګړي')),
                      (value: 'paid', label: tr('ورکړل شوي')),
                      (value: 'waived', label: tr('بښل شوي')),
                    ],
                    onChanged: (v) => _filter(() => _status = v),
                  ),
              ],
              countLabel: _tab == 0
                  ? tr('{0} بلونه', [l.num(_page.total)])
                  : tr('{0} پوروړي', [l.num(_defaulters.length)]),
            ),
            const SizedBox(height: 12),
          ],
          Expanded(
            child: switch (_tab) {
              0 => _invoices(l),
              1 => _debtors(l),
              _ => _typeList(l),
            },
          ),
          if (_tab == 0 && _page.total > _pageSize) ...[
            const SizedBox(height: 12),
            PagerBar(
              offset: _offset,
              limit: _pageSize,
              total: _page.total,
              onOffsetChanged: (v) {
                _offset = v;
                _load();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _who(Student s, String? cls) => InkWell(
    onTap: widget.onOpenStudent == null
        ? null
        : () => widget.onOpenStudent!(s.id),
    child: PersonCell(
      name: _full(s),
      detail: tr('ولد {0} · {1}', [s.fatherName, cls ?? '—']),
      color: AppColors.modFees,
    ),
  );

  Widget _invoices(AppLocale l) {
    final p = context.palette;
    return DataTableView<InvoiceRow>(
      loading: _loading,
      rows: _page.items,
      emptyIcon: Icons.receipt_long_rounded,
      emptyTitle: _periods.isEmpty
          ? tr('لا هېڅ بل نشته')
          : tr('هېڅ بل ونه موندل شو'),
      emptyHint: _periods.isEmpty
          ? tr(
              '«د میاشتې بلونه جوړ کړه» کېکاږئ — د ټولو شاګردانو لپاره یو ځای.',
            )
          : null,
      columns: [
        TableColumn(
          title: tr('شاګرد'),
          flex: 4,
          cell: (_, r) => _who(r.student, r.className),
        ),
        TableColumn(
          title: tr('فیس'),
          flex: 2,
          cell: (_, r) => TwoLine(r.feeName, periodLabel(r.invoice.period, l)),
        ),
        TableColumn(
          title: tr('اندازه'),
          width: 116,
          cell: (_, r) => TwoLine(
            l.grouped(r.payable),
            r.invoice.discount > 0
                ? tr('تخفیف {0}', [l.grouped(r.invoice.discount)])
                : null,
          ),
        ),
        TableColumn(
          title: tr('ورکړل شوی'),
          width: 100,
          cell: (_, r) => Text(
            l.grouped(r.paid),
            style: TextStyle(fontSize: 13, color: p.inkSoft),
          ),
        ),
        TableColumn(
          title: tr('پاتې'),
          width: 100,
          cell: (_, r) => Text(
            r.isSettled ? '—' : l.grouped(r.balance),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: r.isSettled
                  ? p.faint
                  : r.isOverdue
                  ? AppColors.danger
                  : p.ink,
            ),
          ),
        ),
        TableColumn(
          title: tr('حالت'),
          width: 116,
          cell: (_, r) {
            final (label, color) = invoiceLook(r.invoice, overdue: r.isOverdue);
            return StatusChip(label: label, color: color);
          },
        ),
        TableColumn(
          title: '',
          width: 150,
          cell: (_, r) => Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (!r.isSettled && _canPay)
                FilledButton(
                  onPressed: () => _collect(r),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: Text(
                    tr('تادیه'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              RowMenu(
                items: [
                  (
                    key: 'history',
                    label: tr('تادیې او رسیدونه'),
                    icon: Icons.receipt_long_rounded,
                    danger: false,
                  ),
                  if (_canEdit && r.invoice.status == 'waived')
                    (
                      key: 'unwaive',
                      label: tr('بښل بېرته واخله'),
                      icon: Icons.undo_rounded,
                      danger: false,
                    ),
                  if (_canEdit && !r.isSettled)
                    (
                      key: 'waive',
                      label: tr('پاتې يې وبښه'),
                      icon: Icons.volunteer_activism_rounded,
                      danger: false,
                    ),
                  if (_canDelete && r.paid == 0)
                    (
                      key: 'delete',
                      label: tr('بل ړنګول'),
                      icon: Icons.delete_outline_rounded,
                      danger: true,
                    ),
                ],
                onSelected: (k) => _menu(k, r),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _debtors(AppLocale l) => DataTableView<Defaulter>(
    loading: _loading,
    rows: _defaulters,
    emptyIcon: Icons.verified_rounded,
    emptyTitle: tr('هېڅ پوروړی نشته'),
    emptyHint: tr('ټولو کورنیو خپل فیس ورکړی.'),
    columns: [
      TableColumn(
        title: tr('شاګرد'),
        flex: 4,
        cell: (_, r) => _who(r.student, r.className),
      ),
      TableColumn(
        title: tr('څو بلونه'),
        flex: 2,
        cell: (_, r) => StatusChip(
          label: tr('{0} بلونه', [l.num(r.months)]),
          color: r.months >= 3 ? AppColors.danger : AppColors.warning,
        ),
      ),
      TableColumn(
        title: tr('پاتې پور'),
        flex: 2,
        cell: (_, r) => Text(
          money(l, r.balance),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppColors.danger,
          ),
        ),
      ),
      TableColumn(
        title: '',
        width: 140,
        cell: (_, r) => TextButton.icon(
          onPressed: () => _filter(() {
            _tab = 0;
            _period = null;
            _status = null;
            _search.text = r.student.admissionNo;
          }),
          icon: const Icon(Icons.receipt_long_rounded, size: 16),
          label: Text(tr('بلونه يې'), style: const TextStyle(fontSize: 12.5)),
        ),
      ),
    ],
  );

  Widget _typeList(AppLocale l) {
    final p = context.palette;
    return DataTableView<FeeType>(
      rows: _types,
      emptyTitle: tr('هېڅ د فیس ډول نشته'),
      onRowTap: _canEdit ? _typeDialog : null,
      columns: [
        TableColumn(
          title: tr('ډول'),
          flex: 3,
          cell: (_, t) => TwoLine(
            t.name,
            _grades.where((g) => g.id == t.gradeId).firstOrNull?.name ??
                tr('د ټولو ټولګیو لپاره'),
          ),
        ),
        TableColumn(
          title: tr('څه وخت'),
          flex: 2,
          cell: (_, t) => Text(
            feeFrequencies[t.frequency] ?? t.frequency,
            style: TextStyle(fontSize: 13, color: p.inkSoft),
          ),
        ),
        TableColumn(
          title: tr('اندازه'),
          flex: 2,
          cell: (_, t) => Text(
            money(l, t.amount),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: t.isActive ? p.ink : p.faint,
            ),
          ),
        ),
        TableColumn(
          title: tr('فعال'),
          width: 90,
          cell: (_, t) => Switch(
            value: t.isActive,
            onChanged: _canEdit
                ? (v) => widget.fees.setTypeActive(t.id, v)
                : null,
          ),
        ),
      ],
    );
  }
}

class _TypeDialog extends StatefulWidget {
  final FeeRepository fees;
  final FeeType? type;
  final List<Grade> grades;
  const _TypeDialog({required this.fees, required this.grades, this.type});

  @override
  State<_TypeDialog> createState() => _TypeDialogState();
}

class _TypeDialogState extends State<_TypeDialog> {
  late final t = widget.type;
  late final _name = TextEditingController(text: t?.name);
  late final _amount = TextEditingController(
    text: t == null ? '' : Numerals.local('${t!.amount}'),
  );
  late String _freq = t?.frequency ?? 'monthly';
  late int? _grade = t?.gradeId;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseInt(_amount.text) ?? 0;
    if (_name.text.trim().isEmpty) {
      return setState(() => _error = tr('نوم يې ولیکئ.'));
    }
    if (amount <= 0) return setState(() => _error = tr('اندازه ولیکئ.'));
    if (t == null) {
      await widget.fees.addType(
        name: _name.text.trim(),
        amount: amount,
        frequency: _freq,
        gradeId: _grade,
      );
    } else {
      await widget.fees.updateType(
        id: t!.id,
        name: _name.text.trim(),
        amount: amount,
        frequency: _freq,
        gradeId: _grade,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: Icons.category_rounded,
    color: AppColors.modFees,
    title: t == null ? tr('د فیس نوی ډول') : tr('د فیس ډول سمول'),
    hint: t == null ? null : tr('پخواني بلونه نه بدلېږي — یوازې راتلونکي.'),
    error: _error,
    onSave: _save,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          flex: const [3, 2],
          children: [
            LabeledField(
              label: tr('نوم'),
              required: true,
              child: TextBox(
                controller: _name,
                autofocus: true,
                hint: tr('لکه: میاشتنی فیس، د ټرانسپورټ فیس'),
              ),
            ),
            LabeledField(
              label: tr('اندازه'),
              required: true,
              child: TextBox(
                controller: _amount,
                number: true,
                suffix: tr('؋'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: tr('څه وخت؟'),
          child: ChipChoice<String>(
            value: _freq,
            onChanged: (v) => setState(() => _freq = v),
            options: [
              for (final f in feeFrequencies.entries)
                (
                  value: f.key,
                  label: f.value,
                  color: AppColors.modFees,
                  icon: null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: tr('د چا لپاره؟'),
          child: DropdownButtonFormField<int?>(
            initialValue: _grade,
            isExpanded: true,
            items: [
              DropdownMenuItem(child: Text(tr('د ټولو ټولګیو لپاره'))),
              for (final g in widget.grades)
                DropdownMenuItem(value: g.id, child: Text(g.name)),
            ],
            onChanged: (v) => setState(() => _grade = v),
          ),
        ),
      ],
    ),
  );
}

class _GenerateDraft {
  final int feeTypeId;
  final String period;
  final DateTime dueDate;
  final int? sectionId;
  const _GenerateDraft({
    required this.feeTypeId,
    required this.period,
    required this.dueDate,
    this.sectionId,
  });
}

class _GenerateDialog extends StatefulWidget {
  final List<FeeType> types;
  final List<SectionOption> sections;
  const _GenerateDialog({required this.types, required this.sections});

  @override
  State<_GenerateDialog> createState() => _GenerateDialogState();
}

class _GenerateDialogState extends State<_GenerateDialog> {
  late final _active = widget.types.where((t) => t.isActive).toList();
  late int? _typeId = _active.firstOrNull?.id;
  String _period = periodOf(appNow());
  int? _section;
  late DateTime _due = _dueFor(_period);
  bool _dueTouched = false;

  /// وروستۍ نېټه پخپله د میاشتې لسمه — یو عام دود.
  static DateTime _dueFor(String period) {
    final r = periodRange(period);
    if (r == null) return appNow().add(const Duration(days: 10));
    return DateTime(r.from.year, r.from.month, r.from.day + 9);
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    return AppDialog(
      icon: Icons.receipt_long_rounded,
      color: AppColors.modFees,
      title: tr('د میاشتې بلونه جوړول'),
      hint: tr(
        'د هر فعال شاګرد لپاره یو بل. دوه ځله کېکاږل دوه بلونه نه جوړوي.',
      ),
      saveLabel: tr('بلونه جوړ کړه'),
      onSave: _typeId == null
          ? null
          : () => Navigator.pop(
              context,
              _GenerateDraft(
                feeTypeId: _typeId!,
                period: _period,
                dueDate: _due,
                sectionId: _section,
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('کوم فیس؟'),
            child: ChipChoice<int>(
              value: _typeId,
              onChanged: (v) => setState(() => _typeId = v),
              options: [
                for (final t in _active)
                  (
                    value: t.id,
                    label: '${t.name} — ${money(l, t.amount)}',
                    color: AppColors.modFees,
                    icon: null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('د کومې میاشتې؟'),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PeriodStepper(
                period: _period,
                onChanged: (v) => setState(() {
                  _period = v;
                  if (!_dueTouched) _due = _dueFor(v);
                }),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FieldRow(
            children: [
              LabeledField(
                label: tr('د چا لپاره؟'),
                child: DropdownButtonFormField<int?>(
                  initialValue: _section,
                  isExpanded: true,
                  items: [
                    DropdownMenuItem(child: Text(tr('ټول ټولګي'))),
                    for (final x in widget.sections)
                      DropdownMenuItem(
                        value: x.sectionId,
                        child: Text(x.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _section = v),
                ),
              ),
              LabeledField(
                label: tr('د ورکړې وروستۍ نېټه'),
                child: DateField(
                  value: _due,
                  onChanged: (d) => setState(() {
                    _due = d;
                    _dueTouched = true;
                  }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PayDraft {
  final int amount;
  final int discount;
  final String method;
  final String? note;
  final bool print;
  const _PayDraft({
    required this.amount,
    required this.discount,
    required this.method,
    required this.print,
    this.note,
  });
}

class _PayDialog extends StatefulWidget {
  final InvoiceRow row;
  final String receiptNo;
  const _PayDialog({required this.row, required this.receiptNo});

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  late final _amount = TextEditingController(
    text: Numerals.local('${widget.row.balance}'),
  );
  late final _discount = TextEditingController(
    text: Numerals.local('${widget.row.invoice.discount}'),
  );
  final _note = TextEditingController();
  String _method = 'cash';
  bool _print = true;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _discount.dispose();
    _note.dispose();
    super.dispose();
  }

  int get _disc => parseInt(_discount.text) ?? 0;

  /// وروسته له تخفیفه پاتې.
  int get _due => widget.row.invoice.amount - _disc - widget.row.paid;

  void _save() {
    final l = S.of(context).locale;
    final amount = parseInt(_amount.text) ?? 0;
    if (_disc < 0 || _due < 0) {
      return setState(() => _error = tr('تخفیف تر پاتې پیسو ډېر دی.'));
    }
    if (amount > _due) {
      return setState(
        () => _error = tr('یوازې {0} پاتې دي — تر دې ډېرې مه اخلئ.', [
          money(l, _due),
        ]),
      );
    }
    if (amount <= 0 && _disc == widget.row.invoice.discount) {
      return setState(() => _error = tr('اندازه ولیکئ.'));
    }
    Navigator.pop(
      context,
      _PayDraft(
        amount: amount < 0 ? 0 : amount,
        discount: _disc,
        method: _method,
        print: _print,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final r = widget.row;
    Widget cell(String label, int v, {Color? color}) => Expanded(
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
          const SizedBox(height: 3),
          Text(
            money(l, v),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color ?? p.ink,
            ),
          ),
        ],
      ),
    );

    return AppDialog(
      icon: Icons.payments_rounded,
      color: AppColors.modFees,
      title: tr('تادیه — {0}', [_full(r.student)]),
      hint: tr('{0} · {1} · رسید {2}', [
        r.feeName,
        periodLabel(r.invoice.period, l),
        l.num(widget.receiptNo),
      ]),
      error: _error,
      saveLabel: _print ? tr('ثبت او رسید چاپ') : tr('ثبت'),
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                cell(trAs('فیس', 'بل'), r.invoice.amount),
                cell(tr('ورکړل شوي'), r.paid, color: AppColors.modHifz),
                cell(tr('پاتې'), _due, color: AppColors.danger),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FieldRow(
            children: [
              LabeledField(
                label: tr('څومره يې راوړي؟'),
                required: true,
                child: TextBox(
                  controller: _amount,
                  number: true,
                  autofocus: true,
                  suffix: tr('؋'),
                ),
              ),
              LabeledField(
                label: tr('تخفیف'),
                child: TextBox(
                  controller: _discount,
                  number: true,
                  suffix: tr('؋'),
                  onChanged: (_) => setState(() {
                    if (_due >= 0) {
                      _amount.text = Numerals.local('$_due');
                    }
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('څنګه'),
            child: ChipChoice<String>(
              value: _method,
              onChanged: (v) => setState(() => _method = v),
              options: [
                for (final m in payMethods.entries)
                  (
                    value: m.key,
                    label: m.value,
                    color: AppColors.modFees,
                    icon: null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('یادونه'),
            child: TextBox(controller: _note, hint: tr('یا د تخفیف لامل')),
          ),
          const SizedBox(height: 6),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _print,
            onChanged: (v) => setState(() => _print = v ?? true),
            title: Text(
              tr('رسید چاپ کړه'),
              style: TextStyle(fontSize: 13, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// د یوه بل ټولې تادیې — رسید بیا چاپول، غلطه تادیه لرې کول.
class _HistoryDialog extends StatefulWidget {
  final FeeRepository fees;
  final InvoiceRow row;
  final bool canDelete;
  final Session session;
  final Future<void> Function(FeePayment) onPrint;
  const _HistoryDialog({
    required this.fees,
    required this.row,
    required this.canDelete,
    required this.session,
    required this.onPrint,
  });

  @override
  State<_HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends State<_HistoryDialog> {
  List<FeePayment>? _pays;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await widget.fees.paymentsOf(widget.row.invoice.id);
    if (mounted) setState(() => _pays = p);
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final r = widget.row;
    final pays = _pays;
    return AppDialog(
      icon: Icons.receipt_long_rounded,
      color: AppColors.modFees,
      viewOnly: true,
      title: tr('تادیې — {0}', [_full(r.student)]),
      hint:
          '${r.feeName} · ${periodLabel(r.invoice.period, l)}'
          '${r.invoice.discountReason == null ? '' : ' · ${r.invoice.discountReason}'}',
      width: 540,
      child: pays == null
          ? const SizedBox(height: 60)
          : pays.isEmpty
          ? EmptyState(
              icon: Icons.receipt_long_rounded,
              text: tr('لا هېڅ تادیه نه ده شوې'),
            )
          : Column(
              children: [
                for (final x in pays)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: TwoLine(
                            money(l, x.amount),
                            '${context.cal.long(x.paidOn)} · '
                            '${payMethods[x.method] ?? x.method}'
                            '${x.note == null ? '' : ' · ${x.note}'}',
                          ),
                        ),
                        Text(
                          l.num(x.receiptNo),
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.palette.muted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: tr('رسید چاپول'),
                          onPressed: () => widget.onPrint(x),
                          icon: const Icon(Icons.print_rounded, size: 18),
                        ),
                        if (widget.canDelete)
                          IconButton(
                            tooltip: tr('غلطه تادیه لرې کول'),
                            onPressed: () async {
                              final ok = await confirmDialog(
                                context,
                                title: tr('تادیه لرې شي؟'),
                                detail: tr(
                                  'رسید {0} — {1}. بل به بېرته پوروړی شي او کار په تاریخچه کې لیکل کېږي.',
                                  [l.num(x.receiptNo), money(l, x.amount)],
                                ),
                                yes: tr('لرې يې کړه'),
                              );
                              if (!ok) return;
                              await widget.fees.removePayment(
                                x.id,
                                by: widget.session.actor,
                              );
                              await _load();
                            },
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.danger,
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
