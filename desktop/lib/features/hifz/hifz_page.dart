import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/hifz_repository.dart';
import '../../data/repositories/student_repository.dart';
import '../../data/repositories/teacher_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

Color hifzGradeColor(HifzGrade g) => switch (g) {
  HifzGrade.excellent => AppColors.success,
  HifzGrade.good => AppColors.info,
  HifzGrade.fair => AppColors.warning,
  HifzGrade.weak => AppColors.modClasses,
  HifzGrade.missed => AppColors.danger,
};

/// «۳» که بشپړ وي، «۳.۵» که نیم.
String pageNo(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// **د حفظ ورځنی دفتر.**
///
/// د استاد هر سهار یوه پاڼه: هر شاګرد یوه کرښه، درې خانې (سبق، سبقي،
/// منزل). تشه خانه = پاتې کار. یو کېکاږل، دوه شمېرې، ثبت.
class HifzPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  const HifzPage({super.key, required this.db, required this.session});

  @override
  State<HifzPage> createState() => _HifzPageState();
}

class _HifzPageState extends State<HifzPage> with LiveReload<HifzPage> {
  late final _repo = HifzRepository(widget.db);
  final _search = TextEditingController();
  DateTime _day = appNow();
  int? _teacher;
  bool _onlyLeft = false;
  List<HifzBoardRow>? _rows;
  List<Teacher> _teachers = const [];
  int? _open;

  bool get _canEdit => widget.session.can('hifz', Perm.create);

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.hifzProfiles,
      widget.db.hifzRecords,
      widget.db.students,
    ], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await _repo.board(
      _day,
      teacherId: _teacher,
      query: _search.text,
    );
    final t = await TeacherRepository(widget.db).activeTeachers();
    if (mounted) {
      setState(() {
        _rows = rows;
        _teachers = t;
      });
    }
  }

  Future<void> _record(HifzBoardRow row, HifzKind kind) async {
    if (!_canEdit) return;
    await showDialog<void>(
      context: context,
      builder: (_) => HifzRecordDialog(
        repo: _repo,
        row: row,
        kind: kind,
        day: _day,
        session: widget.session,
      ),
    );
  }

  Future<void> _addStudents() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EnrollDialog(
        db: widget.db,
        repo: _repo,
        teachers: _teachers,
        session: widget.session,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (_open != null) {
      return HifzStudentView(
        db: widget.db,
        studentId: _open!,
        teachers: _teachers,
        session: widget.session,
        onBack: () => setState(() => _open = null),
      );
    }

    final l = S.of(context).locale;
    final p = context.palette;
    final cal = context.cal;
    final today = appNow();
    final isToday =
        _day.year == today.year &&
        _day.month == today.month &&
        _day.day == today.day;
    final done = rows.where((r) => r.today.containsKey(HifzKind.sabaq)).length;
    final missed = rows
        .where((r) => r.today.values.any((x) => x.grade == 'missed'))
        .length;
    final finished = rows.where((r) => r.doneParas.length == 30).length;
    final shown = _onlyLeft ? rows.where((r) => !r.complete).toList() : rows;

    if (rows.isEmpty && _search.text.isEmpty && _teacher == null) {
      return Center(
        child: EmptyState(
          icon: Icons.auto_stories_rounded,
          text: tr('د حفظ هېڅ شاګرد نشته'),
          hint: tr('هغه شاګردان وټاکئ چې قرآن کریم یادوي — یو ځل بس دی.'),
          action: _canEdit
              ? FilledButton.icon(
                  onPressed: _addStudents,
                  icon: const Icon(Icons.group_add_rounded, size: 18),
                  label: Text(tr('شاګردان زیات کړئ')),
                )
              : null,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _dayButton(Icons.chevron_left_rounded, tr('مخکینۍ ورځ'), () {
                _day = DateTime(_day.year, _day.month, _day.day - 1);
                _load();
              }),
              const SizedBox(width: 6),
              SizedBox(
                width: 250,
                child: PickerBox(
                  icon: Icons.calendar_today_rounded,
                  text: '${isToday ? tr('نن — ') : ''}${cal.full(_day)}',
                  hint: '',
                  onTap: () async {
                    final d = await pickDate(
                      context,
                      initial: _day,
                      last: today,
                    );
                    if (d != null) {
                      _day = d;
                      await _load();
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),
              _dayButton(
                Icons.chevron_right_rounded,
                tr('راتلونکې ورځ'),
                isToday
                    ? null
                    : () {
                        _day = DateTime(_day.year, _day.month, _day.day + 1);
                        _load();
                      },
              ),
              const Spacer(),
              if (_canEdit)
                FilledButton.icon(
                  onPressed: _addStudents,
                  icon: const Icon(Icons.group_add_rounded, size: 18),
                  label: Text(tr('شاګردان زیات کړئ')),
                ),
            ],
          ),
          const SizedBox(height: 14),
          StatRow(
            children: [
              StatTile(
                icon: Icons.groups_rounded,
                color: AppColors.modHifz,
                value: l.num(rows.length),
                label: tr('د حفظ شاګردان'),
              ),
              StatTile(
                icon: Icons.menu_book_rounded,
                color: AppColors.success,
                value: '${l.num(done)} / ${l.num(rows.length)}',
                label: tr('سبق ثبت شوی'),
              ),
              StatTile(
                icon: Icons.pending_actions_rounded,
                color: AppColors.warning,
                value: l.num(rows.where((r) => !r.complete).length),
                label: tr('لا نیمګړي'),
                note: _onlyLeft ? tr('یوازې همدا ښکاري') : null,
                selected: _onlyLeft,
                onTap: () => setState(() => _onlyLeft = !_onlyLeft),
              ),
              StatTile(
                icon: Icons.sentiment_dissatisfied_rounded,
                color: AppColors.danger,
                value: l.num(missed),
                label: tr('سبق يې نه دی ویلی'),
              ),
              StatTile(
                icon: Icons.workspace_premium_rounded,
                color: AppColors.accent,
                value: l.num(finished),
                label: tr('بشپړ حافظان'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: tr('د شاګرد نوم…'),
            primary: [
              QuickFilter<int>(
                label: tr('ټول استادان'),
                icon: Icons.person_rounded,
                value: _teacher,
                options: [
                  for (final t in _teachers) (value: t.id, label: t.fullName),
                ],
                onChanged: (v) {
                  _teacher = v;
                  _load();
                },
              ),
            ],
            countLabel: tr('{0} شاګردان', [l.num(shown.length)]),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<HifzBoardRow>(
              rows: shown,
              onRowTap: (r) => setState(() => _open = r.studentId),
              emptyIcon: Icons.task_alt_rounded,
              emptyTitle: _onlyLeft
                  ? tr('د ټولو ثبت بشپړ دی')
                  : tr('هېڅوک ونه موندل شو'),
              columns: [
                TableColumn(
                  title: tr('شاګرد'),
                  flex: 3,
                  cell: (_, r) => PersonCell(
                    name: r.name,
                    photoPath: r.photoPath,
                    color: AppColors.modHifz,
                    detail: r.className ?? tr('ولد {0}', [r.fatherName]),
                  ),
                ),
                TableColumn(
                  title: tr('پارې'),
                  flex: 2,
                  cell: (_, r) => Row(
                    children: [
                      SizedBox(
                        width: 62,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: r.doneParas.length / 30,
                            minHeight: 7,
                            backgroundColor: p.surfaceAlt,
                            valueColor: const AlwaysStoppedAnimation(
                              AppColors.modHifz,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${l.num(r.doneParas.length)}/${l.num(30)}',
                        style: TextStyle(fontSize: 12, color: p.inkSoft),
                      ),
                    ],
                  ),
                ),
                for (final k in HifzKind.values)
                  TableColumn(
                    title: k.label,
                    flex: 3,
                    cell: (_, r) => _KindCell(
                      kind: k,
                      record: r.today[k],
                      onTap: _canEdit ? () => _record(r, k) : null,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayButton(IconData i, String tip, VoidCallback? onTap) =>
      IconButton(tooltip: tip, onPressed: onTap, icon: Icon(i, size: 20));
}

/// یوه خانه: ثبت شوې (درجه + مخونه) یا تشه («+ ثبت»).
class _KindCell extends StatelessWidget {
  final HifzKind kind;
  final HifzRecord? record;
  final VoidCallback? onTap;
  const _KindCell({required this.kind, required this.record, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final r = record;
    if (r == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            side: BorderSide(color: p.line),
            foregroundColor: p.muted,
          ),
          icon: const Icon(Icons.add_rounded, size: 15),
          label: Text(trAs('سبق', 'ثبت'), style: const TextStyle(fontSize: 12)),
        ),
      );
    }
    final g = HifzGrade.of(r.grade);
    final c = hifzGradeColor(g);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsetsDirectional.only(end: 8),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: TwoLine(
          g.label +
              (r.mistakes > 0 ? tr(' · {0} غلطي', [l.num(r.mistakes)]) : ''),
          hifzSpan(r, l),
          color: c,
        ),
      ),
    );
  }
}

/// «پاره ۳۰ · مخ ۴–۶».
String hifzSpan(HifzRecord r, AppLocale l) {
  final from = r.fromPage, to = r.toPage;
  final pages = from == null
      ? ''
      : tr(' · مخ {0}{1}', [
          l.num(pageNo(from)),
          to == null || to == from ? '' : '–${l.num(pageNo(to))}',
        ]);
  return tr('پاره {0}{1}', [l.num(r.para), pages]);
}

/// **د یوې برخې ثبت.** ډګرونه د پرون له پایه تیار ډک راځي؛ زیاتره
/// وخت استاد یوازې درجه ټاکي او Enter وهي.
class HifzRecordDialog extends StatefulWidget {
  final HifzRepository repo;
  final HifzBoardRow row;
  final HifzKind kind;
  final DateTime day;
  final Session session;
  const HifzRecordDialog({
    super.key,
    required this.repo,
    required this.row,
    required this.kind,
    required this.day,
    required this.session,
  });

  @override
  State<HifzRecordDialog> createState() => _HifzRecordDialogState();
}

class _HifzRecordDialogState extends State<HifzRecordDialog> {
  late int _para;
  late final TextEditingController _from;
  late final TextEditingController _to;
  late final TextEditingController _mistakes;
  late final TextEditingController _note;
  late HifzGrade _grade;
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.row.today[widget.kind];
    final next = widget.row.nextStart;
    final last = widget.row.lastSabaq;
    final target = widget.row.profile.targetPages;

    double? from, to;
    if (r != null) {
      _para = r.para;
      from = r.fromPage;
      to = r.toPage;
    } else {
      switch (widget.kind) {
        case HifzKind.sabaq:
          _para = next.para;
          from = next.page;
          to = (next.page + target - 1).clamp(next.page, pagesPerPara + 0.0);
        case HifzKind.sabqi:
          // د روانې پارې هغه څه چې لا یاد شوي.
          _para = last?.para ?? next.para;
          from = 1;
          to = last?.toPage ?? 1;
        case HifzKind.manzil:
          // بشپړه شوې پاره — یوه پاره د ورځې.
          final done = widget.row.doneParas.toList()..sort();
          _para = done.isEmpty ? next.para : done[widget.day.day % done.length];
          from = 1;
          to = pagesPerPara + 0.0;
      }
    }
    String t(double? v) => v == null ? '' : Numerals.local(pageNo(v));
    _from = TextEditingController(text: t(from));
    _to = TextEditingController(text: t(to));
    _mistakes = TextEditingController(
      text: Numerals.local('${r?.mistakes ?? 0}'),
    );
    _note = TextEditingController(text: r?.note ?? '');
    _grade = r == null ? HifzGrade.good : HifzGrade.of(r.grade);
  }

  @override
  void dispose() {
    for (final c in [_from, _to, _mistakes, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final from = parseNum(_from.text), to = parseNum(_to.text);
    if (_grade != HifzGrade.missed) {
      if (from == null || to == null) {
        return setState(() => _error = tr('له کوم مخ تر کوم مخ؟'));
      }
      if (from < 1 || to > pagesPerPara || to < from) {
        return setState(
          () => _error = tr('مخونه باید له ۱ تر ۲۰ وي، او پای له پیله وروسته.'),
        );
      }
    }
    await widget.repo.save(
      studentId: widget.row.studentId,
      date: widget.day,
      kind: widget.kind,
      para: _para,
      fromPage: from,
      toPage: to,
      mistakes: parseInt(_mistakes.text) ?? 0,
      grade: _grade,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      teacherId: widget.row.profile.teacherId,
      by: widget.session.actor,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final existing = widget.row.today[widget.kind];
    final missed = _grade == HifzGrade.missed;
    return AppDialog(
      icon: Icons.menu_book_rounded,
      color: AppColors.modHifz,
      title: '${widget.kind.label} — ${widget.row.name}',
      hint: widget.kind.hint,
      width: 540,
      error: _error,
      onSave: _save,
      extraActions: [
        if (existing != null)
          TextButton.icon(
            onPressed: () async {
              await widget.repo.removeRecord(existing.id);
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 16,
              color: AppColors.danger,
            ),
            label: Text(
              tr('ړنګول'),
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('څنګه يې ووایه؟'),
            child: ChipChoice<HifzGrade>(
              value: _grade,
              onChanged: (g) => setState(() => _grade = g),
              options: [
                for (final g in HifzGrade.values)
                  (
                    value: g,
                    label: g.label,
                    color: hifzGradeColor(g),
                    icon: null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Opacity(
            opacity: missed ? 0.45 : 1,
            child: FieldRow(
              children: [
                LabeledField(
                  label: tr('پاره'),
                  child: DropdownButtonFormField<int>(
                    initialValue: _para,
                    isExpanded: true,
                    items: [
                      for (var i = 1; i <= 30; i++)
                        DropdownMenuItem(value: i, child: Text(l.num(i))),
                    ],
                    onChanged: (v) => setState(() => _para = v ?? _para),
                  ),
                ),
                LabeledField(
                  label: tr('له مخ'),
                  child: TextBox(controller: _from, number: true),
                ),
                LabeledField(
                  label: tr('تر مخ'),
                  child: TextBox(controller: _to, number: true),
                ),
                LabeledField(
                  label: tr('غلطۍ'),
                  child: TextBox(controller: _mistakes, number: true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('یادونه (اختیاري)'),
            child: TextBox(
              controller: _note,
              hint: tr('لکه: په مد کې پاملرنه پکار ده'),
            ),
          ),
        ],
      ),
    );
  }
}

/// د حفظ برخې ته د شاګردانو داخلول — د ټولګي له مخې، څو یو ځای.
class _EnrollDialog extends StatefulWidget {
  final AppDatabase db;
  final HifzRepository repo;
  final List<Teacher> teachers;
  final Session session;
  const _EnrollDialog({
    required this.db,
    required this.repo,
    required this.teachers,
    required this.session,
  });

  @override
  State<_EnrollDialog> createState() => _EnrollDialogState();
}

class _EnrollDialogState extends State<_EnrollDialog> {
  final _q = TextEditingController();
  final _target = TextEditingController(text: tr('۱'));
  List<SectionOption> _sections = const [];
  List<StudentRow> _rows = const [];
  Set<int> _already = const {};
  final Set<int> _picked = {};
  int? _section;
  int? _teacher;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _sections = await AcademicRepository(widget.db).sections();
    _already = {
      for (final h in await widget.db.select(widget.db.hifzProfiles).get())
        h.studentId,
    };
    await _find();
  }

  Future<void> _find() async {
    final page = await StudentRepository(widget.db).list(
      filter: StudentFilter(query: _q.text, sectionId: _section),
      limit: 200,
    );
    if (mounted) {
      setState(
        () => _rows = [
          for (final r in page.items)
            if (!_already.contains(r.student.id)) r,
        ],
      );
    }
  }

  @override
  void dispose() {
    _q.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.repo.enroll(
      _picked.toList(),
      teacherId: _teacher,
      targetPages: parseNum(_target.text) ?? 1,
      by: widget.session.actor,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    return AppDialog(
      icon: Icons.group_add_rounded,
      color: AppColors.modHifz,
      title: tr('د حفظ برخې ته شاګردان'),
      hint: tr('هغه وټاکئ چې قرآن کریم یادوي.'),
      width: 620,
      saveLabel: _picked.isEmpty
          ? tr('زیاتول')
          : tr('{0} شاګردان زیات کړه', [l.num(_picked.length)]),
      onSave: _picked.isEmpty ? null : _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldRow(
            flex: const [3, 2],
            children: [
              TextField(
                controller: _q,
                onChanged: (_) => _find(),
                decoration: InputDecoration(
                  hintText: tr('نوم یا نمبر…'),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                ),
              ),
              QuickFilter<int>(
                label: tr('ټول ټولګي'),
                expand: true,
                maxWidth: 230,
                value: _section,
                options: [
                  for (final s in _sections)
                    (value: s.sectionId, label: s.label),
                ],
                onChanged: (v) {
                  _section = v;
                  _find();
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 230,
            decoration: BoxDecoration(
              border: Border.all(color: p.line),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
            child: _rows.isEmpty
                ? Center(
                    child: Text(
                      tr('هېڅ شاګرد نشته.'),
                      style: TextStyle(color: p.muted),
                    ),
                  )
                : ListView(
                    children: [
                      for (final r in _rows)
                        CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _picked.contains(r.student.id),
                          onChanged: (v) => setState(
                            () => v == true
                                ? _picked.add(r.student.id)
                                : _picked.remove(r.student.id),
                          ),
                          title: Text(
                            '${r.student.firstName} ${r.student.lastName ?? ''}',
                            style: TextStyle(fontSize: 13, color: p.ink),
                          ),
                          subtitle: Text(
                            tr('ولد {0} · {1}', [
                              r.student.fatherName,
                              r.className,
                            ]),
                            style: TextStyle(fontSize: 11.5, color: p.muted),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          FieldRow(
            children: [
              LabeledField(
                label: tr('د حفظ استاد'),
                child: DropdownButtonFormField<int>(
                  initialValue: _teacher,
                  isExpanded: true,
                  hint: Text(tr('وروسته يې ټاکم')),
                  items: [
                    for (final t in widget.teachers)
                      DropdownMenuItem(
                        value: t.id,
                        child: Text(
                          t.fullName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _teacher = v),
                ),
              ),
              LabeledField(
                label: tr('د ورځې سبق (مخونه)'),
                help: tr('د نوي سبق پای پرې پخپله ډکېږي.'),
                child: TextBox(controller: _target, number: true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// **د یوه حافظ پاڼه** — د دېرشو پارو نقشه او تاریخچه.
class HifzStudentView extends StatefulWidget {
  final AppDatabase db;
  final int studentId;
  final List<Teacher> teachers;
  final Session session;
  final VoidCallback onBack;
  const HifzStudentView({
    super.key,
    required this.db,
    required this.studentId,
    required this.teachers,
    required this.session,
    required this.onBack,
  });

  @override
  State<HifzStudentView> createState() => _HifzStudentViewState();
}

class _HifzStudentViewState extends State<HifzStudentView>
    with LiveReload<HifzStudentView> {
  late final _repo = HifzRepository(widget.db);
  StudentProfile? _student;
  HifzProfile? _profile;
  HifzProgress _progress = const HifzProgress();
  List<HifzRecord> _history = const [];

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.hifzProfiles,
      widget.db.hifzRecords,
    ], _load);
  }

  Future<void> _load() async {
    final range = periodRange(periodOf(appNow()))!;
    final s = await StudentRepository(widget.db).profile(widget.studentId);
    final pr = await _repo.profile(widget.studentId);
    final g = await _repo.progress(widget.studentId, monthStart: range.from);
    final h = await _repo.history(widget.studentId);
    if (!mounted) return;
    setState(() {
      _student = s;
      _profile = pr;
      _progress = g;
      _history = h;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final cal = context.cal;
    final st = _student?.student;
    final pr = _profile;
    if (st == null) return const Center(child: CircularProgressIndicator());
    final canEdit = widget.session.can('hifz', Perm.edit);
    final name = '${st.firstName} ${st.lastName ?? ''}'.trim();
    final teacher = widget.teachers
        .where((t) => t.id == pr?.teacherId)
        .firstOrNull;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: tr('شاته'),
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
              const SizedBox(width: 6),
              AvatarCell(
                name: name,
                photoPath: st.photoPath,
                color: AppColors.modHifz,
                size: 46,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      tr('ولد {0}{1}{2}', [
                        st.fatherName,
                        teacher == null
                            ? ''
                            : tr(' · استاد: {0}', [teacher.fullName]),
                        pr == null
                            ? ''
                            : tr(' · هره ورځ {0} مخ', [
                                l.num(pageNo(pr.targetPages)),
                              ]),
                      ]),
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              if (canEdit && pr != null) ...[
                OutlinedButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _ProfileDialog(
                      repo: _repo,
                      profile: pr,
                      teachers: widget.teachers,
                    ),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: Text(tr('استاد او موخه')),
                ),
                const SizedBox(width: 8),
                RowMenu(
                  items: [
                    (
                      key: 'remove',
                      label: tr('له حفظ څخه وتل'),
                      icon: Icons.logout_rounded,
                      danger: true,
                    ),
                  ],
                  onSelected: (_) async {
                    final ok = await confirmDialog(
                      context,
                      title: tr('{0} له حفظ څخه وباسئ؟', [name]),
                      detail: tr(
                        'په ورځني دفتر کې به نور نه ښکاري. تېر ثبتونه يې پاتې کېږي.',
                      ),
                      yes: tr('هو، ویې باسه'),
                    );
                    if (!ok) return;
                    await _repo.removeFromHifz(
                      widget.studentId,
                      by: widget.session.actor,
                    );
                    widget.onBack();
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          StatRow(
            children: [
              StatTile(
                icon: Icons.auto_stories_rounded,
                color: AppColors.modHifz,
                value: tr('{0} پارې', [l.num(_progress.done.length)]),
                label: tr('{0}٪ د قرآن کریم', [
                  l.num(_progress.percent.round()),
                ]),
              ),
              StatTile(
                icon: Icons.calendar_month_rounded,
                color: AppColors.info,
                value: tr('{0} مخونه', [
                  l.num(pageNo(_progress.pagesThisMonth)),
                ]),
                label: tr('دا میاشت'),
              ),
              StatTile(
                icon: Icons.star_rounded,
                color: AppColors.accent,
                value: _progress.recordedDays == 0
                    ? '—'
                    : '${l.num(_progress.averageScore.toStringAsFixed(1))} / ${l.num(5)}',
                label: tr('منځنۍ درجه'),
              ),
              StatTile(
                icon: Icons.event_busy_rounded,
                color: AppColors.danger,
                value: l.num(_progress.missedDays),
                label: tr('ورځې چې سبق يې نه دی ویلی'),
              ),
            ],
          ),
          if (pr?.completedOn != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.radius),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.workspace_premium_rounded,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr(
                        'ماشاءالله! په {0} يې د قرآن کریم حفظ بشپړ کړ. د «اسناد» له پاڼې ورته د حفظ سند جوړ کړئ.',
                        [cal.long(pr!.completedOn!)],
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Panel(
            icon: Icons.grid_view_rounded,
            color: AppColors.modHifz,
            title: tr('د دېرشو پارو نقشه'),
            subtitle: canEdit
                ? tr('پر پارې کېکاږئ چې بشپړه يا نا‌بشپړه يې کړئ')
                : null,
            child: Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (var i = 1; i <= 30; i++)
                  () {
                    final done = _progress.done.contains(i);
                    final current =
                        !done &&
                        _history
                                .where((h) => h.kind == 'sabaq')
                                .firstOrNull
                                ?.para ==
                            i;
                    return InkWell(
                      onTap: !canEdit || pr == null
                          ? null
                          : () => _repo.togglePara(widget.studentId, i),
                      borderRadius: BorderRadius.circular(11),
                      child: AnimatedContainer(
                        duration: AppMotion.fast,
                        width: 66,
                        height: 54,
                        decoration: BoxDecoration(
                          color: done
                              ? AppColors.modHifz
                              : current
                              ? AppColors.accent.withValues(alpha: 0.15)
                              : p.surfaceAlt,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: current ? AppColors.accent : p.line,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              l.num(i),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: done ? Colors.white : p.inkSoft,
                              ),
                            ),
                            Text(
                              done
                                  ? tr('یاده')
                                  : current
                                  ? tr('روانه')
                                  : tr('پاتې'),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: done ? Colors.white : p.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }(),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            icon: Icons.history_rounded,
            color: AppColors.modHifz,
            title: tr('وروستي ثبتونه'),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: _history.isEmpty
                ? EmptyState(
                    icon: Icons.history_rounded,
                    text: tr('لا هېڅ نه دي ثبت شوي'),
                  )
                : Column(
                    children: [
                      for (final r in _history.take(40))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 170,
                                child: Text(
                                  cal.full(r.date),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.muted,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 70,
                                child: Text(
                                  HifzKind.of(r.kind).label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  '${hifzSpan(r, l)}'
                                  '${r.mistakes > 0 ? tr(' · {0} غلطي', [l.num(r.mistakes)]) : ''}'
                                  '${r.note == null ? '' : ' · ${r.note}'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.inkSoft,
                                  ),
                                ),
                              ),
                              StatusChip(
                                label: HifzGrade.of(r.grade).label,
                                color: hifzGradeColor(HifzGrade.of(r.grade)),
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

class _ProfileDialog extends StatefulWidget {
  final HifzRepository repo;
  final HifzProfile profile;
  final List<Teacher> teachers;
  const _ProfileDialog({
    required this.repo,
    required this.profile,
    required this.teachers,
  });

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late int? _teacher =
      widget.teachers.any((t) => t.id == widget.profile.teacherId)
      ? widget.profile.teacherId
      : null;
  late final _target = TextEditingController(
    text: Numerals.local(pageNo(widget.profile.targetPages)),
  );
  late final _note = TextEditingController(text: widget.profile.note ?? '');

  @override
  void dispose() {
    _target.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: Icons.flag_rounded,
    color: AppColors.modHifz,
    title: tr('استاد او ورځنۍ موخه'),
    onSave: () async {
      await widget.repo.updateProfile(
        widget.profile.studentId,
        teacherId: _teacher,
        targetPages: parseNum(_target.text) ?? 1,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      );
      if (context.mounted) Navigator.of(context).pop();
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          children: [
            LabeledField(
              label: tr('د حفظ استاد'),
              child: DropdownButtonFormField<int?>(
                initialValue: _teacher,
                isExpanded: true,
                items: [
                  DropdownMenuItem(child: Text(tr('نه دی ټاکل شوی'))),
                  for (final t in widget.teachers)
                    DropdownMenuItem(
                      value: t.id,
                      child: Text(t.fullName, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _teacher = v),
              ),
            ),
            LabeledField(
              label: tr('د ورځې سبق (مخونه)'),
              child: TextBox(controller: _target, number: true),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: tr('یادونه'),
          child: TextBox(controller: _note, lines: 2),
        ),
      ],
    ),
  );
}
