import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/live_reload.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/photo_store.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/student_repository.dart' show Paged;
import '../../data/repositories/teacher_repository.dart';
import '../../data/repositories/user_repository.dart' show Perm;
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../staff/employee_form.dart';
import 'teacher_profile_page.dart' show teacherStatusColor, teacherStatusLabel;
import '../../core/l10n/tr.dart';

/// د استادانو لیست — د شاګردانو له لیسته په جوړښت کې یو شان.
///
/// **ولې یو شان؟** ځکه چې مدیر ورځ لسګونه ځله له یوه لیسته بل ته
/// ځي. که د استادانو فلټرونه بل ځای کې وو یا بله بڼه يې لرله، هر
/// ځل به يې له سره لټول — او دا هغه ورو والی دی چې نه ښکاري خو
/// ورځ ډېر وخت وخوري.
class TeachersPage extends StatefulWidget {
  final TeacherRepository repo;
  final Session session;
  final AcademicRepository? academic;

  /// د عکسونو پوښۍ — `null` = عکس نه شي اچول کېدی.
  final PhotoStore? photos;

  /// د یوه استاد پروفایل پرانیستل — که `null` وي، کرښه نه پرانیستل کېږي.
  final ValueChanged<int>? onOpenTeacher;

  const TeachersPage({
    super.key,
    required this.repo,
    required this.session,
    this.academic,
    this.photos,
    this.onOpenTeacher,
  });

  @override
  State<TeachersPage> createState() => _TeachersPageState();
}

class _TeachersPageState extends State<TeachersPage>
    with LiveReload<TeachersPage> {
  static const int _pageSize = 50;

  final _search = TextEditingController();
  Timer? _debounce;

  TeacherFilter _filter = const TeacherFilter();
  int _offset = 0;
  bool _loading = true;
  bool _showFilters = false;
  Paged<TeacherRow> _page = const Paged([], 0);

  List<String> _specializations = const [];
  List<String> _qualifications = const [];
  List<Subject> _subjects = const [];

  bool get _canEdit => widget.session.permissions.can('teachers', Perm.edit);
  bool get _canDelete =>
      widget.session.permissions.can('teachers', Perm.delete);

  @override
  void initState() {
    super.initState();
    final db = widget.repo.db;
    watchTables(db, [
      db.teachers,
      db.subjects,
      db.sections,
      db.timetableEntries,
      db.staffAttendances,
    ], () => _load(live: true));
    _boot();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final specs = await widget.repo.specializations();
    final quals = await widget.repo.qualifications();
    final subjects = await widget.academic?.subjects() ?? const <Subject>[];
    if (!mounted) return;
    setState(() {
      _specializations = specs;
      _qualifications = quals;
      _subjects = subjects;
    });
    await _load();
  }

  Future<void> _load({bool live = false}) async {
    if (!live) setState(() => _loading = true);
    final page = await widget.repo.list(
      filter: _filter,
      limit: _pageSize,
      offset: _offset,
    );
    if (!mounted) return;
    setState(() {
      _page = page;
      _loading = false;
    });
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _setFilter(_filter.copyWith(query: v));
    });
  }

  void _setFilter(TeacherFilter next) {
    setState(() {
      _filter = next;
      _offset = 0;
    });
    _load();
  }

  Future<void> _addTeacher() async {
    final employeeNo = await widget.repo.nextEmployeeNo();
    if (!mounted) return;

    final created = await showDialog<bool>(
      context: context,
      builder: (context) => EmployeeForm.teacher(
        employeeNo: employeeNo,
        photos: widget.photos,
        onSave: (companion) async {
          await widget.repo.add(
            teacher: companion,
            byUserId: widget.session.userId,
            byUserName: widget.session.username,
          );
        },
      ),
    );

    if (created == true) {
      setState(() => _offset = 0);
      await _boot();
    }
  }

  Future<void> _editTeacher(Teacher t) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => EmployeeForm.teacher(
        employeeNo: t.employeeNo,
        existing: t,
        photos: widget.photos,
        onSave: (companion) async {
          await widget.repo.update(
            id: t.id,
            patch: companion,
            byUserId: widget.session.userId,
            byUserName: widget.session.username,
          );
        },
      ),
    );
    if (saved == true) await _boot();
  }

  /// **ړنګول د تایید غوښتنه کوي، او وايي څه به پېښ شي.**
  ///
  /// یو استاد ښايي د دوو بخشونو مشر وي او په مهالویش کې ۲۴ ساعته
  /// ولري. که یوازې «ډاډه یاست؟» ښودل کېده، مدیر به نه پوهېده چې
  /// د «هو» له وهلو وروسته به هغه بخشونه بې‌مشره شي.
  Future<void> _deleteTeacher(TeacherRow row) async {
    final s = S.of(context);
    final t = row.teacher;

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('{0} ړنګ کړم؟', [t.fullName])),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'استاد پټېږي — ریکارډ يې نه ورکېږي، نو پخوانی مهالویش او حاضري خوندي پاتې کېږي.',
              ),
            ),
            if (row.homeroomOf.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.report_problem_rounded,
                      size: 17,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        tr('د «{0}» مشري به بې‌خاونده شي.', [row.homeroomOf]),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );

    if (ok != true) return;
    await widget.repo.softDelete(
      t.id,
      byUserId: widget.session.userId,
      byUserName: widget.session.username,
    );
    await _boot();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = s.locale;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: FilterBar(
              searchController: _search,
              onSearchChanged: _onSearch,
              searchHint: tr('نوم، نمبر، تلیفون یا تخصص…'),
              searchWidth: 320,
              primary: [
                if (_specializations.isNotEmpty)
                  QuickFilter<String>(
                    label: tr('ټول تخصصونه'),
                    icon: Icons.psychology_rounded,
                    value: _filter.specialization,
                    options: [
                      for (final x in _specializations) (value: x, label: x),
                    ],
                    onChanged: (v) => _setFilter(
                      v == null
                          ? _filter.copyWith(clearSpecialization: true)
                          : _filter.copyWith(specialization: v),
                    ),
                  ),
              ],
              activeCount: _filter.advancedCount,
              open: _showFilters,
              onToggle: () => setState(() => _showFilters = !_showFilters),
              countLabel: '${locale.grouped(_page.total)} ${s.teachers}',
              actions: [
                FilledButton.icon(
                  onPressed:
                      widget.session.permissions.can('teachers', Perm.create)
                      ? _addTeacher
                      : null,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  icon: const Icon(Icons.person_add_rounded, size: 17),
                  label: Text(tr('نوی استاد')),
                ),
              ],
            ),
          ),
          FilterSheet(
            open: _showFilters,
            activeCount: _filter.advancedCount,
            onClear: () => _setFilter(
              TeacherFilter(
                query: _filter.query,
                sort: _filter.sort,
                specialization: _filter.specialization,
              ),
            ),
            children: [
              FilterDropdown<String>(
                label: tr('جنس'),
                allLabel: tr('ټول جنس'),
                value: _filter.gender,
                options: [
                  (value: 'male', label: tr('نارینه')),
                  (value: 'female', label: tr('ښځینه')),
                ],
                onChanged: (v) => _setFilter(
                  v == null
                      ? _filter.copyWith(clearGender: true)
                      : _filter.copyWith(gender: v),
                ),
              ),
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
                onChanged: (v) => _setFilter(
                  v == null
                      ? _filter.copyWith(clearStatus: true)
                      : _filter.copyWith(status: v),
                ),
              ),
              FilterDropdown<String>(
                label: tr('تحصیل'),
                allLabel: tr('ټول تحصیلونه'),
                icon: Icons.school_rounded,
                value: _filter.qualification,
                options: [
                  for (final x in _qualifications) (value: x, label: x),
                ],
                onChanged: (v) => _setFilter(
                  v == null
                      ? _filter.copyWith(clearQualification: true)
                      : _filter.copyWith(qualification: v),
                ),
              ),
              if (_subjects.isNotEmpty)
                FilterDropdown<int>(
                  label: tr('مضمون ورکوي'),
                  value: _filter.subjectId,
                  options: [
                    for (final sub in _subjects)
                      (value: sub.id, label: sub.name),
                  ],
                  onChanged: (v) => _setFilter(
                    v == null
                        ? _filter.copyWith(clearSubject: true)
                        : _filter.copyWith(subjectId: v),
                  ),
                ),
              FilterDropdown<bool>(
                label: tr('مشري'),
                allLabel: tr('مشر او بې‌مشرۍ'),
                icon: Icons.meeting_room_rounded,
                value: _filter.homeroom,
                options: [
                  (value: true, label: tr('مشر استاد')),
                  (value: false, label: tr('بې‌مشرۍ')),
                ],
                onChanged: (v) => _setFilter(
                  v == null
                      ? _filter.copyWith(clearHomeroom: true)
                      : _filter.copyWith(homeroom: v),
                ),
              ),
              FilterField(
                label: tr('ترتیب'),
                width: 258,
                child: Row(
                  children: [
                    Expanded(
                      child: QuickFilter<String>(
                        label: tr('په نوم'),
                        icon: Icons.sort_rounded,
                        expand: true,
                        maxWidth: 210,
                        value: _filter.sort,
                        options: [
                          (value: 'name', label: tr('په نوم')),
                          (value: 'salary', label: tr('په معاش')),
                          (value: 'hired', label: tr('د دندې پیل')),
                        ],
                        onChanged: (v) =>
                            _setFilter(_filter.copyWith(sort: v ?? 'name')),
                      ),
                    ),
                    IconButton(
                      tooltip: _filter.descending
                          ? tr('له لوړ ښکته')
                          : tr('له ټیټ پورته'),
                      onPressed: () => _setFilter(
                        _filter.copyWith(descending: !_filter.descending),
                      ),
                      icon: Icon(
                        _filter.descending
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Expanded(
            child: DataTableView<TeacherRow>(
              loading: _loading,
              rows: _page.items,
              onRowTap: widget.onOpenTeacher == null
                  ? null
                  : (r) => widget.onOpenTeacher!(r.teacher.id),
              emptyIcon: Icons.person_rounded,
              emptyTitle: _filter.query.isEmpty && _filter.activeCount == 0
                  ? tr('لا هېڅ استاد نه دی ثبت شوی')
                  : tr('هېڅ پایله ونه موندل شوه'),
              emptyHint: _filter.query.isEmpty && _filter.activeCount == 0
                  ? tr('د «نوی استاد» تڼۍ ووهئ.')
                  : tr('د لټون کلمه بدله کړئ یا فلټرونه لرې کړئ.'),
              columns: [
                TableColumn(
                  title: tr('نمبر'),
                  width: 84,
                  cell: (context, r) => Text(
                    locale.num(r.teacher.employeeNo),
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12.5, color: context.palette.muted),
                    ),
                  ),
                ),
                TableColumn(
                  title: s.fullName,
                  flex: 3,
                  cell: (context, r) => Row(
                    children: [
                      AvatarCell(
                        name: r.teacher.fullName,
                        photoPath: r.teacher.photoPath,
                        color: AppColors.modTeachers,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              r.teacher.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: context.palette.ink,
                              ),
                            ),
                            if (r.teacher.specialization != null)
                              Text(
                                r.teacher.specialization!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.palette.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                TableColumn(
                  title: tr('د ټولګي مشري'),
                  flex: 2,
                  cell: (context, r) => Text(
                    r.homeroomOf.isEmpty ? '—' : r.homeroomOf,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.palette.inkSoft,
                    ),
                  ),
                ),
                TableColumn(
                  title: s.phone,
                  flex: 2,
                  cell: (context, r) => Text(
                    r.teacher.phone == null
                        ? '—'
                        : locale.serial(r.teacher.phone!),
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
                    ),
                  ),
                ),
                TableColumn(
                  title: tr('حالت'),
                  width: 96,
                  cell: (context, r) => StatusChip(
                    label: teacherStatusLabel(r.teacher.status),
                    color: teacherStatusColor(r.teacher.status),
                  ),
                ),
                TableColumn(
                  title: '',
                  width: 128,
                  cell: (context, r) => _RowActions(
                    onOpen: widget.onOpenTeacher == null
                        ? null
                        : () => widget.onOpenTeacher!(r.teacher.id),
                    onEdit: _canEdit ? () => _editTeacher(r.teacher) : null,
                    onDelete: _canDelete ? () => _deleteTeacher(r) : null,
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

// ═══════════════════════════════════════════════════════════
//  د کرښې تڼۍ
// ═══════════════════════════════════════════════════════════

/// **درې تڼۍ چې یوازې د موږک تر لاندې ښکاري.**
///
/// که تل ښکاره وې، د ۵۰ کرښو جدول به ۱۵۰ تڼۍ لرلې — او د ړنګولو
/// تڼۍ به د سکرول پر مهال په تصادف کې کېښودل شوه.
class _RowActions extends StatefulWidget {
  final VoidCallback? onOpen;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _RowActions({this.onOpen, this.onEdit, this.onDelete});

  @override
  State<_RowActions> createState() => _RowActionsState();
}

class _RowActionsState extends State<_RowActions> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedOpacity(
        duration: AppMotion.fast,
        opacity: _hover ? 1 : 0.35,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (widget.onOpen != null)
              _MiniButton(
                icon: Icons.person_search_rounded,
                tooltip: tr('پروفایل'),
                color: AppColors.modTeachers,
                onTap: widget.onOpen!,
              ),
            if (widget.onEdit != null)
              _MiniButton(
                icon: Icons.edit_rounded,
                tooltip: s.edit,
                color: AppColors.primary,
                onTap: widget.onEdit!,
              ),
            if (widget.onDelete != null)
              _MiniButton(
                icon: Icons.delete_outline_rounded,
                tooltip: s.delete,
                color: AppColors.danger,
                onTap: widget.onDelete!,
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _MiniButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onTap,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.all(5),
        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        icon: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  د فلټرونو تخته
// ═══════════════════════════════════════════════════════════

class FilterChipMenu extends StatelessWidget {
  final String label;
  final Map<String, String> options;
  final String? value;
  final ValueChanged<String?> onChanged;

  const FilterChipMenu({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final active = value != null;

    return PopupMenuButton<String?>(
      tooltip: '',
      onSelected: onChanged,
      itemBuilder: (_) => [
        PopupMenuItem<String?>(value: null, child: Text(label)),
        const PopupMenuDivider(),
        for (final e in options.entries)
          PopupMenuItem<String?>(value: e.key, child: Text(e.value)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: active ? AppColors.primary.withValues(alpha: 0.09) : p.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: active ? AppColors.primary.withValues(alpha: 0.4) : p.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              active ? (options[value] ?? label) : label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? AppColors.primary : p.inkSoft,
              ),
            ),
            const SizedBox(width: 5),
            Icon(
              Icons.expand_more_rounded,
              size: 16,
              color: active ? AppColors.primary : p.muted,
            ),
          ],
        ),
      ),
    );
  }
}
