import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart' show Letterhead;
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/paper_repository.dart';
import '../auth/auth_service.dart';
import 'paper_pdf.dart';
import 'paper_print.dart';
import '../../core/l10n/tr.dart';

IconData questionIcon(QuestionType t) => switch (t) {
  QuestionType.essay => Icons.notes_rounded,
  QuestionType.choice => Icons.checklist_rtl_rounded,
  QuestionType.blank => Icons.space_bar_rounded,
  QuestionType.truefalse => Icons.rule_rounded,
};

/// یوه د سمون وړ پوښتنه — کنټرولرونه له خپلې پوښتنې سره ژوند کوي، نو
/// د پوښتنو ځای بدلول لیکل شوی متن نه ګډوي.
class _Q {
  QuestionType type;
  final TextEditingController text;
  final TextEditingController marks;
  final List<TextEditingController> options;
  final TextEditingController customLines;
  final FocusNode focus = FocusNode();
  int lines;
  bool ownLines;
  MarkStyle style;
  int columns;
  int? answer;
  List<int> blanks;
  int gap;
  String _last;

  static const linePresets = [0, 5, 10, 20];

  _Q(PaperQuestion q)
    : type = q.type,
      text = TextEditingController(text: q.text),
      marks = TextEditingController(text: Numerals.local('${q.marks}')),
      options = [
        for (var i = 0; i < (q.options.isEmpty ? 4 : q.options.length); i++)
          TextEditingController(text: i < q.options.length ? q.options[i] : ''),
      ],
      customLines = TextEditingController(
        text: linePresets.contains(q.lines) ? '' : Numerals.local('${q.lines}'),
      ),
      lines = q.lines,
      ownLines = !linePresets.contains(q.lines),
      style = q.style,
      columns = q.columns,
      answer = q.answer,
      blanks = [...q.blanks],
      gap = q.gap,
      _last = q.text;

  /// متن بدل شو — پټې کلمې له خپلو کلمو سره پاتې کېږي.
  void textChanged() {
    blanks = PaperQuestion.moveBlanks(_last, text.text, blanks);
    _last = text.text;
  }

  PaperQuestion value() => PaperQuestion(
    type: type,
    text: text.text.trimRight(),
    marks: parseInt(marks.text) ?? 0,
    options: type == QuestionType.choice
        ? [for (final o in options) o.text.trim()]
        : const [],
    lines: type == QuestionType.essay ? lines : 0,
    style: style,
    columns: columns,
    answer: switch (type) {
      QuestionType.choice =>
        answer != null && answer! < options.length ? answer : null,
      QuestionType.truefalse => answer != null && answer! < 2 ? answer : null,
      _ => null,
    },
    blanks: type == QuestionType.blank ? blanks : const [],
    gap: gap,
  );

  void dispose() {
    text.dispose();
    marks.dispose();
    customLines.dispose();
    focus.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

/// **د سوالیه پاڼې جوړول.**
///
/// منځ کې پاڼه ده لکه چې چاپېږي؛ پر یوه پوښتنه کېکاږئ، خلاصېږي او
/// یوازې د خپل ډول انتخابونه ښیي. نوې پوښتنه: لومړی ډول، بیا متن.
/// هر څه پخپله ثبتېږي.
class PaperEditor extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Letterhead head;
  final PaperRow? row;
  final List<Grade> grades;
  final List<Exam> exams;
  final VoidCallback onBack;
  const PaperEditor({
    super.key,
    required this.db,
    required this.session,
    required this.head,
    required this.grades,
    required this.exams,
    required this.onBack,
    this.row,
  });

  @override
  State<PaperEditor> createState() => _PaperEditorState();
}

class _PaperEditorState extends State<PaperEditor> {
  late final _repo = PaperRepository(widget.db);
  late final p0 = widget.row?.paper;
  late int? _id = p0?.id;
  late final _title = TextEditingController(text: p0?.title);
  late final _min = TextEditingController(
    text: Numerals.local('${p0?.minutes ?? 60}'),
  );
  late final _full = TextEditingController(
    text: Numerals.local('${p0?.fullMark ?? 100}'),
  );
  late final _hint = TextEditingController(text: p0?.instructions);
  late int? _grade = p0?.gradeId;
  late int? _subject = p0?.subjectId;
  late int? _exam = p0?.examId;
  late PaperOptions _opt = widget.row?.doc.options ?? const PaperOptions();
  late final List<_Q> _qs = [
    for (final q in widget.row?.questions ?? const <PaperQuestion>[]) _Q(q),
  ];
  List<Subject> _subjects = const [];

  /// خلاصه پوښتنه — یوه په یوه وخت کې، چې پاڼه ګډه وډه نه شي.
  _Q? _open;
  final _scroll = ScrollController();

  Timer? _debounce;
  bool _dirty = false;
  Future<void>? _saving;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_dirty) unawaited(_write());
    for (final c in [_title, _min, _full, _hint]) {
      c.dispose();
    }
    for (final q in _qs) {
      q.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadSubjects() async {
    final s = await AcademicRepository(widget.db).subjects(gradeId: _grade);
    if (!mounted) return;
    setState(() {
      _subjects = s;
      if (!s.any((x) => x.id == _subject)) _subject = null;
    });
  }

  int get _total => _qs.fold(0, (a, q) => a + (parseInt(q.marks.text) ?? 0));
  int get _fullMark => parseInt(_full.text) ?? 0;

  void _touch([VoidCallback? f]) {
    f?.call();
    setState(() => _dirty = true);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _save);
  }

  static String _bookOf(Subject s) =>
      (s.book ?? '').trim().isEmpty ? s.name : s.book!;

  /// تش سرلیک پخپله ډکېږي: «صرف بهایي — درجه اولی».
  String get _autoTitle => [
    ?_subjects.where((s) => s.id == _subject).map(_bookOf).firstOrNull,
    ?widget.grades.where((g) => g.id == _grade).firstOrNull?.name,
    ?widget.exams.where((e) => e.id == _exam).firstOrNull?.name,
  ].join(' — ');

  /// تشه پاڼه نه ثبتېږي — یوازې پرانیستل باید لیست نه ډکوي.
  bool get _empty => _id == null && _qs.isEmpty && _title.text.trim().isEmpty;

  Future<void> _write() async {
    if (_empty) return;
    _dirty = false;
    final qs = [for (final q in _qs) q.value()];
    _id = await _repo.save(
      id: _id,
      title: _title.text.trim().isEmpty ? _autoTitle : _title.text,
      examId: _exam,
      gradeId: _grade,
      subjectId: _subject,
      minutes: parseInt(_min.text) ?? 60,
      fullMark: parseInt(_full.text) ?? 100,
      instructions: _hint.text,
      questions: qs,
      options: _opt,
      status:
          _total == _fullMark &&
              qs.isNotEmpty &&
              qs.every((q) => q.problem == null)
          ? 'ready'
          : 'draft',
      by: widget.session.actor,
    );
  }

  /// یو ثبت تر بل وروسته — که نه، دوه چټک بدلونونه به دوه پاڼې جوړې کړې.
  Future<void> _save() async {
    _debounce?.cancel();
    await _saving;
    if (!mounted || !_dirty) return;
    _saving = _write();
    await _saving;
    _saving = null;
    if (mounted) setState(() {});
  }

  Future<void> _back() async {
    await _save();
    if (mounted) widget.onBack();
  }

  Future<void> _print() async {
    final bad = _qs.where((q) => q.value().problem != null).firstOrNull;
    if (bad != null) {
      setState(() => _open = bad);
      showToast(
        context,
        tr('پوښتنه {0}: {1}.', [
          S.of(context).locale.num(_qs.indexOf(bad) + 1),
          bad.value().problem,
        ]),
        color: AppColors.warning,
      );
      return;
    }
    _dirty = true;
    await _save();
    final row = (await _repo.list())
        .where((r) => r.paper.id == _id)
        .firstOrNull;
    if (row == null || !mounted) return;
    final o = await showPaperPrint(context, row: row, head: widget.head);
    if (o != null && mounted) _touch(() => _opt = o);
  }

  /// ازموینه، ټولګی یا کتاب وټاکل شو ← بشپړه نمره د ازموینې له طرحې.
  Future<void> _fullFromExam() async {
    if (_exam == null) return;
    final full = await _repo.fullMarkOf(
      examId: _exam!,
      gradeId: _grade,
      subjectId: _subject,
    );
    if (full == null || !mounted) return;
    _touch(() => _full.text = Numerals.local('$full'));
  }

  /// د پوښتنو نمرې د پاڼې له بشپړې نمرې سره برابروي — **په خپل تناسب**:
  /// تشریحي لا هم تر صحیح/غلط ډېره پاتې کېږي.
  void _spread() {
    final full = _fullMark;
    if (_qs.isEmpty || full <= 0) return;
    final now = [for (final q in _qs) parseInt(q.marks.text) ?? 0];
    final sum = now.fold(0, (a, b) => a + b);
    final want = [
      for (final m in now) sum == 0 ? full / _qs.length : m * full / sum,
    ];
    final out = [for (final w in want) w.floor()];
    var rest = full - out.fold(0, (a, b) => a + b);
    final order = [for (var i = 0; i < want.length; i++) i]
      ..sort((a, b) => (want[b] - out[b]).compareTo(want[a] - out[a]));
    for (final i in order) {
      if (rest <= 0) break;
      out[i]++;
      rest--;
    }
    _touch(() {
      for (final (i, q) in _qs.indexed) {
        q.marks.text = Numerals.local('${out[i]}');
      }
    });
  }

  /// نوې پوښتنه. نمرې او بڼه يې له همدې ډول د وروستۍ پوښتنې اخیستل
  /// کېږي — لس صحیح/غلط جملې باید لس ځله تنظیم نه شي.
  void _add(QuestionType t, {int? at}) {
    final like = _qs.where((q) => q.type == t).lastOrNull;
    final q = _Q(
      PaperQuestion(
        type: t,
        marks:
            parseInt(like?.marks.text ?? '') ??
            (t == QuestionType.essay ? 5 : 1),
        lines: like?.lines ?? 0,
        style: like?.style ?? MarkStyle.bracket,
        columns: like?.columns ?? 0,
        gap: like?.gap ?? 0,
        options: like == null ? const [] : [for (final _ in like.options) ''],
      ),
    );
    _touch(() {
      _qs.insert(at ?? _qs.length, q);
      _open = q;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      q.focus.requestFocus();
      if (at == null && _scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _shift(int i, int by) => _touch(() {
    final q = _qs.removeAt(i);
    _qs.insert(i + by, q);
  });

  void _copy(int i) => _touch(() {
    final q = _Q(_qs[i].value());
    _qs.insert(i + 1, q);
    _open = q;
  });

  void _delete(int i) {
    final q = _qs[i];
    _touch(() {
      _qs.removeAt(i);
      if (_open == q) _open = null;
    });
    // ناڅاپي ړنګول بېرته راګرځي.
    showToast(
      context,
      tr('پوښتنه ړنګه شوه.'),
      actionLabel: tr('بېرته يې راوړه'),
      onAction: () {
        if (mounted) _touch(() => _qs.insert(i.clamp(0, _qs.length), q));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final full = _fullMark;
    final ok = _total == full && full > 0;
    final title = _title.text.trim().isEmpty ? _autoTitle : _title.text;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 24, 10),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: tr('د پاڼو لیست ته'),
                onPressed: _back,
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title.isEmpty ? tr('نوې سوالیه پاڼه') : l.num(title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
              ),
              if (_qs.isNotEmpty) ...[
                Pill(
                  icon: ok ? Icons.check_circle_rounded : Icons.info_rounded,
                  color: ok ? AppColors.success : AppColors.warning,
                  text: tr('{0} له {1} نمرو', [l.num(_total), l.num(full)]),
                ),
                if (!ok)
                  TextButton(
                    onPressed: _spread,
                    child: Text(tr('برابرې يې کړه')),
                  ),
                const SizedBox(width: 10),
                Pill(
                  color: _dirty ? AppColors.warning : AppColors.success,
                  icon: _dirty ? Icons.sync_rounded : Icons.cloud_done_rounded,
                  text: _dirty ? tr('ثبتېږي…') : tr('ثبت شوه'),
                ),
              ],
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _qs.isEmpty ? null : _print,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.modExams,
                ),
                icon: const Icon(Icons.print_rounded, size: 17),
                label: Text(tr('کتنه او چاپ')),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 316, child: _side(l)),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 840),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_qs.isNotEmpty) _paper(p, l),
                          _picker(p),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ═════════════════════════════════════════════════════════
  //  د پاڼې معلومات
  // ═════════════════════════════════════════════════════════

  Widget _side(AppLocale l) {
    Widget drop(
      String label,
      int? value,
      String none,
      List<({int id, String name})> items,
      ValueChanged<int?> onChanged, {
      Key? key,
    }) => LabeledField(
      label: label,
      child: DropdownButtonFormField<int?>(
        key: key,
        initialValue: items.any((x) => x.id == value) ? value : null,
        isExpanded: true,
        items: [
          DropdownMenuItem(child: Text(none)),
          for (final x in items)
            DropdownMenuItem(
              value: x.id,
              child: Text(x.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 0, 24),
      child: Panel(
        icon: Icons.description_rounded,
        color: AppColors.modExams,
        title: tr('د پاڼې معلومات'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            drop(
              tr('ټولګی'),
              _grade,
              tr('هر ټولګی'),
              [for (final g in widget.grades) (id: g.id, name: g.name)],
              (v) {
                _touch(() => _grade = v);
                _loadSubjects().then((_) => _fullFromExam());
              },
            ),
            const SizedBox(height: 13),
            drop(
              tr('کتاب'),
              _subject,
              tr('نه دی ټاکل شوی'),
              [for (final s in _subjects) (id: s.id, name: _bookOf(s))],
              (v) {
                _touch(() => _subject = v);
                _fullFromExam();
              },
              key: ValueKey('$_grade-${_subjects.length}'),
            ),
            const SizedBox(height: 13),
            drop(
              tr('ازموینه'),
              _exam,
              tr('اختیاري'),
              [for (final e in widget.exams) (id: e.id, name: e.name)],
              (v) {
                _touch(() => _exam = v);
                _fullFromExam();
              },
            ),
            const SizedBox(height: 13),
            FieldRow(
              children: [
                LabeledField(
                  label: tr('وخت (دقیقې)'),
                  child: TextBox(
                    controller: _min,
                    number: true,
                    onChanged: (_) => _touch(),
                  ),
                ),
                LabeledField(
                  label: tr('بشپړې نمرې'),
                  child: TextBox(
                    controller: _full,
                    number: true,
                    onChanged: (_) => _touch(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            LabeledField(
              label: tr('سرلیک'),
              child: TextBox(
                controller: _title,
                hint: _autoTitle.isEmpty ? tr('پخپله جوړېږي') : _autoTitle,
                onChanged: (_) => _touch(),
              ),
            ),
            const SizedBox(height: 13),
            LabeledField(
              label: tr('لارښوونه'),
              child: TextBox(
                controller: _hint,
                lines: 2,
                hint: tr('لکه: ټولې پوښتنې حل کړئ'),
                onChanged: (_) => _touch(),
              ),
            ),
            const SizedBox(height: 16),
            LabeledField(
              label: tr('د لیک کچه'),
              child: ChipChoice<double>(
                dense: true,
                value: _opt.size,
                options: [
                  (value: 11, label: tr('وړه'), color: null, icon: null),
                  (value: 12, label: tr('منځنۍ'), color: null, icon: null),
                  (value: 14, label: tr('لویه'), color: null, icon: null),
                ],
                onChanged: (v) => _touch(() => _opt = _opt.copyWith(size: v)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TwoLine(
                    tr('د برخو سرلیکونه'),
                    tr('«لومړۍ برخه — صحیح / غلط»'),
                  ),
                ),
                Switch(
                  value: _opt.sections,
                  activeThumbColor: AppColors.success,
                  onChanged: (v) =>
                      _touch(() => _opt = _opt.copyWith(sections: v)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════
  //  پاڼه
  // ═════════════════════════════════════════════════════════

  Widget _paper(AppPalette p, AppLocale l) {
    final values = [for (final q in _qs) q.value()];
    final sections = paperSections(values);
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: p.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (k, s) in sections.indexed) ...[
            if (_opt.sections) _sectionHead(k, s, p, l),
            for (var i = s.first; i < s.first + s.questions.length; i++)
              _qs[i] == _open
                  ? _editor(i, _qs[i], p, l)
                  : _closed(i, _qs[i], values[i], p, l),
          ],
        ],
      ),
    );
  }

  Widget _sectionHead(int k, PaperSection s, AppPalette p, AppLocale l) =>
      Container(
        margin: EdgeInsets.fromLTRB(6, k == 0 ? 2 : 12, 6, 6),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: p.surfaceAlt,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Text(
              tr('{0} برخه — {1}', [
                k < paperOrdinals.length ? paperOrdinals[k] : l.num(k + 1),
                s.type.label,
              ]),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                sectionHint(s),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ),
            Text(
              l.num(
                marksLabel(s.questions.fold<int>(0, (a, q) => a + q.marks)),
              ),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.inkSoft,
              ),
            ),
          ],
        ),
      );

  Widget _closed(int i, _Q q, PaperQuestion v, AppPalette p, AppLocale l) =>
      _Hover(
        onTap: () {
          setState(() => _open = q);
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => mounted ? q.focus.requestFocus() : null,
          );
        },
        child: _PaperQuestionView(number: i + 1, q: v, size: _opt.size),
      );

  Widget _editor(int i, _Q q, AppPalette p, AppLocale l) {
    final v = q.value();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(
          color: AppColors.modExams.withValues(alpha: 0.55),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                tr('پوښتنه {0}', [l.num(i + 1)]),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              const SizedBox(width: 10),
              PopupMenuButton<QuestionType>(
                tooltip: tr('ډول بدلول — متن پاتې کېږي'),
                position: PopupMenuPosition.under,
                onSelected: (t) => _touch(() => q.type = t),
                itemBuilder: (_) => [
                  for (final t in QuestionType.values)
                    PopupMenuItem(
                      value: t,
                      height: 40,
                      child: Row(
                        children: [
                          Icon(
                            questionIcon(t),
                            size: 17,
                            color: t == q.type ? AppColors.modExams : p.muted,
                          ),
                          const SizedBox(width: 10),
                          Text(t.label, style: const TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Pill(
                      color: AppColors.modExams,
                      icon: questionIcon(q.type),
                      text: q.type.label,
                    ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 20,
                      color: p.muted,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 112,
                child: TextBox(
                  controller: q.marks,
                  number: true,
                  suffix: tr('نمرې'),
                  onChanged: (_) => _touch(),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: tr('پورته يې یوسه'),
                onPressed: i == 0 ? null : () => _shift(i, -1),
                icon: const Icon(Icons.arrow_upward_rounded, size: 17),
              ),
              IconButton(
                tooltip: tr('ښکته يې یوسه'),
                onPressed: i == _qs.length - 1 ? null : () => _shift(i, 1),
                icon: const Icon(Icons.arrow_downward_rounded, size: 17),
              ),
              IconButton(
                tooltip: tr('کاپي يې جوړه کړه'),
                onPressed: () => _copy(i),
                icon: const Icon(Icons.copy_rounded, size: 16),
              ),
              IconButton(
                tooltip: tr('ړنګه يې کړه'),
                onPressed: () => _delete(i),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            key: ObjectKey(q),
            controller: q.text,
            focusNode: q.focus,
            minLines: q.type == QuestionType.essay ? 2 : 1,
            maxLines: 12,
            onChanged: (_) => _touch(q.textChanged),
            decoration: InputDecoration(
              isDense: true,
              hintText: switch (q.type) {
                QuestionType.essay => tr('لکه: د معرب او مبني توپیر بیان کړئ.'),
                QuestionType.choice => tr(
                  'لکه: په لاندې کلمو کې کومه یوه فعل ده؟',
                ),
                QuestionType.blank => tr(
                  'بشپړه جمله ولیکئ: الحمد لله رب العالمین',
                ),
                QuestionType.truefalse => tr('لکه: فاعل تل مرفوع وي.'),
              },
            ),
          ),
          const SizedBox(height: 14),
          switch (q.type) {
            QuestionType.essay => _essay(q, l),
            QuestionType.choice => _choice(q, p, l),
            QuestionType.blank => _blank(q, v, p),
            QuestionType.truefalse => _truefalse(q, p),
          },
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _add(q.type, at: i + 1),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text(tr('بله «{0}»', [q.type.label])),
              ),
              const Spacer(),
              if (v.problem case final String t)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: Text(
                    t,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.warning,
                    ),
                  ),
                ),
              FilledButton.tonal(
                onPressed: () => setState(() => _open = null),
                child: Text(tr('سمه ده')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static ({T value, String label, Color? color, IconData? icon}) _chip<T>(
    T value,
    String label, [
    IconData? icon,
  ]) => (value: value, label: label, color: AppColors.modExams, icon: icon);

  // ── تشریحي: د ځواب ځای ───────────────────────────────────

  Widget _essay(_Q q, AppLocale l) => LabeledField(
    label: tr('ځواب چېرته لیکل کېږي؟'),
    child: Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ChipChoice<int>(
          value: q.ownLines ? -1 : q.lines,
          options: [
            _chip(0, tr('په ځوابیه ورقه کې'), Icons.description_outlined),
            for (final n in _Q.linePresets.skip(1))
              _chip(n, trAs('ځواب', '{0} کرښې', [l.num(n)])),
            _chip(-1, tr('بله شمېره')),
          ],
          onChanged: (v) => _touch(() {
            q.ownLines = v == -1;
            if (v >= 0) q.lines = v;
          }),
        ),
        if (q.ownLines)
          SizedBox(
            width: 116,
            child: TextBox(
              controller: q.customLines,
              number: true,
              autofocus: true,
              suffix: tr('کرښې'),
              onChanged: (t) =>
                  _touch(() => q.lines = (parseInt(t) ?? 0).clamp(0, 500)),
            ),
          ),
      ],
    ),
  );

  // ── څلور ځوابه ────────────────────────────────────────────

  Widget _choice(_Q q, AppPalette p, AppLocale l) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LabeledField(
        label: tr('ځوابونه — پر توري کېکاږئ چې سم ځواب په نښه شي'),
        child: Column(
          children: [
            for (var i = 0; i < q.options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Tooltip(
                      message: tr(
                        'دا سم ځواب دی (یوازې د استاد په کیلي کې ښکاري)',
                      ),
                      child: _LetterDot(
                        letter: paperLetters[i % paperLetters.length],
                        on: q.answer == i,
                        onTap: () =>
                            _touch(() => q.answer = q.answer == i ? null : i),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: TextBox(
                        controller: q.options[i],
                        hint: tr('ځواب {0}', [
                          paperLetters[i % paperLetters.length],
                        ]),
                        onChanged: (_) => _touch(),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      child: q.options.length <= 2
                          ? null
                          : IconButton(
                              tooltip: tr('دا ځواب لرې کړه'),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _touch(() {
                                final c = q.options.removeAt(i);
                                WidgetsBinding.instance.addPostFrameCallback(
                                  (_) => c.dispose(),
                                );
                                if (q.answer == i) {
                                  q.answer = null;
                                } else if ((q.answer ?? -1) > i) {
                                  q.answer = q.answer! - 1;
                                }
                              }),
                              icon: const Icon(Icons.close_rounded, size: 16),
                            ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      Row(
        children: [
          if (q.options.length < paperLetters.length)
            TextButton.icon(
              onPressed: () =>
                  _touch(() => q.options.add(TextEditingController())),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(tr('بل ځواب')),
            ),
          const Spacer(),
          Text(
            tr('په یوه کرښه کې'),
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          const SizedBox(width: 9),
          ChipChoice<int>(
            dense: true,
            value: q.columns,
            options: [
              _chip(0, tr('پخپله')),
              _chip(1, l.num(1)),
              _chip(2, l.num(2)),
              _chip(4, l.num(4)),
            ],
            onChanged: (v) => _touch(() => q.columns = v),
          ),
        ],
      ),
    ],
  );

  // ── خانه خالي ─────────────────────────────────────────────

  Widget _blank(_Q q, PaperQuestion v, AppPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LabeledField(
        label: tr('پر هغه کلمه کېکاږئ چې باید خالي وي'),
        child: v.words.isEmpty
            ? Text(
                tr('لومړی جمله ولیکئ — کلمې يې دلته راځي.'),
                style: TextStyle(fontSize: 12.5, color: p.muted),
              )
            : Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (i, w) in v.words.indexed)
                    _WordChip(
                      word: w,
                      on: q.blanks.contains(i),
                      onTap: () => _touch(
                        () => q.blanks = q.blanks.contains(i)
                            ? [
                                for (final b in q.blanks)
                                  if (b != i) b,
                              ]
                            : ([...q.blanks, i]..sort()),
                      ),
                    ),
                ],
              ),
      ),
      if (v.hasGap) ...[
        const SizedBox(height: 14),
        LabeledField(
          label: tr('پر پاڼه داسې ښکاري'),
          child: Text(
            Numerals.local(v.printed),
            style: TextStyle(
              fontSize: 14.5,
              height: 1.7,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: tr('د خالي ځای اوږدوالی'),
          child: ChipChoice<int>(
            dense: true,
            value: q.gap,
            options: [
              _chip(0, tr('د کلمې په اندازه')),
              _chip(8, tr('لنډ')),
              _chip(16, tr('منځنی')),
              _chip(28, tr('اوږد')),
            ],
            onChanged: (g) => _touch(() => q.gap = g),
          ),
        ),
      ],
    ],
  );

  // ── صحیح / غلط ────────────────────────────────────────────

  Widget _truefalse(_Q q, AppPalette p) => FieldRow(
    children: [
      LabeledField(
        label: tr('شاګرد خپل ځواب چېرته لیکي؟'),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in MarkStyle.values)
              _StyleCard(
                style: s,
                on: q.style == s,
                onTap: () => _touch(() => q.style = s),
              ),
          ],
        ),
      ),
      LabeledField(
        label: tr('سم ځواب (یوازې د استاد په کیلي کې)'),
        child: ChipChoice<int>(
          value: q.answer,
          options: [
            (
              value: 1,
              label: tr('صحیح'),
              color: AppColors.success,
              icon: Icons.check_rounded,
            ),
            (
              value: 0,
              label: tr('غلط'),
              color: AppColors.danger,
              icon: Icons.close_rounded,
            ),
          ],
          onChanged: (v) => _touch(() => q.answer = q.answer == v ? null : v),
        ),
      ),
    ],
  );

  // ═════════════════════════════════════════════════════════
  //  نوې پوښتنه — لومړی ډول
  // ═════════════════════════════════════════════════════════

  Widget _picker(AppPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        _qs.isEmpty
            ? tr('لومړۍ پوښتنه — ډول يې وټاکئ')
            : tr('نوې پوښتنه — ډول يې وټاکئ'),
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
      ),
      const SizedBox(height: 10),
      LayoutBuilder(
        builder: (context, c) {
          final per = c.maxWidth < 620 ? 2 : 4;
          final w = (c.maxWidth - 12 * (per - 1)) / per;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final t in QuestionType.values)
                SizedBox(
                  width: w,
                  child: _TypeCard(type: t, onTap: () => _add(t)),
                ),
            ],
          );
        },
      ),
    ],
  );
}

// ═══════════════════════════════════════════════════════════
//  ټوټې
// ═══════════════════════════════════════════════════════════

class _TypeCard extends StatelessWidget {
  final QuestionType type;
  final VoidCallback onTap;
  const _TypeCard({required this.type, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        side: BorderSide(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.modExams.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  questionIcon(type),
                  size: 18,
                  color: AppColors.modExams,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                type.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 36,
                child: Text(
                  type.hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, height: 1.5, color: p.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تړلې پوښتنه — د موږک لاندې نرمه رڼا: «پر ما کېکاږه».
class _Hover extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _Hover({required this.child, required this.onTap});

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _on = true),
    onExit: (_) => setState(() => _on = false),
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: _on
              ? AppColors.modExams.withValues(alpha: 0.05)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
        child: widget.child,
      ),
    ),
  );
}

/// پوښتنه لکه چې پر پاڼه راځي.
class _PaperQuestionView extends StatelessWidget {
  final int number;
  final PaperQuestion q;
  final double size;
  const _PaperQuestionView({
    required this.number,
    required this.q,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final fs = size + 2;
    final cols = choiceColumns(q);
    final options = [
      for (final (i, o) in q.options.indexed)
        if (o.trim().isNotEmpty) (i, o),
    ];
    final empty = q.text.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '${l.num(number)}.',
                style: TextStyle(
                  fontSize: fs,
                  height: 1.7,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ),
            Expanded(
              child: Text(
                empty ? tr('د پوښتنې متن…') : l.num(q.printed),
                style: TextStyle(
                  fontSize: fs,
                  height: 1.7,
                  color: empty ? p.faint : p.ink,
                ),
              ),
            ),
            if (q.type == QuestionType.truefalse) ...[
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: MarkPlace(style: q.style, size: fs),
              ),
            ],
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '(${l.num(marksLabel(q.marks))})',
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ),
          ],
        ),
        if (q.type == QuestionType.choice && options.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 30, top: 6),
            child: LayoutBuilder(
              builder: (context, c) => Wrap(
                runSpacing: 6,
                children: [
                  for (final (i, o) in options)
                    SizedBox(
                      width: c.maxWidth / cols,
                      child: Row(
                        children: [
                          _LetterDot(
                            letter: paperLetters[i % paperLetters.length],
                            on: false,
                            size: 21,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              l.num(o),
                              style: TextStyle(
                                fontSize: fs - 0.5,
                                color: p.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (q.type == QuestionType.essay && q.lines > 0)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 30, top: 6),
            child: Row(
              children: [
                Expanded(
                  child: CustomPaint(
                    size: const Size(double.infinity, 34),
                    painter: _DotsPainter(p.faint),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  trAs('ځواب', '{0} کرښې', [l.num(q.lines)]),
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ],
            ),
          ),
        if (q.problem case final String t)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 30, top: 3),
            child: Text(
              t,
              style: const TextStyle(fontSize: 11.5, color: AppColors.warning),
            ),
          ),
      ],
    );
  }
}

/// د ځواب کرښې — دوه نقطه‌يي کرښې د نمونې په توګه.
class _DotsPainter extends CustomPainter {
  final Color color;
  const _DotsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final y in [14.0, 32.0]) {
      for (var x = 1.0; x < size.width; x += 4) {
        canvas.drawCircle(Offset(x, y), 0.6, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.color != color;
}

/// د ص / غ ځای — قوس، خانه، یا دوه خانې.
class MarkPlace extends StatelessWidget {
  final MarkStyle style;
  final double size;
  const MarkPlace({super.key, required this.style, this.size = 14});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget square(String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          t,
          style: TextStyle(fontSize: size - 1, color: p.ink),
        ),
        const SizedBox(width: 5),
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            border: Border.all(color: p.ink, width: 1.1),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ],
    );
    return switch (style) {
      MarkStyle.bracket => CustomPaint(
        size: Size(size * 3.4, size * 1.5),
        painter: _BracketPainter(p.ink),
      ),
      MarkStyle.box => Container(
        width: size * 2.5,
        height: size * 1.5,
        decoration: BoxDecoration(
          border: Border.all(color: p.ink, width: 1.1),
          borderRadius: BorderRadius.circular(5),
        ),
      ),
      MarkStyle.tick => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          square(tr('صحیح')),
          const SizedBox(width: 12),
          square(tr('غلط')),
        ],
      ),
    };
  }
}

class _BracketPainter extends CustomPainter {
  final Color color;
  const _BracketPainter(this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.height * 0.26;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.3;
    canvas
      ..drawPath(
        Path()
          ..moveTo(w, 0)
          ..cubicTo(0, s.height * 0.28, 0, s.height * 0.72, w, s.height),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(s.width - w, 0)
          ..cubicTo(
            s.width,
            s.height * 0.28,
            s.width,
            s.height * 0.72,
            s.width - w,
            s.height,
          ),
        paint,
      );
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.color != color;
}

class _StyleCard extends StatelessWidget {
  final MarkStyle style;
  final bool on;
  final VoidCallback onTap;
  const _StyleCard({
    required this.style,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      key: ValueKey('tf-${style.key}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: on ? AppColors.modExams.withValues(alpha: 0.08) : null,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: on ? AppColors.modExams : p.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MarkPlace(style: style, size: 12.5),
            if (style != MarkStyle.tick) ...[
              const SizedBox(width: 9),
              Text(style.label, style: TextStyle(fontSize: 12, color: p.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

class _LetterDot extends StatelessWidget {
  final String letter;
  final bool on;
  final double size;
  final VoidCallback? onTap;
  const _LetterDot({
    required this.letter,
    required this.on,
    this.size = 30,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? AppColors.success : null,
          border: Border.all(color: on ? AppColors.success : p.faint),
        ),
        child: Text(
          letter,
          style: TextStyle(
            fontSize: size * 0.38,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: on ? Colors.white : p.inkSoft,
          ),
        ),
      ),
    );
  }
}

class _WordChip extends StatelessWidget {
  final String word;
  final bool on;
  final VoidCallback onTap;
  const _WordChip({required this.word, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const c = AppColors.modExams;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: on ? c : p.surfaceAlt,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          word,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
            color: on ? Colors.white : p.ink,
          ),
        ),
      ),
    );
  }
}
