import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/csv.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/exam_repository.dart';
import '../../data/repositories/report_repository.dart' show ReportTable;
import '../../widgets/data_table_view.dart' show AvatarCell;
import 'exam_filters.dart';

/// **د یوه ټولګي د یوه مضمون نمرې** — لیکل او کتل په یوه پاڼه کې.
///
/// استاد نمره لیکي، Enter وهي، راتلونکی شاګرد. هر څه پخپله ثبتېږي؛ د
/// «ثبت» تڼۍ نشته چې هېره شي. غلطه نمره (تر بشپړې پورته) سمدلاسه سره
/// کېږي او نه ثبتېږي.
class ExamMarksView extends StatefulWidget {
  final ExamRepository exams;
  final Exam exam;
  final int sectionId;
  final int subjectId;
  final int userId;
  final bool canEdit;

  /// بل مضمون — چې استاد بېرته لیست ته ولاړ نه شي.
  final ({String label, VoidCallback go})? next;
  final void Function(String csv, String name)? onExport;
  final Future<void> Function(ReportTable)? onPrint;

  const ExamMarksView({
    super.key,
    required this.exams,
    required this.exam,
    required this.sectionId,
    required this.subjectId,
    required this.userId,
    this.canEdit = true,
    this.next,
    this.onExport,
    this.onPrint,
  });

  @override
  State<ExamMarksView> createState() => ExamMarksViewState();
}

class ExamMarksViewState extends State<ExamMarksView>
    with LiveReload<ExamMarksView> {
  ExamBoard _board = const ExamBoard();
  bool _loading = true;
  bool _saving = false;
  ResultFilter _filter = const ResultFilter(sort: 'roll');

  /// د فلټر پایله — د لیکلو پر مهال **نه بدلېږي**. که «نیمګړې» ټاکل
  /// شوي وي او استاد نمره ولیکي، کرښه باید تر لاس لاندې ونه تښتي.
  List<ResultRow> _visible = const [];

  final Map<int, TextEditingController> _text = {};
  final Map<int, FocusNode> _focus = {};
  final Map<int, bool> _absent = {};

  /// هغه څه چې په ډیټابیس کې دي.
  final Map<int, (String, bool)> _stored = {};

  Timer? _debounce;
  int _written = 0;

  ExamSubject? _es;
  int get _full => _es?.fullMark ?? 100;

  @override
  void initState() {
    super.initState();
    final db = widget.exams.db;
    watchTables(db, [
      db.marks,
      db.examSubjects,
      db.enrollments,
      db.students,
      db.schools,
    ], _load);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    // پاڼه له بله ځایه وتړل شوه (سایډبار): هغه سمې نمرې چې لا نه دي
    // ثبت، اوس ثبتېږي — هېڅ لیکل شوې نمره نه ورکېږي.
    unawaited(_finish(_payload()));
    for (final c in _text.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _finish(
    Map<int, ({double? obtained, bool isAbsent})> rest,
  ) async {
    final es = _es;
    if (es == null) return;
    var n = _written;
    _written = 0;
    if (rest.isNotEmpty) {
      n += await widget.exams.saveMarks(
        examSubjectId: es.id,
        byStudent: rest,
        byUserId: widget.userId,
        audit: false,
      );
    }
    await widget.exams.logMarks(es.id, n, widget.userId);
  }

  Future<void> _load() async {
    final es = await widget.exams.examSubjectFor(
      examId: widget.exam.id,
      sectionId: widget.sectionId,
      subjectId: widget.subjectId,
    );
    final board = await widget.exams.board(
      [widget.exam.id],
      filter: ResultFilter(
        sectionId: widget.sectionId,
        subjectId: widget.subjectId,
      ),
    );
    if (!mounted) return;
    for (final r in board.all) {
      final id = r.student.id;
      final s = r.subjects.first;
      final now = (s.obtained == null ? '' : _raw(s.obtained!), s.isAbsent);
      final c = _text.putIfAbsent(id, TextEditingController.new);
      _focus.putIfAbsent(id, FocusNode.new);
      // هغه خانه چې کارن يې **اوس** لیکي، نه لمسېږي.
      final clean = !_stored.containsKey(id) || _typed(id) == _stored[id];
      if (clean) {
        final show = Numerals.toEastern(now.$1);
        if (c.text != show && Numerals.toLatin(c.text) != now.$1) c.text = show;
        _absent[id] = now.$2;
      }
      _stored[id] = now;
    }
    final first = _loading;
    setState(() {
      _es = es;
      _board = board;
      _loading = false;
      if (first || _visible.length != board.all.length) _refilter();
    });
  }

  static String _raw(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : '$v';

  void _refilter() {
    _visible = ExamRepository.applyFilter(
      _board.all,
      _filter.copyWith(subjectId: () => widget.subjectId),
      _board.scheme,
    );
  }

  (String, bool) _typed(int id) {
    final absent = _absent[id] ?? false;
    final t = Numerals.toLatin(_text[id]?.text.trim() ?? '');
    return (absent ? '' : t, absent);
  }

  /// `null` = تشه؛ منفي = ناسمه.
  double? _value(int id) {
    final t = _typed(id).$1;
    if (t.isEmpty) return null;
    final v = double.tryParse(t);
    return v == null || v < 0 || v > _full ? -1 : v;
  }

  bool _bad(int id) => (_value(id) ?? 0) < 0;

  List<int> get _dirty => [
    for (final id in _stored.keys)
      if (_typed(id) != _stored[id]) id,
  ];

  Map<int, ({double? obtained, bool isAbsent})> _payload() => {
    for (final id in _dirty)
      if (!_bad(id))
        id: (
          obtained: _absent[id] ?? false ? null : _value(id),
          isAbsent: _absent[id] ?? false,
        ),
  };

  void _touched() {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _save);
  }

  Future<void> _save() async {
    _debounce?.cancel();
    final es = _es;
    final data = _payload();
    if (es == null || data.isEmpty) return;
    setState(() => _saving = true);
    final sent = {for (final id in data.keys) id: _typed(id)};
    _written += await widget.exams.saveMarks(
      examSubjectId: es.id,
      byStudent: data,
      byUserId: widget.userId,
      audit: false,
    );
    if (!mounted) return;
    setState(() {
      _stored.addAll(sent);
      _saving = false;
    });
  }

  /// مخکې له وتلو: ټول ثبت کړه. `false` = یوه نمره ناسمه ده؛ مه ځه.
  Future<bool> flush() async {
    await _save();
    if (!mounted) return true;
    final bad = _dirty.where(_bad).firstOrNull;
    if (bad == null) return true;
    showToast(
      context,
      'یوه نمره سمه نه ده — باید له ۰ تر ${S.of(context).locale.num(_full)} وي.',
      color: AppColors.danger,
    );
    // که د فلټر له امله پټه وي، لومړی يې ښکاره کړه.
    setState(() {
      _filter = const ResultFilter(sort: 'roll');
      _refilter();
    });
    _focus[bad]?.requestFocus();
    return false;
  }

  /// Enter → راتلونکی شاګرد (غیرحاضر پرېږدي). استاد لاس له کیبورډه نه اخلي.
  void _nextField(int index) {
    for (var i = index + 1; i < _visible.length; i++) {
      final id = _visible[i].student.id;
      if (_absent[id] ?? false) continue;
      _focus[id]?.requestFocus();
      _text[id]?.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text[id]!.text.length,
      );
      return;
    }
    _save();
  }

  /// **د نمرو پاڼه.** ډکه = د دفتر ریکارډ؛ تشه = هغه پاڼه چې استاد يې
  /// ټولګي ته وړي او په قلم يې ډکوي.
  ReportTable _table() {
    final r0 = _board.all.first;
    return ReportTable(
      title: 'د نمرو پاڼه — ${widget.exam.name}',
      subtitle: [
        r0.className,
        r0.subjects.first.subjectName,
        'بشپړه نمره $_full',
        '${_visible.length} شاګردان',
      ].join(' · '),
      columns: const [
        'د حاضرۍ نمبر',
        'د داخلې نمبر',
        'نوم',
        'د پلار نوم',
        'نمره',
      ],
      rows: [
        for (final r in _visible)
          [
            r.rollNo?.toString() ?? '',
            r.student.admissionNo,
            r.fullName,
            r.student.fatherName,
            _absent[r.student.id] == true
                ? 'غیرحاضر'
                : Numerals.toLatin(_text[r.student.id]!.text),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_board.all.isEmpty) {
      return const EmptyState(
        icon: Icons.groups_rounded,
        text: 'په دې ټولګي کې لا شاګرد نشته.',
      );
    }

    final bad = _dirty.where(_bad).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutcomeTiles(
          stats: _board.stats,
          outcome: _filter.outcome,
          fullMark: _full,
          onPick: (o) => _setFilter(_filter.copyWith(outcome: o)),
        ),
        const SizedBox(height: 14),
        ResultFilterBar(
          filter: _filter,
          onChanged: _setFilter,
          defaultSort: 'roll',
          fullMark: _full,
          countLabel: '${l.num(_visible.length)} شاګردان',
          actions: [
            _SaveState(saving: _saving || _dirty.length > bad, bad: bad),
            ExportButton(
              onCsv: widget.onExport == null
                  ? null
                  : () {
                      final t = _table();
                      widget.onExport!(
                        Csv.build(columns: t.columns, rows: t.rows),
                        '${widget.exam.name}-${_board.all.first.subjects.first.subjectName}.csv',
                      );
                    },
              onPrint: widget.onPrint == null
                  ? null
                  : () => widget.onPrint!(_table()),
            ),
            if (widget.next case final next?)
              FilledButton.icon(
                onPressed: () async {
                  if (await flush()) next.go();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.modExams,
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    'بل: ${next.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _visible.isEmpty
              ? const EmptyState(
                  icon: Icons.search_off_rounded,
                  text: 'له دې فلټر سره هېڅ شاګرد نشته.',
                )
              : Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                    border: Border.all(color: p.line),
                  ),
                  child: Column(
                    children: [
                      _head(p),
                      Divider(height: 1, color: p.line),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _visible.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, color: p.line),
                          itemBuilder: (context, i) => _row(context, i),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  void _setFilter(ResultFilter f) {
    setState(() {
      _filter = f;
      _refilter();
    });
    _save();
  }

  Widget _head(AppPalette p) {
    Widget t(String s, {double? width, int flex = 3, bool center = true}) {
      final text = Text(
        s,
        textAlign: center ? TextAlign.center : TextAlign.start,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: p.muted,
        ),
      );
      return width == null
          ? Expanded(flex: flex, child: text)
          : SizedBox(width: width, child: text);
    }

    return Container(
      color: p.surfaceAlt,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          t('نمبر', width: 34, center: false),
          t('شاګرد', center: false),
          const SizedBox(width: 56),
          t('نمره', width: 148),
          const SizedBox(width: 112),
          t(''),
          const SizedBox(width: 8),
          t('سلنه', width: 54),
          t('پایله', width: 100),
          t('مقام', width: 44),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int i) {
    final p = context.palette;
    final l = S.of(context).locale;
    final r = _visible[i];
    final id = r.student.id;
    final absent = _absent[id] ?? false;
    final v = _value(id);
    final bad = _bad(id);
    final pct = v == null || bad ? null : v / _full * 100;
    // مقام د ثبت شویو نمرو له مخې — له ډیټابیسه، نه د لیکلو پر مهال.
    final live = _board.all.where((x) => x.student.id == id).firstOrNull ?? r;
    final pass = _es?.passMark ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              l.num(r.rollNo ?? i + 1),
              style: AppTheme.tabular(TextStyle(fontSize: 12, color: p.muted)),
            ),
          ),
          AvatarCell(
            name: r.fullName,
            photoPath: r.student.photoPath,
            color: AppColors.modExams,
            size: 34,
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: TwoLine(
              r.fullName,
              'ولد ${r.student.fatherName} · ${l.serial(r.student.admissionNo)}',
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 148,
            child: absent
                ? Container(
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: const Text(
                      'غیرحاضر',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.danger,
                      ),
                    ),
                  )
                : TextField(
                    key: ValueKey('mark-$id'),
                    controller: _text[id],
                    focusNode: _focus[id],
                    enabled: widget.canEdit,
                    textAlign: TextAlign.center,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _touched(),
                    onSubmitted: (_) => _nextField(i),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[0-9۰-۹٠-٩.]'),
                      ),
                    ],
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: '—',
                      suffixText: 'له ${l.num(_full)}',
                      suffixStyle: TextStyle(fontSize: 11, color: p.faint),
                      errorText: bad ? 'تر ${l.num(_full)} پورې' : null,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                    ),
                    style: AppTheme.tabular(
                      TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: bad ? AppColors.danger : p.ink,
                      ),
                    ),
                  ),
          ),
          SizedBox(
            width: 112,
            child: !widget.canEdit
                ? null
                : Center(
                    child: TextButton.icon(
                      onPressed: () {
                        _absent[id] = !absent;
                        _touched();
                      },
                      icon: Icon(
                        absent
                            ? Icons.undo_rounded
                            : Icons.person_off_outlined,
                        size: 15,
                      ),
                      label: Text(
                        absent ? 'حاضر و' : 'غیرحاضر',
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: p.muted,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
          ),
          // د نمرې کرښه — استاد په یوه کتنه ویني چې څوک چېرته دی.
          Expanded(
            flex: 3,
            child: _MarkBar(
              value: pct == null ? null : pct / 100,
              pass: _full == 0 ? 0 : pass / _full,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 54,
            child: Text(
              pct == null ? '' : '${l.num(pct.round())}٪',
              textAlign: TextAlign.center,
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: pct == null ? p.faint : markColor(pct),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 100,
            child: Center(
              child: absent
                  ? const Pill(color: AppColors.danger, text: 'ناکام')
                  : v == null || bad
                  ? const Pill(color: AppColors.modSettings, text: 'لا نشته')
                  : pct! >= _board.scheme.topPercent && v >= pass
                  ? const Pill(
                      color: gold,
                      icon: Icons.emoji_events_rounded,
                      text: 'ممتاز',
                    )
                  : v >= pass
                  ? const Pill(color: AppColors.success, text: 'کامیاب')
                  : const Pill(color: AppColors.danger, text: 'ناکام'),
            ),
          ),
          SizedBox(
            width: 44,
            child: Tooltip(
              message: 'په ټولګي کې مقام',
              child: Center(child: RankBadge(live.rank)),
            ),
          ),
        ],
      ),
    );
  }
}

/// د نمرې نرمه کرښه، د بریا د حد نښې سره.
class _MarkBar extends StatelessWidget {
  final double? value;
  final double pass;
  const _MarkBar({required this.value, required this.pass});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value;
    return SizedBox(
      height: 14,
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          if (v != null && v > 0)
            FractionallySizedBox(
              widthFactor: v.clamp(0, 1),
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: markColor(v * 100).withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          Align(
            alignment: AlignmentDirectional(pass.clamp(0, 1) * 2 - 1, 0),
            child: Container(width: 1.5, height: 14, color: p.faint),
          ),
        ],
      ),
    );
  }
}

/// «ټول ثبت دي» — استاد باید ډاډه وي چې هېڅ نه دي ورک شوي.
class _SaveState extends StatelessWidget {
  final bool saving;
  final int bad;
  const _SaveState({required this.saving, required this.bad});

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    return bad > 0
        ? Pill(
            color: AppColors.danger,
            icon: Icons.error_outline_rounded,
            text: '${l.num(bad)} ناسمه نمره',
          )
        : saving
        ? const Pill(
            color: AppColors.warning,
            icon: Icons.sync_rounded,
            text: 'ثبتېږي…',
          )
        : const Pill(
            color: AppColors.success,
            icon: Icons.cloud_done_rounded,
            text: 'پخپله ثبتېږي',
          );
  }
}
