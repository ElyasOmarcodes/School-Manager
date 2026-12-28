import 'package:flutter/material.dart';

import '../../core/widgets/live_reload.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/photo_store.dart';
import '../../core/widgets/form_kit.dart';
import '../../data/db/database.dart';
import '../../data/repositories/staff_repository.dart';
import '../../data/repositories/student_repository.dart' show Paged;
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../teachers/teacher_profile_page.dart'
    show teacherStatusColor, teacherStatusLabel;
import 'employee_form.dart';
import '../../core/l10n/tr.dart';

/// د کارمندانو پاڼه — هغه چې استادان نه دي.
///
/// **ولې له استادانو جلا؟** ځکه چې د سرایدار، محاسب او ساتونکي
/// ریکارډ بېل شیان لري: هغوی ټولګی نه لري، مضمون نه لري، او د
/// مهالویش سره تړاو نه لري. که یو جدول وای، نیمې خانې به تل تشې
/// وې او لټون به يې ګډ کاوه.
class StaffPage extends StatefulWidget {
  final StaffRepository repo;
  final Session session;

  /// د عکسونو پوښۍ — `null` = عکس نه شي اچول کېدی.
  final PhotoStore? photos;

  const StaffPage({
    super.key,
    required this.repo,
    required this.session,
    this.photos,
  });

  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> with LiveReload<StaffPage> {
  static const int _pageSize = 50;

  StaffFilter _filter = const StaffFilter();
  bool _showFilters = false;
  int _offset = 0;
  bool _loading = true;
  Paged<StaffRow> _page = const Paged([], 0);
  List<DepartmentPayroll> _payroll = const [];
  ({int staffTotal, int teacherTotal, int headcount})? _wages;

  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    final db = widget.repo.db;
    watchTables(db, [
      db.staffMembers,
      db.payrollItems,
    ], () => _load(live: true));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool live = false}) async {
    if (!live) setState(() => _loading = true);
    final page = await widget.repo.list(
      filter: _filter,
      limit: _pageSize,
      offset: _offset,
    );
    final payroll = await widget.repo.payrollByDepartment();
    final wages = await widget.repo.monthlyWageBill();

    if (!mounted) return;
    setState(() {
      _page = page;
      _payroll = payroll;
      _wages = wages;
      _loading = false;
    });
  }

  Future<void> _edit([StaffMember? old]) async {
    final no = old?.employeeNo ?? await widget.repo.nextEmployeeNo();
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EmployeeForm.staff(
        employeeNo: no,
        existing: old,
        photos: widget.photos,
        onSave: (c) => old == null
            ? widget.repo.add(
                staff: c,
                byUserId: widget.session.userId,
                byUserName: widget.session.username,
              )
            : widget.repo.update(
                id: old.id,
                patch: c,
                byUserId: widget.session.userId,
                byUserName: widget.session.username,
              ),
      ),
    );
    if (saved != true || !mounted) return;
    await _load();
    if (!mounted) return;
    showToast(
      context,
      old == null ? tr('کارمند ثبت شو.') : tr('بدلونونه ثبت شول.'),
    );
  }

  Future<void> _remove(StaffMember m) async {
    final yes = await confirmDialog(
      context,
      title: tr('«{0}» ړنګ شي؟', [m.fullName]),
      detail: tr(
        'له لیسته لرې کېږي. د معاش او حاضرۍ پخوانی تاریخچه يې پاتې کېږي.',
      ),
      yes: tr('ړنګ کړه'),
      icon: Icons.delete_outline_rounded,
    );
    if (!yes) return;
    await widget.repo.softDelete(
      m.id,
      byUserId: widget.session.userId,
      byUserName: widget.session.username,
    );
    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = S.of(context).locale;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: FilterBar(
              searchController: _search,
              onSearchChanged: (v) {
                setState(() {
                  _filter = _filter.copyWith(query: v);
                  _offset = 0;
                });
                _load();
              },
              searchHint: tr('نوم، نمبر یا دنده…'),
              primary: [
                QuickFilter<String>(
                  label: tr('ټولې څانګې'),
                  icon: Icons.apartment_rounded,
                  value: _filter.department,
                  options: [
                    for (final d in staffDepartments) (value: d, label: d),
                  ],
                  onChanged: (d) {
                    setState(() {
                      _filter = d == null
                          ? _filter.copyWith(clearDepartment: true)
                          : _filter.copyWith(department: d);
                      _offset = 0;
                    });
                    _load();
                  },
                ),
              ],
              activeCount: _filter.advancedCount,
              open: _showFilters,
              onToggle: () => setState(() => _showFilters = !_showFilters),
              countLabel: _wages == null
                  ? null
                  : tr('میاشتنی معاش: {0} افغانۍ', [
                      locale.grouped(_wages!.staffTotal + _wages!.teacherTotal),
                    ]),
              actions: [
                FilledButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.person_add_rounded, size: 18),
                  label: Text(tr('نوی کارمند')),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.modStaff,
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    textStyle: const TextStyle(
                      fontFamily: AppTheme.fontFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          FilterSheet(
            open: _showFilters,
            activeCount: _filter.advancedCount,
            onClear: () {
              setState(() {
                _filter = StaffFilter(
                  query: _filter.query,
                  department: _filter.department,
                );
                _offset = 0;
              });
              _load();
            },
            children: [
              FilterDropdown<String>(
                label: tr('حالت'),
                allLabel: tr('ټول حالتونه'),
                value: _filter.status,
                options: [
                  (value: 'active', label: tr('فعال')),
                  (value: 'on_leave', label: tr('په رخصتۍ')),
                  (value: 'resigned', label: tr('استعفا')),
                  (value: 'terminated', label: tr('ګوښه شوی')),
                ],
                onChanged: (v) {
                  setState(() {
                    _filter = v == null
                        ? _filter.copyWith(clearStatus: true)
                        : _filter.copyWith(status: v);
                    _offset = 0;
                  });
                  _load();
                },
              ),
              FilterDropdown<String>(
                label: tr('جنس'),
                allLabel: tr('ټول جنس'),
                value: _filter.gender,
                options: [
                  (value: 'male', label: tr('نارینه')),
                  (value: 'female', label: tr('ښځینه')),
                ],
                onChanged: (v) {
                  setState(() {
                    _filter = v == null
                        ? _filter.copyWith(clearGender: true)
                        : _filter.copyWith(gender: v);
                    _offset = 0;
                  });
                  _load();
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _buildTable(p, locale)),
                const SizedBox(width: 18),
                SizedBox(width: 250, child: _buildPayroll(p, locale)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PagerBar(
            offset: _offset,
            limit: _pageSize,
            total: _page.total,
            onOffsetChanged: (v) {
              setState(() => _offset = v);
              _load();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTable(AppPalette p, AppLocale locale) {
    return DataTableView<StaffRow>(
      loading: _loading,
      rows: _page.items,
      emptyIcon: Icons.badge_rounded,
      emptyTitle: tr('لا هېڅ کارمند نه دی ثبت شوی'),
      emptyHint: tr('سرایدار، محاسب، ساتونکی — هغه چې استادان نه دي.'),
      columns: [
        TableColumn(
          title: tr('کارمند'),
          flex: 5,
          cell: (context, r) => Row(
            children: [
              AvatarCell(
                name: r.staff.fullName,
                photoPath: r.staff.photoPath,
                color: AppColors.modStaff,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      r.staff.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      locale.num(r.staff.employeeNo),
                      style: AppTheme.tabular(
                        TextStyle(fontSize: 11, color: p.faint),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        TableColumn(
          title: tr('دنده'),
          flex: 2,
          cell: (context, r) => Text(
            r.staff.jobTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: p.inkSoft),
          ),
        ),
        TableColumn(
          title: tr('څانګه'),
          width: 120,
          cell: (context, r) => StatusChip(
            label: r.staff.department ?? tr('بل'),
            color: AppColors.modStaff,
          ),
        ),
        TableColumn(
          title: tr('تلیفون'),
          width: 130,
          cell: (context, r) => Text(
            r.staff.phone == null ? '—' : locale.serial(r.staff.phone!),
            style: AppTheme.tabular(TextStyle(fontSize: 12, color: p.inkSoft)),
          ),
        ),
        TableColumn(
          title: tr('معاش'),
          width: 118,
          cell: (context, r) => Text(
            r.staff.monthlySalary == null
                ? '—'
                : locale.grouped(r.staff.monthlySalary!),
            style: AppTheme.tabular(
              TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: p.inkSoft,
              ),
            ),
          ),
        ),
        TableColumn(
          title: tr('حالت'),
          width: 104,
          cell: (context, r) => StatusChip(
            label: teacherStatusLabel(r.staff.status),
            color: teacherStatusColor(r.staff.status),
          ),
        ),
        TableColumn(
          title: '',
          width: 104,
          cell: (context, r) => Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: tr('سمول'),
                onPressed: () => _edit(r.staff),
                icon: Icon(Icons.edit_rounded, size: 16, color: p.muted),
              ),
              IconButton(
                tooltip: tr('ړنګول'),
                onPressed: () => _remove(r.staff),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 17,
                  color: p.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPayroll(AppPalette p, AppLocale locale) {
    final max = _payroll.isEmpty
        ? 1
        : _payroll.map((e) => e.monthlyTotal).reduce((a, b) => a > b ? a : b);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('د څانګو معاشونه'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('یوازې فعال کارمندان — استادان دلته نه شمېرل کېږي.'),
            style: TextStyle(fontSize: 11.5, height: 1.7, color: p.muted),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _payroll.isEmpty
                ? Center(
                    child: Text(
                      '—',
                      style: TextStyle(fontSize: 13, color: p.faint),
                    ),
                  )
                : ListView.separated(
                    itemCount: _payroll.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, i) {
                      final d = _payroll[i];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  d.department,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                              Text(
                                tr('{0} تنه', [locale.num(d.headcount)]),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: p.muted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(
                                begin: 0,
                                end: max == 0 ? 0 : d.monthlyTotal / max,
                              ),
                              duration: AppMotion.counter,
                              curve: AppMotion.standard,
                              builder: (_, v, __) => LinearProgressIndicator(
                                value: v,
                                minHeight: 6,
                                backgroundColor: p.surfaceAlt,
                                valueColor: const AlwaysStoppedAnimation(
                                  AppColors.modPayroll,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            tr('{0} افغانۍ', [locale.grouped(d.monthlyTotal)]),
                            style: AppTheme.tabular(
                              TextStyle(fontSize: 11.5, color: p.faint),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          if (_wages != null) ...[
            Divider(color: p.line, height: 26),
            _WageRow(
              label: tr('استادان'),
              value: locale.grouped(_wages!.teacherTotal),
            ),
            const SizedBox(height: 7),
            _WageRow(
              label: tr('کارمندان'),
              value: locale.grouped(_wages!.staffTotal),
            ),
            const SizedBox(height: 7),
            _WageRow(
              label: tr('ټول'),
              value: locale.grouped(_wages!.teacherTotal + _wages!.staffTotal),
              bold: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _WageRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _WageRow({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: bold ? p.ink : p.muted,
            ),
          ),
        ),
        Text(
          value,
          style: AppTheme.tabular(
            TextStyle(
              fontSize: bold ? 13 : 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: bold ? AppColors.modPayroll : p.inkSoft,
            ),
          ),
        ),
      ],
    );
  }
}
