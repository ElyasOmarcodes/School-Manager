import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/text_search.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/exam_repository.dart';
import '../../data/repositories/report_repository.dart' show ReportTable;
import '../../data/repositories/user_repository.dart' show Perm;
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import 'exam_board_view.dart';
import 'exam_filters.dart';
import 'exam_form.dart';
import 'exam_marks_view.dart';
import '../../core/l10n/tr.dart';

/// **ازموینې — یوه لار، څلور ګامه:**
///
/// ```
/// ازموینې  ›  څلورنیم‌میاشتنۍ  ›  لسم — الف  ›  ریاضي  (← د شاګردانو نمرې)
/// ```
///
/// کارن تل پورته ویني چې چېرته دی، او پر هر ګام کېکاږلی شي چې بېرته
/// ولاړ شي. په هره کچه دوه پوښتنې دي: «کار» (نمرې ولیکه) او «پایلې».
class ExamsPage extends StatefulWidget {
  final ExamRepository exams;
  final AcademicRepository academic;
  final Session session;

  /// سمدلاسه د نوې ازموینې کړکۍ پرانیزه.
  final bool startWithNew;

  /// د پایلو پاڼه: «کومې ازموینې؟» ← جدول.
  final bool results;
  final void Function(String csv, String name)? onExport;
  final Future<void> Function(ReportTable)? onPrint;
  final VoidCallback? onScheme;
  final ValueChanged<int>? onOpenStudent;

  const ExamsPage({
    super.key,
    required this.exams,
    required this.academic,
    required this.session,
    this.startWithNew = false,
    this.results = false,
    this.onExport,
    this.onPrint,
    this.onScheme,
    this.onOpenStudent,
  });

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> with LiveReload<ExamsPage> {
  ExamScheme _scheme = ExamScheme.standard;
  List<AcademicYear> _years = const [];
  int? _yearId;
  List<ExamRow> _rows = const [];
  bool _madrasa = false;
  bool _loading = true;

  // ── موږ چېرته یو ──
  late bool _hub = widget.results;
  Set<int> _hubIds = {};
  int? _examId;
  int? _sectionId;
  int? _subjectId;
  ExamBoard _board = const ExamBoard();
  bool _showResults = false;
  String _outcome = 'all';

  final _marks = GlobalKey<ExamMarksViewState>();

  bool get _canEdit => widget.session.permissions.can('exams', Perm.edit);
  bool get _canCreate => widget.session.permissions.can('exams', Perm.create);

  @override
  void initState() {
    super.initState();
    final db = widget.exams.db;
    watchTables(db, [
      db.exams,
      db.examSubjects,
      db.marks,
      db.enrollments,
      db.students,
      db.schools,
      db.subjects,
      db.sections,
    ], _load);
    _load().then((_) {
      if (!mounted) return;
      if (widget.startWithNew && _canCreate) _form();
      if (_hub) setState(() => _hubIds = _defaultIds());
    });
  }

  Future<void> _load() async {
    final db = widget.exams.db;
    final years = await db.select(db.academicYears).get();
    years.sort((a, b) => b.startsOn.compareTo(a.startsOn));
    final year =
        _yearId ??
        years.where((y) => y.isCurrent).firstOrNull?.id ??
        years.firstOrNull?.id;
    final rows = await widget.exams.list(academicYearId: year);
    final scheme = await widget.exams.scheme();
    final madrasa = await widget.academic.isMadrasa();
    final board = _examId == null
        ? const ExamBoard()
        : await widget.exams.board([_examId!]);
    if (!mounted) return;
    setState(() {
      _years = years;
      _yearId = year;
      _rows = rows;
      _scheme = scheme;
      _madrasa = madrasa;
      _board = board;
      _loading = false;
      // ازموینه ړنګه شوه (بله کړکۍ، بل کمپیوټر).
      if (_examId != null && !rows.any((r) => r.exam.id == _examId)) {
        _examId = _sectionId = _subjectId = null;
      }
      _hubIds.removeWhere((id) => !rows.any((r) => r.exam.id == id));
    });
  }

  /// هغه ازموینې چې د کال په نمره کې شمېرل کېږي — په خپل ترتیب.
  List<ExamRow> get _counted => [
    for (final r in _rows)
      if (r.exam.weightPercent > 0) r,
  ]..sort((a, b) => a.exam.startsOn.compareTo(b.exam.startsOn));

  /// تلواله: هغه رسمي ازموینې چې نمرې لري. که هېڅ نه وي، وروستۍ هره یوه.
  Set<int> _defaultIds() {
    final official = [
      for (final r in _counted)
        if (r.markedCount > 0) r.exam.id,
    ];
    if (official.isNotEmpty) return official.toSet();
    final any = _rows.where((r) => r.markedCount > 0).firstOrNull;
    return {?any?.exam.id ?? _rows.firstOrNull?.exam.id};
  }

  ExamRow? get _exam => _rows.where((r) => r.exam.id == _examId).firstOrNull;
  List<ExamClass> get _classes => _board.classes;
  ExamClass? get _class =>
      _classes.where((c) => c.sectionId == _sectionId).firstOrNull;

  ExamBoard get _classBoard => ExamBoard(
    exams: _board.exams,
    scheme: _board.scheme,
    all: [
      for (final r in _board.all)
        if (r.sectionId == _sectionId) r,
    ],
  );

  /// هر حرکت: لومړی نه‌ثبت شوې نمرې ثبت، بیا ځو.
  Future<void> _move(VoidCallback go) async {
    final m = _marks.currentState;
    if (m != null && !await m.flush()) return;
    if (!mounted) return;
    setState(go);
  }

  Future<void> _openExam(int id, {bool results = false}) async {
    final board = await widget.exams.board([id]);
    if (!mounted) return;
    setState(() {
      _hub = false;
      _examId = id;
      _sectionId = _subjectId = null;
      _board = board;
      _showResults = results;
      _outcome = 'all';
    });
  }

  void _home() => _move(() {
    _hub = false;
    _examId = _sectionId = _subjectId = null;
  });

  void _back() {
    if (_subjectId != null) {
      _move(() => _subjectId = null);
    } else if (_sectionId != null) {
      _move(() {
        _sectionId = null;
        _showResults = false;
        _outcome = 'all';
      });
    } else {
      _home();
    }
  }

  void _openClass(int id) => _move(() {
    _sectionId = id;
    _subjectId = null;
    _showResults = false;
    _outcome = 'all';
  });

  void _openSubject(int id) => _move(() => _subjectId = id);

  void _openResults(Set<int> ids) => _move(() {
    _hub = true;
    _hubIds = ids;
  });

  Future<void> _form({Exam? existing, String? kind}) async {
    final id = await showDialog<int>(
      context: context,
      builder: (_) => ExamFormDialog(
        exams: widget.exams,
        academic: widget.academic,
        existing: existing,
        kind: kind,
      ),
    );
    if (id == null || !mounted) return;
    await _load();
    if (existing == null) await _openExam(id);
  }

  Future<void> _publish(Exam e) async {
    if (!e.isPublished) {
      final ok = await confirmDialog(
        context,
        title: tr('پایلې والدینو ته خپرې شي؟'),
        detail: tr(
          'د «{0}» نمرې به د والدینو په موبایل اپ کې ښکاره شي. هر وخت يې بېرته پټولی شئ.',
          [e.name],
        ),
        yes: tr('خپرې يې کړه'),
        danger: false,
        icon: Icons.public_rounded,
      );
      if (!ok) return;
    }
    await widget.exams.publish(e.id, published: !e.isPublished);
    if (!mounted) return;
    showToast(
      context,
      e.isPublished
          ? tr('پایلې له والدینو پټې شوې.')
          : tr('پایلې والدینو ته خپرې شوې.'),
    );
  }

  Future<void> _delete(Exam e) async {
    final ok = await confirmDialog(
      context,
      title: tr('«{0}» ړنګه شي؟', [e.name]),
      detail: tr('یوازې هغه ازموینه ړنګېږي چې لا هېڅ نمره نه وي پکې لیکل شوې.'),
      yes: tr('ړنګه يې کړه'),
      icon: Icons.delete_outline_rounded,
    );
    if (!ok) return;
    final err = await widget.exams.remove(e.id);
    if (!mounted) return;
    if (err != null) {
      showToast(context, err, color: AppColors.danger);
    } else if (_examId == e.id) {
      _home();
    }
  }

  Widget _menu(Exam e) => RowMenu(
    items: [
      (key: 'edit', label: tr('سمون'), icon: Icons.edit_rounded, danger: false),
      (
        key: 'publish',
        label: e.isPublished
            ? tr('له والدینو پټې کړه')
            : tr('والدینو ته خپرې کړه'),
        icon: e.isPublished
            ? Icons.visibility_off_rounded
            : Icons.public_rounded,
        danger: false,
      ),
      (
        key: 'delete',
        label: tr('ړنګه کړه'),
        icon: Icons.delete_outline_rounded,
        danger: true,
      ),
    ],
    onSelected: (k) => switch (k) {
      'edit' => _form(existing: e),
      'publish' => _publish(e),
      _ => _delete(e),
    },
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final body = _hub
        ? _results()
        : _exam == null
        ? _homeBody()
        : _subjectId != null && _class != null
        ? _subjectBody()
        : _class != null
        ? _classBody()
        : _examBody();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // د «پایلې» له مینو راغلی ← پورتنی سرلیک بس دی.
        if (_exam != null || (_hub && !widget.results)) _crumbs(),
        Expanded(child: body),
      ],
    );
  }

  // ═════════════════════════════════════════════════════════
  //  لار — «ازموینې › کلنۍ › لسم — الف › ریاضي»
  // ═════════════════════════════════════════════════════════

  Widget _crumbs() {
    final p = context.palette;
    final e = _exam?.exam;
    final cls = _class;
    final subjects = cls == null ? null : _classBoard.classSubjects;
    final sub = subjects?.where((s) => s.subjectId == _subjectId).firstOrNull;
    Widget sep() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Icon(Icons.chevron_right_rounded, size: 17, color: p.faint),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 9, 24, 9),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                IconButton(
                  tooltip: tr('یو ګام بېرته'),
                  onPressed: _back,
                  icon: const Icon(Icons.arrow_back_rounded, size: 19),
                ),
                const SizedBox(width: 4),
                _Crumb(label: tr('ازموینې'), onTap: _home),
                sep(),
                if (_hub)
                  _Crumb(label: tr('پایلې'))
                else ...[
                  Flexible(
                    child: _Crumb(
                      label: e!.name,
                      onTap: cls == null
                          ? null
                          : () => _move(() {
                              _sectionId = _subjectId = null;
                              _showResults = false;
                              _outcome = 'all';
                            }),
                    ),
                  ),
                  if (cls != null) ...[
                    sep(),
                    _Crumb(
                      label: cls.name,
                      onTap: sub == null
                          ? null
                          : () => _move(() => _subjectId = null),
                      siblings: [
                        for (final c in _classes)
                          (value: c.sectionId, label: c.name),
                      ],
                      current: cls.sectionId,
                      onPick: (id) => _move(() {
                        _sectionId = id;
                        // هماغه مضمون که په نوي ټولګي کې هم وي.
                        if (!_classBoard.classSubjects.any(
                          (s) => s.subjectId == _subjectId,
                        )) {
                          _subjectId = null;
                        }
                      }),
                    ),
                  ],
                  if (sub != null) ...[
                    sep(),
                    _Crumb(
                      label: sub.name,
                      siblings: [
                        for (final s in subjects!)
                          (value: s.subjectId, label: s.name),
                      ],
                      current: sub.subjectId,
                      onPick: _openSubject,
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (e != null && !_hub) ...[
            if (e.isPublished) ...[
              Pill(
                color: AppColors.success,
                icon: Icons.public_rounded,
                text: tr('خپره شوې'),
              ),
              const SizedBox(width: 8),
            ],
            if (_canEdit) _menu(e),
          ],
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════
  //  ۱. کوره پاڼه
  // ═════════════════════════════════════════════════════════

  Widget _homeBody() {
    final p = context.palette;
    final year = _years.where((y) => y.id == _yearId).firstOrNull;
    // هر رسمي ډول یو ځای لري؛ که دوه وي (بیا ازموینه)، نور لاندې راځي.
    final slots = {
      for (final k in _scheme.counted)
        k.key: _counted.where((r) => r.exam.examType == k.key).firstOrNull,
    };
    final shown = {for (final r in slots.values) ?r?.exam.id};
    final others = [
      for (final r in _rows)
        if (!shown.contains(r.exam.id)) r,
    ];
    final current = year?.isCurrent ?? true;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
      children: [
        Row(
          children: [
            if (_years.length > 1)
              QuickFilter<int>(
                label: tr('درسي کال'),
                icon: Icons.calendar_month_rounded,
                value: _yearId,
                clearable: false,
                options: [
                  for (final y in _years)
                    (
                      value: y.id,
                      label: tr('کال {0}', [S.of(context).locale.num(y.label)]),
                    ),
                ],
                onChanged: (v) {
                  _yearId = v;
                  _load();
                },
              )
            else
              Text(
                year == null
                    ? tr('لا درسي کال نشته')
                    : tr('درسي کال {0}', [
                        S.of(context).locale.num(year.label),
                      ]),
                style: TextStyle(fontSize: 13, color: p.muted),
              ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _rows.isEmpty
                  ? null
                  : () => _openResults(_defaultIds()),
              icon: const Icon(Icons.leaderboard_rounded, size: 17),
              label: Text(tr('پایلې')),
            ),
            if (_canCreate && current) ...[
              const SizedBox(width: 9),
              FilledButton.icon(
                onPressed: () => _form(),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text(tr('نوې ازموینه')),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.modExams,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        if (_scheme.counted.isNotEmpty)
          _YearPath(
            scheme: _scheme,
            slots: slots,
            canCreate: _canCreate && current,
            onOpen: (r) => _openExam(r.exam.id),
            onCreate: (k) => _form(kind: k.key),
            onTotal: () =>
                _openResults({for (final r in slots.values) ?r?.exam.id}),
            onScheme: widget.onScheme,
            menu: _canEdit ? _menu : null,
          ),
        const SizedBox(height: 24),
        Text(
          tr('نورې ازموینې'),
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          tr(
            'میاشتنۍ، کوچنۍ او هره بله ازموینه چې ستاسو اداره يې غواړي — د کال په نمره کې نه شمېرل کېږي.',
          ),
          style: TextStyle(fontSize: 12.5, color: p.muted),
        ),
        const SizedBox(height: 12),
        if (others.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 22),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: p.line),
            ),
            child: Text(
              tr('لا نشته. له «نوې ازموینه» يې جوړه کړئ.'),
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
          )
        else
          for (final r in others)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ExamCard(
                row: r,
                kind: _scheme.kindOf(r.exam.examType),
                onOpen: () => _openExam(r.exam.id),
                onResults: () => _openExam(r.exam.id, results: true),
                menu: _canEdit ? _menu(r.exam) : null,
              ),
            ),
      ],
    );
  }

  // ═════════════════════════════════════════════════════════
  //  ۲. یوه ازموینه ← ټولګي
  // ═════════════════════════════════════════════════════════

  Widget _tabs(String work, IconData icon) => SegmentedChoice<bool>(
    value: _showResults,
    color: AppColors.modExams,
    options: [
      (value: false, label: work, icon: icon),
      (
        value: true,
        label: tr('د شاګردانو پایلې'),
        icon: Icons.leaderboard_rounded,
      ),
    ],
    onChanged: (v) => setState(() {
      _showResults = v;
      _outcome = 'all';
    }),
  );

  /// پر «ناکام ۵» کېکاږنه ← د پایلو جدول، هماغه پنځه کسان.
  void _drill(String outcome) => setState(() {
    _outcome = outcome;
    _showResults = true;
  });

  Widget _boardView(List<int> ids, {int? sectionId}) => ExamBoardView(
    key: ValueKey('b-${ids.first}-$sectionId-$_outcome'),
    exams: widget.exams,
    examIds: ids,
    sectionId: sectionId,
    madrasa: _madrasa,
    initialOutcome: _outcome,
    onExport: widget.onExport,
    onPrint: widget.onPrint,
    onOpenStudent: widget.onOpenStudent,
  );

  Widget _examBody() {
    final e = _exam!;
    final l = S.of(context).locale;
    final p = context.palette;
    final full = _board.subjects.firstOrNull?.fullMark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _tabs(_madrasa ? tr('درجې') : tr('ټولګي'), Icons.school_rounded),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  [
                    context.cal.range(e.exam.startsOn, e.exam.endsOn),
                    if (full != null) tr('هر مضمون {0} نمرې', [l.num(full)]),
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
              ),
              SizedBox(
                width: 250,
                child: MarkProgress(
                  marked: _classes.fold(0, (a, c) => a + c.marked),
                  expected: _classes.fold(0, (a, c) => a + c.expected),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _showResults
                ? _boardView([e.exam.id])
                : _ClassGrid(
                    classes: _classes,
                    stats: _board.stats,
                    madrasa: _madrasa,
                    onOpen: _openClass,
                    onDrill: _drill,
                    onEdit: _canEdit ? () => _form(existing: e.exam) : null,
                  ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════
  //  ۳. یو ټولګی ← مضامین
  // ═════════════════════════════════════════════════════════

  Widget _classBody() {
    final c = _class!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _tabs(tr('مضامین'), Icons.menu_book_rounded),
              const Spacer(),
              SizedBox(
                width: 250,
                child: MarkProgress(marked: c.marked, expected: c.expected),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _showResults
                ? _boardView([_examId!], sectionId: _sectionId)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutcomeTiles(stats: c.stats, outcome: '', onPick: _drill),
                      const SizedBox(height: 14),
                      Expanded(
                        child: _SubjectList(
                          subjects: _classBoard.classSubjects,
                          canEdit: _canEdit,
                          onOpen: _openSubject,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════
  //  ۴. یو مضمون ← نمرې
  // ═════════════════════════════════════════════════════════

  Widget _subjectBody() {
    final subs = _classBoard.classSubjects;
    final at = subs.indexWhere((s) => s.subjectId == _subjectId);
    final next = at >= 0 && at + 1 < subs.length ? subs[at + 1] : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: ExamMarksView(
        key: _marks,
        // هر ټولګی/مضمون خپل حالت لري.
        exams: widget.exams,
        exam: _exam!.exam,
        sectionId: _sectionId!,
        subjectId: _subjectId!,
        userId: widget.session.userId,
        canEdit: _canEdit,
        next: next == null
            ? null
            : (label: next.name, go: () => _openSubject(next.subjectId)),
        onExport: widget.onExport,
        onPrint: widget.onPrint,
      ),
    );
  }

  // ═════════════════════════════════════════════════════════
  //  ۵. پایلې — یوه ازموینه، یا څو یوځای
  // ═════════════════════════════════════════════════════════

  Widget _results() {
    final p = context.palette;
    final l = S.of(context).locale;
    if (_rows.isEmpty) {
      return EmptyState(
        icon: Icons.leaderboard_rounded,
        text: tr('لا هېڅ ازموینه نشته.'),
        hint: tr('لومړی ازموینه جوړه کړئ او نمرې ولیکئ.'),
        action: OutlinedButton(
          onPressed: _home,
          child: Text(tr('ازموینې ته ولاړ شه')),
        ),
      );
    }
    final rows = [..._rows]
      ..sort((a, b) => a.exam.startsOn.compareTo(b.exam.startsOn));
    final picked = [
      for (final r in rows)
        if (_hubIds.contains(r.exam.id)) r,
    ];
    final shares = [
      for (final r in picked)
        r.exam.weightPercent > 0
            ? r.exam.weightPercent
            : _scheme.kindOf(r.exam.examType).fullMark,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(AppTheme.radius),
              border: Border.all(color: p.line),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.checklist_rounded,
                  size: 18,
                  color: AppColors.modExams,
                ),
                const SizedBox(width: 9),
                Text(
                  tr('د کومې ازموینې پایله؟'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final r in rows)
                        FilterChip(
                          label: Text(r.exam.name),
                          selected: _hubIds.contains(r.exam.id),
                          selectedColor: AppColors.modExams.withValues(
                            alpha: 0.14,
                          ),
                          checkmarkColor: AppColors.modExams,
                          onSelected: (on) => setState(() {
                            _hubIds = on
                                ? {..._hubIds, r.exam.id}
                                : _hubIds.length == 1
                                // لږ تر لږه یوه — تش جدول معنا نه لري.
                                ? _hubIds
                                : ({..._hubIds}..remove(r.exam.id));
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Tooltip(
                  message: picked.length > 1
                      ? tr('د هرې ازموینې نمرې سره جمع کېږي')
                      : tr('بله ازموینه هم وټاکئ چې نمرې سره جمع شي'),
                  child: Pill(
                    color: AppColors.modExams,
                    icon: Icons.functions_rounded,
                    text: shares.length > 1
                        ? '${shares.map(l.num).join(' + ')} = '
                              '${l.num(shares.fold<int>(0, (a, b) => a + b))}'
                        : tr('یوازې دا ازموینه'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _hubIds.isEmpty
                ? const SizedBox.shrink()
                : _boardView([for (final r in picked) r.exam.id]),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ټوټې
// ═══════════════════════════════════════════════════════════

/// د لارې یو ګام. که سیال ټولګي/مضامین ولري، ▾ يې سمدلاسه بدلوي.
class _Crumb extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final List<({int value, String label})> siblings;
  final int? current;
  final ValueChanged<int>? onPick;

  const _Crumb({
    required this.label,
    this.onTap,
    this.siblings = const [],
    this.current,
    this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final last = onTap == null;
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: last ? 14.5 : 13.5,
        fontWeight: last ? FontWeight.w800 : FontWeight.w500,
        color: last ? p.ink : p.muted,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: text,
            ),
          ),
        ),
        if (siblings.length > 1)
          PopupMenuButton<int>(
            tooltip: tr('بل وټاکه'),
            initialValue: current,
            onSelected: onPick,
            constraints: const BoxConstraints(maxHeight: 420, minWidth: 180),
            itemBuilder: (_) => [
              for (final s in siblings)
                PopupMenuItem(value: s.value, height: 40, child: Text(s.label)),
            ],
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.unfold_more_rounded, size: 16, color: p.muted),
            ),
          ),
      ],
    );
  }
}

/// **د کال نمره په یوه کتنه:** څلورنیم‌میاشتنۍ ۴۰ + کلنۍ ۶۰ = ۱۰۰.
///
/// هر ګام ښیي چې جوړ دی که نه، څومره نمرې لیکل شوې، او بل کار څه دی.
class _YearPath extends StatelessWidget {
  final ExamScheme scheme;
  final Map<String, ExamRow?> slots;
  final bool canCreate;
  final ValueChanged<ExamRow> onOpen;
  final ValueChanged<ExamKind> onCreate;
  final VoidCallback onTotal;
  final VoidCallback? onScheme;
  final Widget Function(Exam)? menu;

  const _YearPath({
    required this.scheme,
    required this.slots,
    required this.canCreate,
    required this.onOpen,
    required this.onCreate,
    required this.onTotal,
    this.onScheme,
    this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final cards = <Widget>[
      for (final k in scheme.counted) _step(context, k, slots[k.key]),
      _total(context),
    ];
    Widget sign(String t) => SizedBox(
      width: 34,
      child: Center(
        child: Text(
          t,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: p.faint,
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              tr('د کال نمره'),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${scheme.counted.map((k) => '${k.name} ${l.num(k.fullMark)}').join(' + ')}'
              ' = ${l.num(scheme.yearTotal)}',
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
            const Spacer(),
            if (onScheme != null)
              TextButton.icon(
                onPressed: onScheme,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: Text(tr('د نمرو طرحه بدله کړه')),
              ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) {
            // کارتونه تر ۲۳۰ تنګ نه شي؛ که ځای نه وي، بلې کرښې ته ځي.
            if (c.maxWidth < cards.length * 250) {
              final w = (c.maxWidth - 14) / 2;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final x in cards)
                    SizedBox(width: w, height: 190, child: x),
                ],
              );
            }
            return SizedBox(
              height: 190,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) sign(i == cards.length - 1 ? '=' : '+'),
                    Expanded(child: cards[i]),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _step(BuildContext context, ExamKind k, ExamRow? r) {
    final p = context.palette;
    final l = S.of(context).locale;
    const c = AppColors.modExams;
    return _TapCard(
      onTap: r != null
          ? () => onOpen(r)
          : canCreate
          ? () => onCreate(k)
          : null,
      dashed: r == null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Badge(
                icon: r == null
                    ? Icons.add_rounded
                    : r.isComplete
                    ? Icons.task_alt_rounded
                    : Icons.assignment_rounded,
                color: r == null
                    ? p.faint
                    : r.isComplete
                    ? AppColors.success
                    : c,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: TwoLine(
                  k.name,
                  r == null
                      ? tr('لا نه ده جوړه شوې')
                      : context.cal.range(r.exam.startsOn, r.exam.endsOn),
                ),
              ),
              if (r != null && menu != null) menu!(r.exam),
            ],
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                l.num(k.fullMark),
                style: TextStyle(
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: r == null ? p.faint : p.ink,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  tr('نمرې'),
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
              ),
              const Spacer(),
              if (r?.exam.isPublished ?? false)
                Pill(
                  color: AppColors.success,
                  icon: Icons.public_rounded,
                  text: tr('خپره شوې'),
                ),
            ],
          ),
          const Spacer(),
          if (r != null)
            MarkProgress(marked: r.markedCount, expected: r.expectedCount)
          else if (canCreate)
            _Go(tr('جوړه يې کړه'), color: c),
        ],
      ),
    );
  }

  Widget _total(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final ready = slots.values.any((r) => (r?.markedCount ?? 0) > 0);
    final all = slots.values.every((r) => r?.isComplete ?? false);
    return _TapCard(
      onTap: ready ? onTotal : null,
      tint: gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _Badge(icon: Icons.emoji_events_rounded, color: gold),
              const SizedBox(width: 11),
              Expanded(
                child: TwoLine(
                  tr('د کال پایله'),
                  all
                      ? tr('ټولې نمرې بشپړې دي')
                      : ready
                      ? tr('تر اوسه — لا نیمګړې ده')
                      : tr('د نمرو له لیکلو وروسته'),
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                l.num(scheme.yearTotal),
                style: TextStyle(
                  fontSize: 30,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: ready ? p.ink : p.faint,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  tr('نمرې'),
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
              ),
            ],
          ),
          const Spacer(),
          ready
              ? _Go(
                  tr('مقام، کامیاب او ناکام وګوره'),
                  color: const Color(0xFFA67C00),
                )
              : Text(
                  tr('اول نمره، کامیاب او ناکام به دلته وي'),
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
        ],
      ),
    );
  }
}

/// «وګوره ←» — په کارت کې هغه کار چې کېکاږنه يې کوي.
class _Go extends StatelessWidget {
  final String label;
  final Color color;
  const _Go(this.label, {required this.color});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
      const SizedBox(width: 5),
      Icon(Icons.arrow_forward_rounded, size: 15, color: color),
    ],
  );
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _Badge({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(icon, size: 19, color: color),
  );
}

/// کارت چې ټول کېکاږل کېږي؛ د موږک لاندې يې څنډه نرمه رنګېږي.
class _TapCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? tint;
  final bool dashed;
  const _TapCard({
    required this.child,
    this.onTap,
    this.tint,
    this.dashed = false,
  });

  @override
  State<_TapCard> createState() => _TapCardState();
}

class _TapCardState extends State<_TapCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.tint ?? AppColors.modExams;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: widget.tint != null
                  ? Color.alphaBlend(c.withValues(alpha: 0.06), p.surface)
                  : widget.dashed
                  ? p.surfaceAlt.withValues(alpha: 0.6)
                  : p.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(
                color: _hover && widget.onTap != null
                    ? c.withValues(alpha: 0.55)
                    : widget.tint != null
                    ? c.withValues(alpha: 0.3)
                    : p.line,
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// غیر رسمي ازموینه — یوه کرښه.
class _ExamCard extends StatelessWidget {
  final ExamRow row;
  final ExamKind kind;
  final VoidCallback onOpen;
  final VoidCallback onResults;
  final Widget? menu;

  const _ExamCard({
    required this.row,
    required this.kind,
    required this.onOpen,
    required this.onResults,
    this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final e = row.exam;
    return _TapCard(
      onTap: onOpen,
      child: Row(
        children: [
          const _Badge(
            icon: Icons.assignment_rounded,
            color: AppColors.modExams,
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: TwoLine(e.name, context.cal.range(e.startsOn, e.endsOn)),
          ),
          Pill(color: AppColors.modReports, text: kind.name),
          if (e.isPublished) ...[
            const SizedBox(width: 6),
            Pill(
              color: AppColors.success,
              icon: Icons.public_rounded,
              text: tr('خپره شوې'),
            ),
          ],
          const SizedBox(width: 20),
          Expanded(
            flex: 2,
            child: MarkProgress(
              marked: row.markedCount,
              expected: row.expectedCount,
            ),
          ),
          const SizedBox(width: 18),
          OutlinedButton.icon(
            onPressed: onResults,
            icon: const Icon(Icons.leaderboard_rounded, size: 16),
            label: Text(tr('پایلې')),
          ),
          if (menu != null) ...[const SizedBox(width: 4), menu!],
        ],
      ),
    );
  }
}

/// د ازموینې ټولګي — هر یو یوه برخه: پرمختګ، اوسط، اول نمره.
class _ClassGrid extends StatefulWidget {
  final List<ExamClass> classes;
  final ExamStats stats;
  final bool madrasa;
  final ValueChanged<int> onOpen;
  final ValueChanged<String> onDrill;
  final VoidCallback? onEdit;

  const _ClassGrid({
    required this.classes,
    required this.stats,
    required this.madrasa,
    required this.onOpen,
    required this.onDrill,
    this.onEdit,
  });

  @override
  State<_ClassGrid> createState() => _ClassGridState();
}

class _ClassGridState extends State<_ClassGrid> {
  final _search = TextEditingController();
  String? _state;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    if (widget.classes.isEmpty) {
      return EmptyState(
        icon: Icons.school_rounded,
        text: tr('په دې ازموینه کې لا شاګردان یا مضامین نشته.'),
        hint: tr('مضامین د ازموینې له سمونه ټاکل کېږي.'),
        action: widget.onEdit == null
            ? null
            : FilledButton.icon(
                onPressed: widget.onEdit,
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: Text(tr('ازموینه سمه کړه')),
              ),
      );
    }
    final list = [
      for (final c in widget.classes)
        if (textHit(c.name, _search.text) &&
            switch (_state) {
              'done' => c.isComplete,
              'open' => !c.isComplete && c.marked > 0,
              'none' => c.marked == 0,
              _ => true,
            })
          c,
    ];
    final what = widget.madrasa ? tr('درجې') : tr('ټولګي');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutcomeTiles(stats: widget.stats, outcome: '', onPick: widget.onDrill),
        const SizedBox(height: 14),
        FilterBar(
          searchController: _search,
          searchHint: tr('د {0} نوم…', [
            widget.madrasa ? tr('درجې') : tr('ټولګي'),
          ]),
          searchWidth: 240,
          onSearchChanged: (_) => setState(() {}),
          primary: [
            QuickFilter<String>(
              label: tr('ټول حالتونه'),
              icon: Icons.flag_rounded,
              value: _state,
              options: [
                (value: 'done', label: tr('نمرې بشپړې')),
                (value: 'open', label: tr('نمرې نیمګړې')),
                (value: 'none', label: tr('لا نه دي پیل شوې')),
              ],
              onChanged: (v) => setState(() => _state = v),
            ),
          ],
          countLabel: '${l.num(list.length)} $what',
        ),
        const SizedBox(height: 14),
        Expanded(
          child: list.isEmpty
              ? EmptyState(
                  icon: Icons.search_off_rounded,
                  text: tr('له دې فلټر سره هېڅ {0} نشته.', [what]),
                )
              : LayoutBuilder(
                  builder: (context, c) {
                    final per = (c.maxWidth / 310).floor().clamp(1, 5);
                    return GridView.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: per,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        mainAxisExtent: 186,
                      ),
                      itemCount: list.length,
                      itemBuilder: (context, i) => _card(context, list[i]),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, ExamClass c) {
    final p = context.palette;
    final l = S.of(context).locale;
    final s = c.stats;
    return _TapCard(
      onTap: () => widget.onOpen(c.sectionId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TwoLine(
                  c.name,
                  tr('{0} شاګردان · {1} مضامین', [
                    l.num(s.total),
                    l.num(c.subjectCount),
                  ]),
                ),
              ),
              if (s.hasMarks)
                Text(
                  tr('{0}٪', [l.num(s.average.round())]),
                  style: AppTheme.tabular(
                    TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: markColor(s.average),
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              Pill(
                color: AppColors.success,
                text: tr('کامیاب {0}', [l.num(s.passed)]),
              ),
              const SizedBox(width: 6),
              Pill(
                color: AppColors.danger,
                text: tr('ناکام {0}', [l.num(s.failed)]),
              ),
              if (s.top > 0) ...[
                const SizedBox(width: 6),
                Pill(color: gold, text: tr('ممتاز {0}', [l.num(s.top)])),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.emoji_events_rounded,
                size: 15,
                color: c.first == null ? p.faint : gold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.first == null
                      ? tr('اول نمره لا نشته')
                      : tr('اول نمره: {0}', [c.first!.fullName]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ),
            ],
          ),
          const Spacer(),
          MarkProgress(marked: c.marked, expected: c.expected),
        ],
      ),
    );
  }
}

/// د یوه ټولګي مضامین — نمرې چېرته پاتې دي، او هر مضمون څنګه تللی.
class _SubjectList extends StatelessWidget {
  final List<ExamClassSubject> subjects;
  final bool canEdit;
  final ValueChanged<int> onOpen;

  const _SubjectList({
    required this.subjects,
    required this.canEdit,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final head = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: p.muted,
    );
    Widget num(String t, {Color? color, double width = 78}) => SizedBox(
      width: width,
      child: Text(
        t,
        textAlign: TextAlign.center,
        style: AppTheme.tabular(
          TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color ?? p.ink,
          ),
        ),
      ),
    );
    Widget h(String t, {double width = 78}) => SizedBox(
      width: width,
      child: Text(t, textAlign: TextAlign.center, style: head),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: p.line),
      ),
      child: Column(
        children: [
          Container(
            color: p.surfaceAlt,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(
              children: [
                Expanded(flex: 3, child: Text(tr('مضمون'), style: head)),
                Expanded(flex: 3, child: Text(tr('د نمرو ثبت'), style: head)),
                const SizedBox(width: 12),
                h(tr('اوسط')),
                h(tr('لوړه')),
                h(tr('ټیټه')),
                h(tr('کامیاب')),
                h(tr('ناکام')),
                const SizedBox(width: 132),
              ],
            ),
          ),
          Divider(height: 1, color: p.line),
          Expanded(
            child: ListView.separated(
              itemCount: subjects.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: p.line),
              itemBuilder: (context, i) {
                final s = subjects[i];
                final st = s.stats;
                String m(double pct) =>
                    st.hasMarks ? l.num(rawMark(s.inMarks(pct))) : '—';
                return InkWell(
                  onTap: () => onOpen(s.subjectId),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TwoLine(
                            s.name,
                            tr('له {0} · بریا {1}', [
                              l.num(s.fullMark),
                              l.num(s.passMark),
                            ]),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: MarkProgress(
                            marked: s.marked,
                            expected: s.expected,
                          ),
                        ),
                        const SizedBox(width: 12),
                        num(
                          m(st.average),
                          color: st.hasMarks ? markColor(st.average) : p.faint,
                        ),
                        num(m(st.highest)),
                        num(m(st.lowest)),
                        num(l.num(st.passed), color: AppColors.success),
                        num(
                          l.num(st.failed),
                          color: st.failed > 0 ? AppColors.danger : p.faint,
                        ),
                        SizedBox(
                          width: 132,
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: OutlinedButton(
                              onPressed: () => onOpen(s.subjectId),
                              child: Text(
                                !canEdit || s.isComplete
                                    ? tr('وګوره')
                                    : tr('نمرې ولیکه'),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
