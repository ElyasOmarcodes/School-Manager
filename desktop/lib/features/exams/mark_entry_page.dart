import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/csv.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/exam_repository.dart';
import '../../data/repositories/report_repository.dart' show ReportTable;
import '../auth/auth_service.dart';
import '../subjects/subjects_page.dart' show subjectTitle;
import 'exam_filters.dart';

/// **د نمرو د ثبت پاڼه — یو مضمون، یو ټولګی، یو لیست.**
///
/// **د پخوانۍ پاڼې ستونزه:** استاد باید لومړی ازموینه غوره کړي، بیا
/// مضمون، بیا بخش، بیا یو ټب بدل کړي — څلور پرېکړې مخکې له دې چې
/// یوه نمره ولیکي. دلته دوه بس دي: ټولګی او مضمون. پاتې يې پخپله
/// راځي.
class MarkEntryPage extends StatefulWidget {
  final Exam exam;
  final ExamRepository exams;
  final AcademicRepository academic;
  final Session session;
  final VoidCallback onBack;
  final void Function(String csv, String name)? onExport;
  final Future<void> Function(ReportTable)? onPrint;

  const MarkEntryPage({
    super.key,
    required this.exam,
    required this.exams,
    required this.academic,
    required this.session,
    required this.onBack,
    this.onExport,
    this.onPrint,
  });

  @override
  State<MarkEntryPage> createState() => _MarkEntryPageState();
}

class _MarkEntryPageState extends State<MarkEntryPage> {
  List<Grade> _grades = const [];
  List<Subject> _subjects = const [];
  List<ExamSubjectRow> _examSubjects = const [];
  List<MarkEntry> _rows = const [];
  ExamSubject? _current;
  bool _madrasa = false;
  bool _loading = true;
  bool _saving = false;

  ResultFilter _filter = const ResultFilter();

  /// د هر شاګرد لیکل شوې نمره — تر ثبت مخکې دلته ساتل کېږي.
  final Map<int, TextEditingController> _controllers = {};
  final Map<int, bool> _absent = {};
  final Map<int, FocusNode> _focus = {};

  /// هغه حالت چې په ډیټابیس کې دی — چې پوه شو څه بدل شوي دي.
  final Map<int, (String, bool)> _stored = {};

  (String, bool) _typed(int id) =>
      (Numerals.toLatin(_controllers[id]!.text.trim()), _absent[id] ?? false);

  List<int> get _changed => [
    for (final r in _rows)
      if (_typed(r.student.id) != _stored[r.student.id]) r.student.id,
  ];

  bool get _dirty => _changed.isNotEmpty;

  /// **لټون یوازې ښودل راټولوي.** پخوا يې لیست له سره راوړ — او هغه
  /// نمرې چې استاد لیکلې وې خو لا يې نه وې ثبت کړې، ورکې شوې.
  List<MarkEntry> get _visible {
    final q = Numerals.toLatin(_filter.query.trim()).toLowerCase();
    if (q.isEmpty) return _rows;
    return [
      for (final r in _rows)
        if ('${r.student.firstName} ${r.student.lastName ?? ''} '
                '${r.student.fatherName} ${r.student.admissionNo}'
            .toLowerCase()
            .contains(q))
          r,
    ];
  }

  /// د نمرې ناسم متن — تر بشپړې نمرې پورته، منفي، یا نه‌شمېره.
  int? _firstBad() {
    final full = _current?.fullMark ?? 100;
    for (final r in _rows) {
      final (text, absent) = _typed(r.student.id);
      if (absent || text.isEmpty) continue;
      final v = double.tryParse(text);
      if (v == null || v < 0 || v > full) return r.student.id;
    }
    return null;
  }

  /// **له پاڼې یا مضمونه مخکې له وتلو پخپله ثبتېږي.** استاد به دېرش
  /// نمرې ولیکلې، بل مضمون به يې وټاکه — او ټولې به ورکې وې.
  /// `false` = یوه نمره ناسمه ده؛ مه ځه.
  Future<bool> _flush() async {
    if (!_dirty) return true;
    return _save();
  }

  Future<void> _leave() async {
    if (await _flush() && mounted) widget.onBack();
  }

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _boot() async {
    final grades = await widget.academic.grades();
    final madrasa = await widget.academic.isMadrasa();
    final examSubjects = await widget.exams.subjectsOf(widget.exam.id);

    if (!mounted) return;
    // **لومړی ټولګی او لومړی مضمون پخپله ټاکل کېږي.** یوه تشه پاڼه
    // چې «څه وټاکه» وايي، یو بې‌ګټې ګام دی — استاد تل له لومړي
    // ټولګي پیل کوي.
    final firstGrade = examSubjects.isEmpty
        ? grades.firstOrNull?.id
        : examSubjects.first.examSubject.gradeId;

    setState(() {
      _grades = grades;
      _madrasa = madrasa;
      _examSubjects = examSubjects;
      _filter = ResultFilter(gradeId: firstGrade);
    });
    await _loadSubjects();
  }

  /// د ټاکل شوي ټولګي هغه مضامین چې **په دې ازموینه کې دي**.
  ///
  /// نه ټول مضامین — که ټول ښودل کېدل، استاد به یو داسې مضمون ټاکه
  /// چې ازموینه يې نه لري او نمره به يې هېڅ ځای ته نه تله.
  Future<void> _loadSubjects() async {
    final gradeId = _filter.gradeId;
    if (gradeId == null) return;

    final ids = _examSubjects
        .where((e) => e.examSubject.gradeId == gradeId)
        .map((e) => e.examSubject.subjectId)
        .toSet();
    final all = await widget.academic.subjects(gradeId: gradeId);
    final mine = all.where((s) => ids.contains(s.id)).toList();

    if (!mounted) return;
    setState(() {
      _subjects = mine;
      _filter = _filter.copyWith(
        subjectId: mine.any((s) => s.id == _filter.subjectId)
            ? _filter.subjectId
            : mine.firstOrNull?.id,
      );
    });
    await _load();
  }

  Future<void> _load() async {
    final gradeId = _filter.gradeId;
    final subjectId = _filter.subjectId;
    if (gradeId == null || subjectId == null) {
      setState(() {
        _rows = const [];
        _current = null;
        _loading = false;
      });
      return;
    }

    setState(() => _loading = true);
    final es = await widget.exams.examSubjectFor(
      examId: widget.exam.id,
      gradeId: gradeId,
      subjectId: subjectId,
    );
    final rows = await widget.exams.markSheetForGrade(
      examId: widget.exam.id,
      gradeId: gradeId,
      subjectId: subjectId,
    );

    if (!mounted) return;
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    _controllers.clear();
    _focus.clear();
    _absent.clear();
    _stored.clear();

    for (final r in rows) {
      _controllers[r.student.id] = TextEditingController(
        text: r.obtained == null
            ? ''
            : (r.obtained! == r.obtained!.roundToDouble()
                  ? r.obtained!.round().toString()
                  : r.obtained!.toString()),
      );
      _focus[r.student.id] = FocusNode();
      _absent[r.student.id] = r.isAbsent;
      _stored[r.student.id] = _typed(r.student.id);
    }

    setState(() {
      _current = es;
      _rows = rows;
      _loading = false;
    });
  }

  Future<bool> _save() async {
    final es = _current;
    if (es == null) return true;
    final locale = S.of(context).locale;

    final bad = _firstBad();
    if (bad != null) {
      showToast(
        context,
        'یوه نمره سمه نه ده — باید له ۰ تر ${locale.num(es.fullMark)} وي.',
        color: AppColors.danger,
      );
      // که د لټون له امله پټه وي، لومړی يې ښکاره کړه.
      setState(() => _filter = _filter.copyWith(query: ''));
      _focus[bad]?.requestFocus();
      return false;
    }
    setState(() => _saving = true);

    // یوازې بدل شوې کرښې ثبتېږي — تشه خانه نمره پاکوي.
    final payload = <int, ({double? obtained, bool isAbsent})>{};
    for (final id in _changed) {
      final (text, absent) = _typed(id);
      payload[id] = (
        obtained: absent || text.isEmpty ? null : double.tryParse(text),
        isAbsent: absent,
      );
    }

    final n = await widget.exams.saveMarks(
      examSubjectId: es.id,
      byStudent: payload,
      byUserId: widget.session.userId,
    );

    if (!mounted) return false;
    setState(() => _saving = false);
    showToast(context, '${locale.num(n)} نمرې ثبت شوې.');
    await _load();
    return true;
  }

  Subject? get _subject =>
      _subjects.where((s) => s.id == _filter.subjectId).firstOrNull;

  /// **د نمرو پاڼه.** چاپ يې دوه کارونه کوي: ډکه = د دفتر ریکارډ؛ تشه =
  /// هغه پاڼه چې استاد يې ټولګي ته وړي او په قلم يې ډکوي.
  ReportTable _table() {
    final grade = _grades.where((g) => g.id == _filter.gradeId).firstOrNull;
    return ReportTable(
      title: 'د نمرو پاڼه — ${widget.exam.name}',
      subtitle: [
        ?grade?.name,
        if (_subject case final Subject x) subjectTitle(x),
        '${_rows.length} شاګردان',
      ].join(' · '),
      columns: const [
        'د حاضرۍ نمبر',
        'د داخلې نمبر',
        'نوم',
        'د پلار نوم',
        'نمره',
      ],
      rows: [
        for (final r in _rows)
          [
            r.rollNo?.toString() ?? '',
            r.student.admissionNo,
            [
              r.student.firstName,
              if (r.student.lastName?.isNotEmpty ?? false) r.student.lastName!,
            ].join(' '),
            r.student.fatherName,
            _absent[r.student.id] == true
                ? 'غیرحاضر'
                : _controllers[r.student.id]!.text,
          ],
      ],
    );
  }

  void _exportCsv() {
    final locale = S.of(context).locale;
    final subject = _subject;
    final t = _table();
    final csv = Csv.build(columns: t.columns, rows: t.rows);
    widget.onExport?.call(
      csv,
      '${widget.exam.name}-${subject?.name ?? ''}.csv',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 420,
        content: Text('${locale.num(_rows.length)} کرښې اکسپورټ شوې.'),
      ),
    );
  }

  /// Enter → راتلونکې خانه. استاد لاس له کیبورډه نه اخلي.
  void _nextField(int index) {
    final rows = _visible;
    if (index + 1 >= rows.length) return;
    _focus[rows[index + 1].student.id]?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = s.locale;
    final p = context.palette;
    final full = _current?.fullMark ?? 100;

    final written = _rows
        .where(
          (r) =>
              (_absent[r.student.id] ?? false) ||
              _controllers[r.student.id]!.text.trim().isNotEmpty,
        )
        .length;

    return Column(
      children: [
        // ── سرلیک ─────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 24, 14),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'بېرته',
                onPressed: _leave,
                icon: const Icon(Icons.arrow_back_rounded, size: 19),
              ),
              const SizedBox(width: 4),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.exam.name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    '${s.enterMarks}  ·  بشپړه نمره ${locale.num(full)}',
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ],
              ),
              const Spacer(),
              Pill(
                color: written == _rows.length && _rows.isNotEmpty
                    ? AppColors.success
                    : AppColors.warning,
                icon: Icons.edit_note_rounded,
                text:
                    '${locale.num(written)} له ${locale.num(_rows.length)} لیکل شوې',
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _saving || !_dirty ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_rounded, size: 17),
                label: Text(s.save),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.modExams,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                ),
              ),
            ],
          ),
        ),

        ExamFilterBar(
          grades: _grades,
          subjects: _subjects,
          filter: _filter,
          madrasa: _madrasa,
          countLabel: '${locale.num(_rows.length)} شاګردان',
          trailing: [
            ExportButton(
              onCsv: _rows.isEmpty ? null : _exportCsv,
              onPrint: _rows.isEmpty || widget.onPrint == null
                  ? null
                  : () => widget.onPrint!(_table()),
            ),
          ],
          onChanged: (f) async {
            final gradeChanged = f.gradeId != _filter.gradeId;
            final subjectChanged = f.subjectId != _filter.subjectId;
            if ((gradeChanged || subjectChanged) && !await _flush()) return;
            if (!mounted) return;
            setState(() => _filter = f);
            if (gradeChanged) {
              await _loadSubjects();
            } else if (subjectChanged) {
              await _load();
            }
          },
        ),

        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _current == null
              ? EmptyState(
                  icon: Icons.assignment_rounded,
                  text: 'دې ټولګي ته په دې ازموینه کې مضمون نه دی ټاکل شوی.',
                  hint: 'له «${s.examSettings}» څخه يې زیات کړئ.',
                )
              : _visible.isEmpty
              ? const EmptyState(
                  icon: Icons.groups_rounded,
                  text: 'هېڅ شاګرد ونه موندل شو.',
                )
              : Column(
                  children: [
                    _HeaderRow(),
                    Divider(height: 1, color: p.line),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                        itemCount: _visible.length,
                        itemBuilder: (context, i) => _MarkRow(
                          index: i,
                          entry: _visible[i],
                          fullMark: full,
                          controller: _controllers[_visible[i].student.id]!,
                          focus: _focus[_visible[i].student.id]!,
                          absent: _absent[_visible[i].student.id] ?? false,
                          onAbsent: (v) => setState(
                            () => _absent[_visible[i].student.id] = v,
                          ),
                          onSubmit: () => _nextField(i),
                          onChanged: () => setState(() {}),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _HeaderRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: p.faint,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      child: Row(
        children: [
          SizedBox(width: 44, child: Text('#', style: style)),
          Expanded(flex: 4, child: Text('نوم', style: style)),
          Expanded(flex: 2, child: Text('بخش · د داخلې نمبر', style: style)),
          SizedBox(width: 140, child: Text('نمره', style: style)),
          SizedBox(width: 110, child: Text('غیرحاضر', style: style)),
        ],
      ),
    );
  }
}

class _MarkRow extends StatelessWidget {
  final int index;
  final MarkEntry entry;
  final int fullMark;
  final TextEditingController controller;
  final FocusNode focus;
  final bool absent;
  final ValueChanged<bool> onAbsent;
  final VoidCallback onSubmit;
  final VoidCallback onChanged;

  const _MarkRow({
    required this.index,
    required this.entry,
    required this.fullMark,
    required this.controller,
    required this.focus,
    required this.absent,
    required this.onAbsent,
    required this.onSubmit,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = S.of(context).locale;

    final raw = double.tryParse(Numerals.toLatin(controller.text.trim()));
    // **د بشپړې نمرې تر پورته خبرداری همدلته ښکاري**، نه یوازې د
    // ثبت پر مهال. یو استاد چې «۹۵۰» ولیکي باید سمدستي وویني.
    final over = raw != null && raw > fullMark;
    final percent = raw == null || fullMark == 0 ? null : raw / fullMark * 100;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              locale.num(entry.rollNo ?? index + 1),
              style: AppTheme.tabular(
                TextStyle(fontSize: 11.5, color: p.faint),
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  [
                    entry.student.firstName,
                    if (entry.student.lastName?.isNotEmpty ?? false)
                      entry.student.lastName,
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
                  'ولد ${entry.student.fatherName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: p.faint),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              [
                if (entry.className != null) entry.className!,
                locale.num(entry.student.admissionNo),
              ].join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabular(
                TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ),
          ),
          SizedBox(
            width: 140,
            child: TextField(
              controller: controller,
              focusNode: focus,
              enabled: !absent,
              textAlign: TextAlign.center,
              onChanged: (_) => onChanged(),
              onSubmitted: (_) => onSubmit(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9۰-۹.]')),
              ],
              decoration: InputDecoration(
                isDense: true,
                hintText: absent ? '—' : locale.num(fullMark),
                errorText: over ? 'له ${locale.num(fullMark)} ډېره' : null,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
              ),
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: over
                      ? AppColors.danger
                      : (percent == null ? p.ink : markColor(percent)),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 110,
            child: Row(
              children: [
                Checkbox(
                  value: absent,
                  onChanged: (v) => onAbsent(v ?? false),
                  visualDensity: VisualDensity.compact,
                ),
                if (percent != null && !absent)
                  AnimatedOpacity(
                    duration: AppMotion.fast,
                    opacity: 1,
                    child: Text(
                      '${locale.num(percent.round())}٪',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: markColor(percent),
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
}
