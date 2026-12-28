import 'package:flutter/material.dart';

import '../../core/widgets/date_field.dart';
import '../../core/utils/clock.dart';
import '../../core/data/afghanistan.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/calendars.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/repositories/student_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// «د اجازت نامې جوړول» — فردي یا ډله‌ییز.
///
/// **ولې دلته هم هماغه فلټرونه دي؟** ځکه چې د اجازې غوښتونکي یوه
/// ډله وي چې یو ګډ خاصیت لري: «د پکتیا شاګردان»، «د درجه ثالثه
/// لیلیه». که فلټر نه وای، مدیر به يې له اته سوو نومونو څخه یو یو
/// ټاکل — او دا هغه کار دی چې هېڅوک يې نه کوي.
class LeaveCreatePage extends StatefulWidget {
  final StudentRepository students;
  final AcademicRepository academic;
  final LeaveRepository leave;
  final Session session;
  final VoidCallback onDone;

  /// د ازموینې لپاره — چې «نن» ثابته وي.
  final DateTime Function() clock;

  const LeaveCreatePage({
    super.key,
    required this.students,
    required this.academic,
    required this.leave,
    required this.session,
    required this.onDone,
    this.clock = appNow,
  });

  @override
  State<LeaveCreatePage> createState() => _LeaveCreatePageState();
}

class _LeaveCreatePageState extends State<LeaveCreatePage> {
  StudentFilter _filter = const StudentFilter();
  List<StudentRow> _rows = const [];
  List<Grade> _grades = const [];
  final Set<int> _selected = {};
  bool _loading = true;
  bool _saving = false;
  bool _madrasa = false;

  String _reasonType = 'family';
  final _reason = TextEditingController();
  final _search = TextEditingController();
  bool _open = false;
  late DateTime _from = widget.clock();
  late DateTime _to = widget.clock();

  /// **مدیر خپله جوړوي، نو خپله يې تصویبوي.** که «په تمه» پاتې وای،
  /// هغه به يې په بله پاڼه کې بیا منلو ته اړ و — یو بې‌ګټې دوهم ګام.
  bool _autoApprove = true;

  bool get _canApprove => widget.session.permissions.can('leave', Perm.edit);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final page = await widget.students.list(filter: _filter, limit: 500);
    final grades = await widget.academic.grades();
    final madrasa = await widget.academic.isMadrasa();
    if (!mounted) return;
    setState(() {
      _rows = page.items;
      _grades = grades;
      _madrasa = madrasa;
      _loading = false;
    });
  }

  void _setFilter(StudentFilter f) {
    setState(() => _filter = f);
    _load();
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await pickDate(
      context,
      initial: isFrom ? _from : _to,
      title: isFrom ? tr('رخصت له کومې ورځې؟') : tr('رخصت تر کومې ورځې؟'),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
        // د پای نېټه له پیل څخه مخکې کېدی نه شي — که وه، اجازه به
        // صفر ورځې لرلې او د حاضرۍ سمون به هېڅ نه کاوه.
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked.isBefore(_from) ? _from : picked;
      }
    });
  }

  Future<void> _save() async {
    if (_selected.isEmpty) return;
    setState(() => _saving = true);

    final n = await widget.leave.requestBulk(
      studentIds: _selected.toList(),
      reasonType: _reasonType,
      reasonText: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      fromDate: _from,
      toDate: _to,
      requestedByUserId: widget.session.userId,
      byUserName: widget.session.username,
      autoApprove: _autoApprove && _canApprove,
      now: widget.clock(),
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 460,
        backgroundColor: AppColors.success,
        content: Text(
          tr('د {0} کسانو اجازه {1}.', [
            S.of(context).locale.num(n),
            _autoApprove && _canApprove
                ? tr('جوړه او تصویب شوه')
                : tr('ثبت شوه'),
          ]),
        ),
      ),
    );
    widget.onDone();
  }

  int get _advanced =>
      [_filter.province, _filter.district, _filter.residency].nonNulls.length;

  Widget _filterBar(S s) => FilterBar(
    searchController: _search,
    onSearchChanged: (v) => _setFilter(_filter.copyWith(query: v)),
    searchHint: tr('نوم، د پلار نوم، آی‌ډي یا تلیفون…'),
    primary: [
      if (_grades.isNotEmpty)
        QuickFilter<int>(
          label: _madrasa ? tr('ټولې درجې') : tr('ټول ټولګي'),
          icon: Icons.class_rounded,
          value: _filter.gradeId,
          options: [for (final g in _grades) (value: g.id, label: g.name)],
          onChanged: (v) => _setFilter(
            v == null
                ? _filter.copyWith(clearGrade: true)
                : _filter.copyWith(gradeId: v),
          ),
        ),
    ],
    activeCount: _advanced,
    open: _open,
    onToggle: () => setState(() => _open = !_open),
  );

  Widget _filterSheet(S s) => FilterSheet(
    open: _open,
    activeCount: _advanced,
    onClear: () => _setFilter(
      StudentFilter(query: _filter.query, gradeId: _filter.gradeId),
    ),
    children: [
      FilterDropdown<String>(
        label: s.province,
        allLabel: tr('ټول ولایتونه'),
        icon: Icons.map_rounded,
        value: _filter.province,
        options: [
          for (final x in provinceNames) (value: x, label: placeName(x)),
        ],
        onChanged: (v) => _setFilter(
          v == null
              ? _filter.copyWith(clearProvince: true)
              : _filter.copyWith(province: v, clearDistrict: true),
        ),
      ),
      FilterDropdown<String>(
        label: s.district,
        allLabel: _filter.province == null
            ? tr('لومړی ولایت وټاکئ')
            : tr('ټولې ولسوالۍ'),
        icon: Icons.place_rounded,
        enabled: _filter.province != null,
        value: _filter.district,
        options: [
          for (final x in districtsOf(_filter.province))
            (value: x, label: placeName(x)),
        ],
        onChanged: (v) => _setFilter(
          v == null
              ? _filter.copyWith(clearDistrict: true)
              : _filter.copyWith(district: v),
        ),
      ),
      FilterDropdown<String>(
        label: tr('سکونت'),
        allLabel: tr('ورځني او لیلیه'),
        icon: Icons.night_shelter_rounded,
        value: _filter.residency,
        options: [
          (value: 'day', label: s.dayScholar),
          (value: 'boarding', label: s.boarder),
        ],
        onChanged: (v) => _setFilter(
          v == null
              ? _filter.copyWith(clearResidency: true)
              : _filter.copyWith(residency: v),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = s.locale;
    final p = context.palette;
    final days = _to.difference(_from).inDays + 1;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── کیڼ: د شاګردانو ټاکنه ─────────────────────────
        Expanded(
          flex: 3,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_filterBar(s), _filterSheet(s)],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                child: Row(
                  children: [
                    Checkbox(
                      value:
                          _rows.isNotEmpty && _selected.length == _rows.length,
                      tristate: true,
                      onChanged: (v) => setState(() {
                        if (_selected.length == _rows.length) {
                          _selected.clear();
                        } else {
                          _selected
                            ..clear()
                            ..addAll(_rows.map((r) => r.student.id));
                        }
                      }),
                    ),
                    Text(
                      tr('ټول — {0} کسان', [locale.num(_rows.length)]),
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                    const Spacer(),
                    if (_selected.isNotEmpty)
                      Pill(
                        color: AppColors.modLeave,
                        icon: Icons.check_circle_rounded,
                        text: tr('{0} ټاکل شوي', [
                          locale.num(_selected.length),
                        ]),
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: p.line),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _rows.isEmpty
                    ? EmptyState(
                        icon: Icons.person_search_rounded,
                        text: tr('د دې فلټر سره هېڅ شاګرد ونه موندل شو.'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                        itemCount: _rows.length,
                        itemBuilder: (context, i) {
                          final r = _rows[i];
                          final on = _selected.contains(r.student.id);
                          return _StudentTile(
                            row: r,
                            selected: on,
                            onTap: () => setState(() {
                              if (on) {
                                _selected.remove(r.student.id);
                              } else {
                                _selected.add(r.student.id);
                              }
                            }),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),

        Container(width: 1, color: p.line),

        // ── ښي: د اجازې تفصیل ────────────────────────────
        SizedBox(
          width: 360,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                s.newLeave,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _selected.length <= 1
                    ? tr('یو کس ټاکل شوی — فردي اجازه.')
                    : tr('{0} کسان ټاکل شوي — ډله‌ییزه اجازه.', [
                        locale.num(_selected.length),
                      ]),
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
              const SizedBox(height: 18),

              DropdownButtonFormField<String>(
                initialValue: _reasonType,
                isDense: true,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: tr('د اجازې ډول'),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'sick', child: Text(tr('ناروغي'))),
                  DropdownMenuItem(
                    value: 'family',
                    child: Text(tr('کورنۍ چاره')),
                  ),
                  DropdownMenuItem(value: 'travel', child: Text(tr('سفر'))),
                  DropdownMenuItem(value: 'official', child: Text(tr('رسمي'))),
                  DropdownMenuItem(value: 'other', child: Text(tr('بل'))),
                ],
                onChanged: (v) => setState(() => _reasonType = v ?? 'other'),
              ),
              const SizedBox(height: 14),

              TextField(
                controller: _reason,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: tr('تفصیل (اختیاري)'),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: _DateButton(
                      label: tr('له'),
                      date: _from,
                      onTap: () => _pickDate(true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DateButton(
                      label: tr('تر'),
                      date: _to,
                      onTap: () => _pickDate(false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Pill(
                  color: AppColors.modLeave,
                  icon: Icons.event_rounded,
                  text: locale.days(days),
                ),
              ),
              const SizedBox(height: 16),

              if (_canApprove)
                CheckboxListTile(
                  value: _autoApprove,
                  onChanged: (v) => setState(() => _autoApprove = v ?? false),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    tr('سمدستي تصویب کړه'),
                    style: const TextStyle(fontSize: 13),
                  ),
                  subtitle: Text(
                    tr('د هغو ورځو غیرحاضري «رخصت» ته اوړي.'),
                    style: TextStyle(fontSize: 11, color: p.faint),
                  ),
                ),

              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _selected.isEmpty || _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded, size: 17),
                label: Text(
                  _selected.isEmpty
                      ? tr('شاګردان وټاکئ')
                      : tr('د {0} کسانو اجازه جوړه کړه', [
                          locale.num(_selected.length),
                        ]),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.modLeave,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: widget.onDone, child: Text(s.cancel)),
            ],
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════

class _StudentTile extends StatelessWidget {
  final StudentRow row;
  final bool selected;
  final VoidCallback onTap;

  const _StudentTile({
    required this.row,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = S.of(context).locale;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.modLeave.withValues(alpha: 0.09)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: selected
                ? AppColors.modLeave.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: selected,
              onChanged: (_) => onTap(),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    row.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    tr('ولد {0}  ·  {1}', [
                      row.student.fatherName,
                      row.className,
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: p.muted),
                  ),
                ],
              ),
            ),
            if (row.student.residency == 'boarding')
              const Padding(
                padding: EdgeInsetsDirectional.only(end: 8),
                child: Icon(
                  Icons.night_shelter_rounded,
                  size: 15,
                  color: AppColors.modHostel,
                ),
              ),
            Text(
              locale.num(row.student.admissionNo),
              style: AppTheme.tabular(
                TextStyle(fontSize: 11.5, color: p.faint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateButton extends StatelessWidget {
  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const _DateButton({
    required this.label,
    required this.date,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: p.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: TextStyle(fontSize: 10.5, color: p.faint)),
            const SizedBox(height: 2),
            Text(
              context.cal.short(date),
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
