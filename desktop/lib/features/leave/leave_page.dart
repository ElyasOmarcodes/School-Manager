import 'package:flutter/material.dart';

import '../../core/widgets/live_reload.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/calendars.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/repositories/student_repository.dart' show Paged;
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// د اجازت‌نامو پاڼه — تصویب او ردول.
///
/// **دا ولې د حاضرۍ سره تړلې ده؟** کله چې یوه اجازه منل کېږي، هغه
/// ورځې چې مخکې «غیرحاضر» ثبت شوې وې، «رخصت» ته اوړي. نو د میاشتې
/// رپوټ سم پاتې کېږي، او والدینو ته د غیرحاضرۍ غلط پیغام نه ځي.
class LeavePage extends StatefulWidget {
  final LeaveRepository repo;
  final Session session;

  const LeavePage({super.key, required this.repo, required this.session});

  @override
  State<LeavePage> createState() => _LeavePageState();
}

class _LeavePageState extends State<LeavePage> with LiveReload<LeavePage> {
  static const int _pageSize = 50;

  String? _status = 'pending';
  int _offset = 0;
  bool _loading = true;
  Paged<LeaveRow> _page = const Paged([], 0);

  final _search = TextEditingController();
  String _query = '';
  int? _gradeId;
  String? _reason;
  bool _open = false;
  List<Grade> _grades = const [];
  bool _madrasa = false;

  static Map<String, String> get _reasons => {
    'sick': tr('ناروغي'),
    'family': tr('کورنۍ چاره'),
    'travel': tr('سفر'),
    'official': tr('رسمي'),
    'other': tr('بل'),
  };

  int get _advanced => (_gradeId == null ? 0 : 1) + (_reason == null ? 0 : 1);

  void _set(VoidCallback change) {
    setState(() {
      change();
      _offset = 0;
    });
    _load(live: true);
  }

  Future<void> _boot() async {
    final academic = AcademicRepository(widget.repo.db);
    final grades = await academic.grades();
    final madrasa = await academic.isMadrasa();
    if (!mounted) return;
    setState(() {
      _grades = grades;
      _madrasa = madrasa;
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final db = widget.repo.db;
    watchTables(db, [
      db.leaveRequests,
      db.students,
      db.teachers,
      db.staffMembers,
    ], () => _load(live: true));
    _boot();
    _load();
  }

  Future<void> _load({bool live = false}) async {
    if (!live) setState(() => _loading = true);
    final page = await widget.repo.list(
      status: _status,
      query: _query,
      gradeId: _gradeId,
      reason: _reason,
      limit: _pageSize,
      offset: _offset,
    );
    if (!mounted) return;
    setState(() {
      _page = page;
      _loading = false;
    });
  }

  Future<void> _decide(LeaveRow row, bool approve) async {
    await widget.repo.decide(
      leaveId: row.request.id,
      approve: approve,
      byUserId: widget.session.userId,
      byUserName: widget.session.username,
    );
    if (!mounted) return;
    await _load();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 460,
        backgroundColor: approve ? AppColors.success : AppColors.modSettings,
        content: Text(
          approve
              ? tr('اجازه ومنل شوه — د هغو ورځو حاضري «رخصت» ته واوښته.')
              : tr('اجازه رد شوه.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: FilterBar(
              searchController: _search,
              searchHint: tr('د شاګرد نوم یا نمبر…'),
              onSearchChanged: (v) => _set(() => _query = v),
              primary: [
                QuickFilter<String>(
                  label: tr('ټول حالتونه'),
                  icon: Icons.flag_rounded,
                  value: _status,
                  options: [
                    (value: 'pending', label: tr('د تمې په حال')),
                    (value: 'approved', label: tr('منل شوې')),
                    (value: 'rejected', label: tr('رد شوې')),
                  ],
                  onChanged: (v) => _set(() => _status = v),
                ),
              ],
              activeCount: _advanced,
              open: _open,
              onToggle: () => setState(() => _open = !_open),
              countLabel: tr('{0} غوښتنې', [locale.grouped(_page.total)]),
            ),
          ),
          FilterSheet(
            open: _open,
            activeCount: _advanced,
            onClear: () => _set(() {
              _gradeId = null;
              _reason = null;
            }),
            children: [
              FilterField(
                label: _madrasa ? tr('درجه') : tr('ټولګی'),
                child: QuickFilter<int>(
                  label: _madrasa ? tr('ټولې درجې') : tr('ټول ټولګي'),
                  expand: true,
                  value: _gradeId,
                  options: [
                    for (final g in _grades) (value: g.id, label: g.name),
                  ],
                  onChanged: (v) => _set(() => _gradeId = v),
                ),
              ),
              FilterField(
                label: tr('لامل'),
                child: QuickFilter<String>(
                  label: tr('ټول لاملونه'),
                  expand: true,
                  value: _reason,
                  options: [
                    for (final e in _reasons.entries)
                      (value: e.key, label: e.value),
                  ],
                  onChanged: (v) => _set(() => _reason = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: DataTableView<LeaveRow>(
              loading: _loading,
              rows: _page.items,
              emptyIcon: Icons.event_available_rounded,
              emptyTitle: _status == 'pending'
                  ? tr('هېڅ غوښتنه د تمې په حال کې نشته')
                  : tr('هېڅ غوښتنه نشته'),
              emptyHint: tr('د ریسیپشن یا د والدینو له اپ څخه راځي.'),
              columns: [
                TableColumn(
                  title: tr('شاګرد'),
                  flex: 3,
                  cell: (context, r) => Row(
                    children: [
                      AvatarCell(
                        name: r.student.firstName,
                        color: AppColors.modLeave,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              [
                                r.student.firstName,
                                if (r.student.lastName?.isNotEmpty ?? false)
                                  r.student.lastName,
                              ].join(' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: p.ink,
                              ),
                            ),
                            Text(
                              r.className ?? '—',
                              style: TextStyle(fontSize: 11.5, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                TableColumn(
                  title: tr('لامل'),
                  flex: 2,
                  cell: (context, r) => Text(
                    _reasons[r.request.reasonType] ?? tr('بل'),
                    style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
                TableColumn(
                  title: tr('موده'),
                  flex: 2,
                  cell: (context, r) => Text(
                    [
                      context.cal.short(r.request.fromDate),
                      if (r.days > 1)
                        '– ${context.cal.short(r.request.toDate)}',
                      ' (${locale.days(r.days)})',
                    ].join(' '),
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12, color: p.inkSoft),
                    ),
                  ),
                ),
                TableColumn(
                  title: tr('حالت'),
                  width: 104,
                  cell: (context, r) => StatusChip(
                    label: switch (r.request.status) {
                      'pending' => tr('د تمې په حال'),
                      'approved' => tr('منل شوې'),
                      'rejected' => tr('رد شوې'),
                      _ => tr('لغوه'),
                    },
                    color: switch (r.request.status) {
                      'pending' => AppColors.warning,
                      'approved' => AppColors.success,
                      _ => AppColors.danger,
                    },
                  ),
                ),
                TableColumn(
                  title: '',
                  width: 168,
                  cell: (context, r) => r.request.status != 'pending'
                      ? const SizedBox.shrink()
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton(
                              onPressed: () => _decide(r, true),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.success,
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                textStyle: const TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              child: Text(tr('ومنه')),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () => _decide(r, false),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                              ),
                              child: Text(tr('رد')),
                            ),
                          ],
                        ),
                ),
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
}
