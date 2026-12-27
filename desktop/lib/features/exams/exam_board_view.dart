import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/csv.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/repositories/exam_repository.dart';
import '../../data/repositories/report_repository.dart' show ReportTable;
import 'exam_filters.dart';
import 'report_card.dart';

/// **د پایلو جدول — یو ځل لیکل شوی، هر ځای کارېږي.**
///
/// د یوې ازموینې ټول شاګردان، یو ټولګی، یا څو ازموینې سره یوځای
/// (۴۰ + ۶۰): هماغه شمېرې، هماغه فلټرونه، هماغه چاپ.
class ExamBoardView extends StatefulWidget {
  final ExamRepository exams;
  final List<int> examIds;

  /// موږ لا د یوه ټولګي دننه یو — د ټولګي فلټر نه ښکاري.
  final int? sectionId;
  final bool madrasa;
  final String initialOutcome;
  final void Function(String csv, String name)? onExport;
  final Future<void> Function(ReportTable)? onPrint;
  final ValueChanged<int>? onOpenStudent;

  const ExamBoardView({
    super.key,
    required this.exams,
    required this.examIds,
    this.sectionId,
    this.madrasa = false,
    this.initialOutcome = 'all',
    this.onExport,
    this.onPrint,
    this.onOpenStudent,
  });

  @override
  State<ExamBoardView> createState() => _ExamBoardViewState();
}

class _ExamBoardViewState extends State<ExamBoardView>
    with LiveReload<ExamBoardView> {
  ExamBoard _board = const ExamBoard();
  List<({int value, String label})> _sections = const [];
  List<({int value, String label})> _subjects = const [];
  bool _loading = true;
  bool _leaders = false;

  late ResultFilter _filter = ResultFilter(
    sectionId: widget.sectionId,
    outcome: widget.initialOutcome,
  );

  @override
  void initState() {
    super.initState();
    final db = widget.exams.db;
    watchTables(db, [
      db.marks,
      db.exams,
      db.examSubjects,
      db.enrollments,
      db.students,
      db.subjects,
      db.schools,
    ], _load);
    _load();
  }

  @override
  void didUpdateWidget(ExamBoardView old) {
    super.didUpdateWidget(old);
    if (old.examIds.join() != widget.examIds.join() ||
        old.sectionId != widget.sectionId) {
      if (old.sectionId != widget.sectionId) {
        _filter = ResultFilter(
          sectionId: widget.sectionId,
          outcome: _filter.outcome,
        );
      }
      _load();
    }
  }

  Future<void> _load() async {
    final f = _filter;
    // د ټولګیو او مضامینو نوملړ له بشپړ جدوله — نه له فلټر شوي.
    final wide = widget.sectionId != null
        ? null
        : await widget.exams.board(widget.examIds);
    final scoped =
        wide != null && f.sectionId == null && f.subjectId == null
        ? wide
        : await widget.exams.board(
            widget.examIds,
            filter: ResultFilter(sectionId: f.sectionId),
          );
    final board = f.subjectId == null
        ? scoped
        : await widget.exams.board(
            widget.examIds,
            filter: ResultFilter(
              sectionId: f.sectionId,
              subjectId: f.subjectId,
            ),
          );
    if (!mounted) return;
    setState(() {
      _board = board.filtered(_filter);
      if (wide != null) {
        _sections = [
          for (final c in wide.classes) (value: c.sectionId, label: c.name),
        ];
      }
      _subjects = [
        for (final s in scoped.subjects)
          (value: s.subjectId, label: s.subjectName),
      ];
      _loading = false;
    });
  }

  void _onFilter(ResultFilter f) {
    final scope =
        f.sectionId != _filter.sectionId || f.subjectId != _filter.subjectId;
    setState(() {
      _filter = f;
      // نوم، پایله، نمره او ترتیب په حافظه کې — هر توری ډیټابیس نه لولي.
      if (!scope) _board = _board.filtered(f);
    });
    if (scope) _load();
  }

  // ── د جدول ستنې ───────────────────────────────────────

  bool get _oneSubject => _filter.subjectId != null;
  bool get _oneClass => _filter.sectionId != null;

  /// د یوه ټولګي ټول مضامین ← هر مضمون یوه ستنه.
  List<SubjectResult> get _subjectCols =>
      _oneClass && !_oneSubject ? _board.subjects : const [];

  /// څو ازموینې پرته له د مضامینو ستنو ← هره ازموینه یوه ستنه.
  bool get _examCols =>
      _board.isCombined && (_subjectCols.isEmpty || _oneSubject);

  /// د یوې ازموینې برخه د شاګرد په مجموعه کې.
  ({double got, int full, bool entered}) _part(ResultRow r, int exam) {
    var got = 0.0, full = 0, any = false;
    for (final s in r.subjects) {
      final p = exam < s.parts.length ? s.parts[exam] : null;
      if (p == null) continue;
      full += p.fullMark;
      got += p.obtained ?? 0;
      any |= p.isEntered;
    }
    return (got: got, full: full, entered: any);
  }

  String get _names => _board.exams.map((e) => e.name).join(' + ');

  ReportTable _table() {
    final cols = _subjectCols;
    final sec = _sections.where((s) => s.value == _filter.sectionId);
    final sub = _subjects.where((s) => s.value == _filter.subjectId);
    final out = outcomeOptions.where((o) => o.value == _filter.outcome);
    return ReportTable(
      title: 'پایلې — $_names',
      subtitle: [
        if (widget.sectionId != null)
          _board.all.firstOrNull?.className ?? ''
        else
          sec.firstOrNull?.label ??
              (widget.madrasa ? 'ټولې درجې' : 'ټول ټولګي'),
        if (sub.isNotEmpty) sub.first.label,
        if (out.isNotEmpty) out.first.label,
        '${_board.rows.length} شاګردان',
      ].join(' · '),
      columns: [
        'مقام',
        'د داخلې نمبر',
        'نوم',
        'د پلار نوم',
        if (!_oneClass) 'ټولګی',
        for (final c in cols) c.subjectName,
        if (_board.isCombined)
          for (final e in _board.exams) e.name,
        'مجموعه',
        'سلنه',
        'پایله',
      ],
      rows: [
        for (final r in _board.rows)
          [
            r.rank == 0 ? '' : '${r.rank}',
            r.student.admissionNo,
            r.fullName,
            r.student.fatherName,
            if (!_oneClass) r.className,
            for (final c in cols) _plainCell(_find(r, c.subjectId)),
            if (_board.isCombined)
              for (var i = 0; i < _board.exams.length; i++)
                () {
                  final p = _part(r, i);
                  return p.entered ? rawMark(p.got) : '—';
                }(),
            r.hasMarks ? rawMark(r.obtained) : '—',
            r.hasMarks ? '${rawMark(r.percent)}%' : '—',
            _outcomeText(r, (v) => '$v'),
          ],
      ],
    );
  }

  static SubjectResult? _find(ResultRow r, int subjectId) =>
      r.subjects.where((s) => s.subjectId == subjectId).firstOrNull;

  static String _plainCell(SubjectResult? s) => s == null
      ? ''
      : s.isAbsent
      ? 'غ'
      : s.obtained == null
      ? '—'
      : rawMark(s.obtained!);

  /// «ناکام (۲)» — په څو مضامینو کې.
  static String _outcomeText(ResultRow r, String Function(int) n) =>
      r.outcome == ExamOutcome.failed && r.subjects.length > 1
      ? 'ناکام (${n(r.failed.length)})'
      : outcomeLabel(r.outcome);

  void _exportCsv() {
    final t = _table();
    widget.onExport?.call(
      Csv.build(columns: t.columns, rows: t.rows),
      '$_names-پایلې.csv',
    );
  }

  /// هغه څوک چې هېڅ نمره نه لري، کارنامه يې تشه پاڼه ده — نه چاپېږي.
  Future<void> _printCards([List<int>? only]) async {
    final ids =
        only ??
        [
          for (final r in _board.rows)
            if (r.hasMarks) r.student.id,
        ];
    if (ids.isEmpty) {
      showToast(
        context,
        'لا د هېچا نمره نه ده ثبت شوې.',
        color: AppColors.warning,
      );
      return;
    }
    await printReportCards(
      exams: widget.exams,
      examIds: widget.examIds,
      studentIds: ids,
    );
  }

  Future<void> _openRow(ResultRow r) async {
    final act = await showDialog<String>(
      context: context,
      builder: (_) => StudentResultDialog(
        row: r,
        board: _board,
        canOpen: widget.onOpenStudent != null,
      ),
    );
    if (!mounted) return;
    if (act == 'print') await _printCards([r.student.id]);
    if (act == 'open') widget.onOpenStudent!(r.student.id);
  }

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    if (_loading) return const Center(child: CircularProgressIndicator());

    final full = _oneSubject ? _board.all.firstOrNull?.full : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutcomeTiles(
          stats: _board.stats,
          outcome: _filter.outcome,
          fullMark: full,
          onPick: (o) => _onFilter(_filter.copyWith(outcome: o)),
        ),
        const SizedBox(height: 14),
        ResultFilterBar(
          filter: _filter,
          onChanged: _onFilter,
          sections: widget.sectionId == null ? _sections : const [],
          subjects: _subjects,
          madrasa: widget.madrasa,
          fullMark: full,
          countLabel: '${locale.num(_board.rows.length)} شاګردان',
          actions: [
            SegmentedChoice<bool>(
              value: _leaders,
              color: AppColors.modExams,
              options: const [
                (value: false, label: 'جدول', icon: Icons.table_rows_rounded),
                (
                  value: true,
                  label: 'لومړي نمرې',
                  icon: Icons.emoji_events_rounded,
                ),
              ],
              onChanged: (v) => setState(() => _leaders = v),
            ),
            ExportButton(
              onCsv: _board.rows.isEmpty || widget.onExport == null
                  ? null
                  : _exportCsv,
              onPrint: _board.rows.isEmpty || widget.onPrint == null
                  ? null
                  : () => widget.onPrint!(_leaders ? _leaderTable() : _table()),
              onCards: _board.rows.isEmpty ? null : () => _printCards(),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _board.all.isEmpty
              ? const EmptyState(
                  icon: Icons.assignment_rounded,
                  text: 'دلته لا هېڅ شاګرد یا مضمون نشته.',
                )
              : _leaders
              ? _Leaders(
                  board: _board,
                  oneClass: _oneClass,
                  madrasa: widget.madrasa,
                  onTap: _openRow,
                )
              : _board.rows.isEmpty
              ? EmptyState(
                  icon: Icons.search_off_rounded,
                  text: 'له دې فلټر سره هېڅ شاګرد نشته.',
                  action: OutlinedButton.icon(
                    onPressed: () => _onFilter(
                      ResultFilter(sectionId: widget.sectionId),
                    ),
                    icon: const Icon(Icons.clear_all_rounded, size: 17),
                    label: const Text('ټول راوښیه'),
                  ),
                )
              : _grid(context),
        ),
      ],
    );
  }

  ReportTable _leaderTable() => ReportTable(
    title: 'لومړي نمرې — $_names',
    subtitle: _oneClass ? _board.all.first.className : 'د هر ټولګي لومړي درې',
    columns: const ['ټولګی', 'مقام', 'نوم', 'د پلار نوم', 'مجموعه', 'سلنه'],
    rows: [
      for (final g in _board.leadersPerClass(3))
        for (final r in g.top)
          [
            g.cls.name,
            '${r.rank}',
            r.fullName,
            r.student.fatherName,
            '${rawMark(r.obtained)} / ${r.full}',
            '${rawMark(r.percentOfAll)}%',
          ],
    ],
  );

  Widget _grid(BuildContext context) {
    final p = context.palette;
    final cols = _subjectCols;
    final parts = _examCols ? _board.exams.length : 0;
    final need =
        _kPad * 2 +
        _kRank +
        _kName +
        (_oneClass ? 0 : _kClass) +
        cols.length * _kSubject +
        parts * _kPart +
        _kTail;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: p.line),
      ),
      child: LayoutBuilder(
        // د ستنو له مخې پلنوالی: ډېر مضامین ← افقي سکرول، نه لنډ نومونه.
        builder: (context, c) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: need < c.maxWidth ? c.maxWidth : need,
            child: Column(
              children: [
                _line(
                  context,
                  null,
                  cols,
                  parts,
                ),
                Divider(height: 1, color: p.line),
                Expanded(
                  child: ListView.separated(
                    itemCount: _board.rows.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: p.line),
                    itemBuilder: (context, i) =>
                        _line(context, _board.rows[i], cols, parts),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _kPad = 16.0;
  static const _kRank = 46.0;
  static const _kName = 230.0;
  static const _kClass = 150.0;
  static const _kSubject = 88.0;
  static const _kPart = 130.0;
  static const _kTail = 330.0;

  Widget _line(
    BuildContext context,
    ResultRow? r,
    List<SubjectResult> cols,
    int parts,
  ) {
    final p = context.palette;
    final l = S.of(context).locale;
    final head = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: p.muted,
    );
    Widget h(String t, {TextAlign align = TextAlign.center}) => Text(
      t,
      maxLines: 2,
      textAlign: align,
      overflow: TextOverflow.ellipsis,
      style: head,
    );

    final body = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: _kPad,
        vertical: r == null ? 11 : 8,
      ),
      child: Row(
        children: [
          SizedBox(
            width: _kRank,
            child: r == null
                ? h('مقام', align: TextAlign.start)
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: RankBadge(r.rank),
                  ),
          ),
          Expanded(
            child: r == null
                ? h('شاګرد', align: TextAlign.start)
                : PersonCell(
                    name: r.fullName,
                    detail:
                        'ولد ${r.student.fatherName} · '
                        '${l.serial(r.student.admissionNo)}',
                    photoPath: r.student.photoPath,
                    color: AppColors.modExams,
                  ),
          ),
          if (!_oneClass)
            SizedBox(
              width: _kClass,
              child: r == null
                  ? h(widget.madrasa ? 'درجه / جز' : 'ټولګی')
                  : Text(
                      r.className,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                    ),
            ),
          for (final c in cols)
            SizedBox(
              width: _kSubject,
              child: r == null
                  ? h(c.subjectName)
                  : _SubjectCell(_find(r, c.subjectId)),
            ),
          for (var i = 0; i < parts; i++)
            SizedBox(
              width: _kPart,
              child: r == null
                  ? h(_board.exams[i].name)
                  : () {
                      final x = _part(r, i);
                      return Text(
                        x.entered ? markText(x.got, x.full, l) : '—',
                        textAlign: TextAlign.center,
                        style: AppTheme.tabular(
                          TextStyle(fontSize: 12.5, color: p.inkSoft),
                        ),
                      );
                    }(),
            ),
          SizedBox(
            width: 120,
            child: r == null
                ? h(_oneSubject ? 'نمره' : 'مجموعه')
                : Text(
                    r.hasMarks ? markText(r.obtained, r.full, l) : '—',
                    textAlign: TextAlign.center,
                    style: AppTheme.tabular(
                      TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ),
          ),
          SizedBox(
            width: 76,
            child: r == null
                ? h('سلنه')
                : Text(
                    r.hasMarks ? '${l.num(rawMark(r.percent))}٪' : '—',
                    textAlign: TextAlign.center,
                    style: AppTheme.tabular(
                      TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: r.hasMarks ? markColor(r.percent) : p.faint,
                      ),
                    ),
                  ),
          ),
          SizedBox(
            width: 134,
            child: r == null
                ? h('پایله')
                : Center(
                    child: r.isTop(_board.scheme)
                        ? const Pill(
                            color: gold,
                            icon: Icons.emoji_events_rounded,
                            text: 'ممتاز',
                          )
                        : Pill(
                            color: outcomeColor(r.outcome),
                            text: _outcomeText(r, (v) => l.num(v)),
                          ),
                  ),
          ),
        ],
      ),
    );
    if (r == null) return ColoredBox(color: p.surfaceAlt, child: body);
    return InkWell(onTap: () => _openRow(r), child: body);
  }
}

/// د یوه مضمون خانه — ناکام سور، غیرحاضر «غ»، او په راټوله کې «۳۲+۴۶».
class _SubjectCell extends StatelessWidget {
  final SubjectResult? s;
  const _SubjectCell(this.s);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final x = s;
    if (x == null) return const SizedBox.shrink();
    final bad = x.isEntered && !x.passed;
    final parts = [
      for (final q in x.parts)
        q == null
            ? null
            : q.isAbsent
            ? 'غ'
            : q.obtained == null
            ? '؟'
            : l.num(rawMark(q.obtained!)),
    ].nonNulls;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          x.isAbsent
              ? 'غ'
              : x.obtained == null
              ? '—'
              : l.num(rawMark(x.obtained!)),
          style: AppTheme.tabular(
            TextStyle(
              fontSize: 13,
              fontWeight: bad ? FontWeight.w800 : FontWeight.w600,
              color: bad
                  ? AppColors.danger
                  : x.anyEntered
                  ? p.ink
                  : p.faint,
            ),
          ),
        ),
        if (parts.length > 1)
          Text(
            parts.join(' + '),
            style: AppTheme.tabular(
              TextStyle(fontSize: 10.5, color: p.muted),
            ),
          ),
      ],
    );
  }
}

/// **لومړي نمرې** — د ټولې ازموینې لومړي پنځه، او د هر ټولګي لومړي درې.
class _Leaders extends StatelessWidget {
  final ExamBoard board;
  final bool oneClass;
  final bool madrasa;
  final ValueChanged<ResultRow> onTap;

  const _Leaders({
    required this.board,
    required this.oneClass,
    required this.madrasa,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final all = board.leaders(oneClass ? 10 : 5);
    if (all.isEmpty) {
      return const EmptyState(
        icon: Icons.emoji_events_rounded,
        text: 'لا هېڅ نمره نه ده ثبت شوې.',
        hint: 'کله چې نمرې ثبت شي، لومړي کسان پخپله راښکاره کېږي.',
      );
    }
    final groups = oneClass
        ? const <({ExamClass cls, List<ResultRow> top})>[]
        : board.leadersPerClass(3);
    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        Panel(
          title: oneClass
              ? 'د ${all.first.className} لومړي کسان'
              : 'د ${madrasa ? 'ټولې مدرسې' : 'ټول ښوونځي'} لومړي کسان',
          subtitle: oneClass
              ? null
              : 'د سلنې له مخې — ځکه چې ټولګي بېل بېل شمېر مضامین لري.',
          icon: Icons.emoji_events_rounded,
          color: gold,
          child: Column(
            children: [
              for (final r in all)
                _LeaderRow(row: r, showClass: !oneClass, onTap: onTap),
            ],
          ),
        ),
        if (groups.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            madrasa ? 'د هرې درجې لومړي درې' : 'د هر ټولګي لومړي درې',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final per = c.maxWidth < 760
                  ? 1
                  : c.maxWidth < 1150
                  ? 2
                  : 3;
              final w = (c.maxWidth - 14 * (per - 1)) / per;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final g in groups)
                    SizedBox(
                      width: w,
                      child: Panel(
                        title: g.cls.name,
                        icon: Icons.school_rounded,
                        color: AppColors.modExams,
                        child: Column(
                          children: [
                            for (final r in g.top)
                              _LeaderRow(
                                row: r,
                                showClass: false,
                                onTap: onTap,
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _LeaderRow extends StatelessWidget {
  final ResultRow row;
  final bool showClass;
  final ValueChanged<ResultRow> onTap;
  const _LeaderRow({
    required this.row,
    required this.showClass,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    return InkWell(
      onTap: () => onTap(row),
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            RankBadge(row.rank, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: PersonCell(
                name: row.fullName,
                detail: [
                  if (showClass) row.className,
                  'ولد ${row.student.fatherName}',
                ].join(' · '),
                photoPath: row.student.photoPath,
                color: AppColors.modExams,
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${l.num(rawMark(row.percentOfAll))}٪',
                  style: AppTheme.tabular(
                    TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: markColor(row.percentOfAll),
                    ),
                  ),
                ),
                Text(
                  markText(row.obtained, row.full, l),
                  style: AppTheme.tabular(
                    TextStyle(fontSize: 11, color: p.muted),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// **د یوه شاګرد بشپړه پایله** — هر مضمون، هره ازموینه، او مجموعه.
class StudentResultDialog extends StatelessWidget {
  final ResultRow row;
  final ExamBoard board;
  final bool canOpen;

  const StudentResultDialog({
    super.key,
    required this.row,
    required this.board,
    this.canOpen = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final multi = board.isCombined;
    // د ټولګي مقام — هماغه چې په کارنامه کې چاپېږي (جدول که د ټولې
    // ادارې وي، هلته بل مقام ښکاري).
    final inClass = ExamRepository.rankRows([
      for (final r in board.all)
        if (r.sectionId == row.sectionId) r,
    ]).firstWhere((r) => r.student.id == row.student.id, orElse: () => row);
    final top = row.isTop(board.scheme);
    final small = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: p.muted,
    );

    Widget cell(Widget child, {double width = 92}) =>
        SizedBox(width: width, child: Center(child: child));

    Widget mark(SubjectResult? s, {bool bold = false}) => Text(
      s == null
          ? ''
          : s.isAbsent
          ? 'غیرحاضر'
          : markText(s.obtained, s.fullMark, l),
      style: AppTheme.tabular(
        TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          color: bold && s!.isEntered && !s.passed ? AppColors.danger : p.ink,
        ),
      ),
    );

    return AppDialog(
      icon: Icons.assignment_ind_rounded,
      color: AppColors.modExams,
      title: row.fullName,
      hint: 'ولد ${row.student.fatherName} · ${row.className}',
      width: multi ? 680 : 540,
      viewOnly: true,
      extraActions: [
        OutlinedButton.icon(
          onPressed: row.hasMarks ? () => Navigator.pop(context, 'print') : null,
          icon: const Icon(Icons.print_rounded, size: 16),
          label: const Text('کارنامه چاپ کړه'),
        ),
        if (canOpen) ...[
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: () => Navigator.pop(context, 'open'),
            icon: const Icon(Icons.person_rounded, size: 16),
            label: const Text('د شاګرد پاڼه'),
          ),
        ],
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          StatRow(
            children: [
              StatTile(
                icon: Icons.emoji_events_rounded,
                color: gold,
                value: inClass.rank == 0 ? '—' : '${l.num(inClass.rank)}م',
                label: 'په ټولګي کې له ${l.num(inClass.outOf)}',
              ),
              StatTile(
                icon: Icons.percent_rounded,
                color: row.hasMarks ? markColor(row.percent) : p.faint,
                value: row.hasMarks ? '${l.num(rawMark(row.percent))}٪' : '—',
                label: row.hasMarks
                    ? markText(row.obtained, row.enteredFull, l)
                    : 'لا نمرې نشته',
              ),
              StatTile(
                icon: Icons.rule_rounded,
                color: top ? gold : outcomeColor(row.outcome),
                value: top ? 'ممتاز' : outcomeLabel(row.outcome),
                label: row.failed.isEmpty
                    ? 'هېڅ ناکام مضمون نشته'
                    : 'په ${l.num(row.failed.length)} مضمون کې ناکام',
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text('مضمون', style: small)),
              if (multi)
                for (final e in board.exams)
                  cell(
                    Text(
                      e.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                    width: 118,
                  ),
              cell(Text(multi ? 'مجموعه' : 'نمره', style: small)),
              cell(Text('پایله', style: small)),
            ],
          ),
          const SizedBox(height: 6),
          for (final s in row.subjects) ...[
            Divider(height: 1, color: p.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.subjectName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                  if (multi)
                    for (final q in s.parts) cell(mark(q), width: 118),
                  cell(mark(s, bold: true)),
                  cell(
                    Pill(
                      color: !s.isEntered
                          ? AppColors.modSettings
                          : s.passed
                          ? AppColors.success
                          : AppColors.danger,
                      text: !s.isEntered
                          ? 'لا نشته'
                          : s.passed
                          ? 'کامیاب'
                          : 'ناکام',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
