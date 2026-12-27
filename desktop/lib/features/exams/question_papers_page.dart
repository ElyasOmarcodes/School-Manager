import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/exam_repository.dart';
import '../../data/repositories/paper_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import 'paper_pdf.dart';

/// **سوالیه پاڼې** — جوړول، ساتل، بیا کارول، چاپول.
class QuestionPapersPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Letterhead head;
  const QuestionPapersPage({
    super.key,
    required this.db,
    required this.session,
    required this.head,
  });

  @override
  State<QuestionPapersPage> createState() => _QuestionPapersPageState();
}

class _QuestionPapersPageState extends State<QuestionPapersPage>
    with LiveReload<QuestionPapersPage> {
  late final _repo = PaperRepository(widget.db);
  final _search = TextEditingController();
  List<PaperRow>? _rows;
  List<Grade> _grades = const [];
  List<Exam> _exams = const [];
  int? _grade;
  int? _exam;
  PaperRow? _editing;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.questionPapers,
      widget.db.subjects,
      widget.db.exams,
    ], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await _repo.list(
      gradeId: _grade,
      examId: _exam,
      query: _search.text,
    );
    final g = await AcademicRepository(widget.db).grades();
    final e = await ExamRepository(widget.db).list();
    if (mounted) {
      setState(() {
        _rows = rows;
        _grades = g;
        _exams = [for (final x in e) x.exam];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (_creating || _editing != null) {
      return PaperEditor(
        db: widget.db,
        session: widget.session,
        head: widget.head,
        row: _editing,
        grades: _grades,
        exams: _exams,
        onBack: () {
          setState(() {
            _creating = false;
            _editing = null;
          });
          _load();
        },
      );
    }

    final l = S.of(context).locale;
    final p = context.palette;
    final canAdd = widget.session.can('exams', Perm.create);
    final canEdit = widget.session.can('exams', Perm.edit);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: 'د پاڼې یا کتاب نوم…',
            primary: [
              QuickFilter<int>(
                label: 'ټول ټولګي',
                icon: Icons.meeting_room_rounded,
                value: _grade,
                options: [
                  for (final g in _grades) (value: g.id, label: g.name),
                ],
                onChanged: (v) {
                  _grade = v;
                  _load();
                },
              ),
              QuickFilter<int>(
                label: 'ټولې ازموینې',
                icon: Icons.assignment_rounded,
                value: _exam,
                options: [for (final e in _exams) (value: e.id, label: e.name)],
                onChanged: (v) {
                  _exam = v;
                  _load();
                },
              ),
            ],
            countLabel: '${l.num(rows.length)} پاڼې',
            actions: [
              if (canAdd)
                FilledButton.icon(
                  onPressed: () => setState(() => _creating = true),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('نوې پاڼه'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<PaperRow>(
              rows: rows,
              emptyIcon: Icons.description_rounded,
              emptyTitle: 'لا هېڅ سوالیه پاڼه نشته',
              emptyHint:
                  'یوه پاڼه جوړه کړئ — راتلونکی کال يې په یوه کېکاږلو بیا کاروئ.',
              onRowTap: canEdit ? (r) => setState(() => _editing = r) : null,
              columns: [
                TableColumn(
                  title: 'پاڼه',
                  flex: 4,
                  cell: (_, r) => TwoLine(r.paper.title, r.examName),
                ),
                TableColumn(
                  title: 'ټولګی او کتاب',
                  flex: 3,
                  cell: (_, r) =>
                      TwoLine(r.gradeName ?? 'هر ټولګی', r.subjectName),
                ),
                TableColumn(
                  title: 'پوښتنې',
                  width: 90,
                  cell: (_, r) => Text(
                    l.num(r.questions.length),
                    style: TextStyle(fontSize: 13, color: p.inkSoft),
                  ),
                ),
                TableColumn(
                  title: 'نمرې',
                  width: 130,
                  cell: (_, r) => Row(
                    children: [
                      Text(
                        '${l.num(r.total)} / ${l.num(r.paper.fullMark)}',
                        style: TextStyle(fontSize: 13, color: p.inkSoft),
                      ),
                      if (!r.balanced) ...[
                        const SizedBox(width: 6),
                        const Tooltip(
                          message:
                              'د پوښتنو نمرې له بشپړې نمرې سره نه برابرېږي',
                          child: Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                TableColumn(
                  title: 'حالت',
                  width: 90,
                  cell: (_, r) => StatusChip(
                    label: r.paper.status == 'ready' ? 'تیاره' : 'مسوده',
                    color: r.paper.status == 'ready'
                        ? AppColors.success
                        : AppColors.modSettings,
                  ),
                ),
                TableColumn(
                  title: 'وروستی بدلون',
                  flex: 2,
                  cell: (_, r) => Text(
                    context.cal.long(r.paper.updatedAt),
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                ),
                TableColumn(
                  title: '',
                  width: 130,
                  cell: (_, r) => Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () => printPaper(row: r, head: widget.head),
                        icon: const Icon(Icons.print_rounded, size: 16),
                        label: const Text(
                          'چاپ',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                      if (canEdit)
                        RowMenu(
                          items: const [
                            (
                              key: 'edit',
                              label: 'سمول',
                              icon: Icons.edit_rounded,
                              danger: false,
                            ),
                            (
                              key: 'copy',
                              label: 'کاپي جوړول',
                              icon: Icons.copy_rounded,
                              danger: false,
                            ),
                            (
                              key: 'delete',
                              label: 'ړنګول',
                              icon: Icons.delete_outline_rounded,
                              danger: true,
                            ),
                          ],
                          onSelected: (k) async {
                            switch (k) {
                              case 'edit':
                                setState(() => _editing = r);
                              case 'copy':
                                await _repo.duplicate(
                                  r.paper.id,
                                  by: widget.session.actor,
                                );
                              case 'delete':
                                final ok = await confirmDialog(
                                  context,
                                  title: '«${r.paper.title}» ړنګه شي؟',
                                  detail: 'ټولې پوښتنې يې هم ورسره ځي.',
                                  yes: 'ړنګه يې کړه',
                                );
                                if (ok) {
                                  await _repo.remove(
                                    r.paper.id,
                                    by: widget.session.actor,
                                  );
                                }
                            }
                          },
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

/// یوه د سمون وړ پوښتنه — کنټرولرونه له خپلې پوښتنې سره ژوند کوي، نو
/// د پوښتنو ځای بدلول لیکل شوی متن نه ګډوي.
class _Q {
  QuestionType type;
  final TextEditingController text;
  final TextEditingController marks;
  final List<TextEditingController> options;
  int lines;

  _Q(PaperQuestion q)
    : type = q.type,
      text = TextEditingController(text: q.text),
      marks = TextEditingController(text: Numerals.toEastern('${q.marks}')),
      options = [
        for (var i = 0; i < 4; i++)
          TextEditingController(text: i < q.options.length ? q.options[i] : ''),
      ],
      lines = q.lines;

  PaperQuestion value() => PaperQuestion(
    type: type,
    text: text.text.trim(),
    marks: parseInt(marks.text) ?? 0,
    options: type == QuestionType.choice
        ? [for (final o in options) o.text.trim()]
        : const [],
    lines: lines,
  );

  void dispose() {
    text.dispose();
    marks.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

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
  late final p0 = widget.row?.paper;
  late int? _id = p0?.id;
  late final _title = TextEditingController(text: p0?.title);
  late final _min = TextEditingController(
    text: Numerals.toEastern('${p0?.minutes ?? 60}'),
  );
  late final _full = TextEditingController(
    text: Numerals.toEastern('${p0?.fullMark ?? 100}'),
  );
  late final _hint = TextEditingController(text: p0?.instructions);
  late int? _grade = p0?.gradeId;
  late int? _subject = p0?.subjectId;
  late int? _exam = p0?.examId;
  late final List<_Q> _qs = [
    for (final q in widget.row?.questions ?? const <PaperQuestion>[]) _Q(q),
  ];
  List<Subject> _subjects = const [];
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  @override
  void dispose() {
    for (final c in [_title, _min, _full, _hint]) {
      c.dispose();
    }
    for (final q in _qs) {
      q.dispose();
    }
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

  void _touch() => setState(() => _dirty = true);

  static String _bookOf(Subject s) =>
      (s.book ?? '').trim().isEmpty ? s.name : s.book!;

  /// تش سرلیک پخپله ډکېږي: «صرف بهایي — درجه اولی».
  String get _autoTitle => [
    ?_subjects.where((s) => s.id == _subject).map(_bookOf).firstOrNull,
    ?widget.grades.where((g) => g.id == _grade).firstOrNull?.name,
    ?widget.exams.where((e) => e.id == _exam).firstOrNull?.name,
  ].join(' — ');

  Future<PaperRow?> _save({String? status}) async {
    final repo = PaperRepository(widget.db);
    final id = await repo.save(
      id: _id,
      title: _title.text.trim().isEmpty ? _autoTitle : _title.text,
      examId: _exam,
      gradeId: _grade,
      subjectId: _subject,
      minutes: parseInt(_min.text) ?? 60,
      fullMark: parseInt(_full.text) ?? 100,
      instructions: _hint.text,
      questions: [for (final q in _qs) q.value()],
      status:
          status ??
          (_total == (parseInt(_full.text) ?? 100) && _qs.isNotEmpty
              ? 'ready'
              : 'draft'),
      by: widget.session.actor,
    );
    _id = id;
    if (mounted) setState(() => _dirty = false);
    return (await repo.list()).where((r) => r.paper.id == id).firstOrNull;
  }

  Future<void> _back() async {
    if (_dirty) {
      final ok = await confirmDialog(
        context,
        title: 'بدلونونه لا نه دي ثبت شوي',
        detail: 'که ووځئ، وروستي بدلونونه ورکېږي.',
        yes: 'پرته له ثبته ووځه',
      );
      if (!ok) return;
    }
    widget.onBack();
  }

  /// د پاتې نمرو وېش — پر ټولو پوښتنو برابر، پاتې لومړنیو ته.
  void _spread() {
    final full = parseInt(_full.text) ?? 100;
    final n = _qs.length;
    if (n == 0) return;
    for (final (i, q) in _qs.indexed) {
      q.marks.text = Numerals.toEastern(
        '${full ~/ n + (i < full % n ? 1 : 0)}',
      );
    }
    _touch();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final full = parseInt(_full.text) ?? 0;
    final ok = _total == full && full > 0;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.line)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'شاته',
                onPressed: _back,
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _title.text.trim().isEmpty
                      ? (_autoTitle.isEmpty ? 'نوې سوالیه پاڼه' : _autoTitle)
                      : _title.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
              ),
              Pill(
                icon: ok
                    ? Icons.check_circle_rounded
                    : Icons.warning_amber_rounded,
                color: ok ? AppColors.success : AppColors.warning,
                text: '${l.num(_total)} له ${l.num(full)} نمرو',
              ),
              if (!ok && _qs.isNotEmpty) ...[
                const SizedBox(width: 6),
                TextButton(
                  onPressed: _spread,
                  child: const Text('برابرې يې ووېشه'),
                ),
              ],
              const SizedBox(width: 14),
              OutlinedButton.icon(
                onPressed: _qs.isEmpty
                    ? null
                    : () async {
                        final r = await _save();
                        if (r != null) {
                          await printPaper(row: r, head: widget.head);
                        }
                      },
                icon: const Icon(Icons.print_rounded, size: 17),
                label: const Text('ثبت او چاپ'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () async {
                  await _save();
                  if (context.mounted) showToast(context, 'پاڼه ثبت شوه.');
                },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('ثبت'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 320,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, 22, 24, 22),
                  child: Panel(
                    icon: Icons.tune_rounded,
                    color: AppColors.modExams,
                    title: 'د پاڼې معلومات',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LabeledField(
                          label: 'ټولګی',
                          child: DropdownButtonFormField<int?>(
                            initialValue: _grade,
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem(child: Text('هر ټولګی')),
                              for (final g in widget.grades)
                                DropdownMenuItem(
                                  value: g.id,
                                  child: Text(g.name),
                                ),
                            ],
                            onChanged: (v) {
                              _grade = v;
                              _dirty = true;
                              _loadSubjects();
                            },
                          ),
                        ),
                        const SizedBox(height: 13),
                        LabeledField(
                          label: 'کتاب',
                          child: DropdownButtonFormField<int?>(
                            key: ValueKey('$_grade-${_subjects.length}'),
                            initialValue: _subject,
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem(
                                child: Text('نه دی ټاکل شوی'),
                              ),
                              for (final s in _subjects)
                                DropdownMenuItem(
                                  value: s.id,
                                  child: Text(
                                    _bookOf(s),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              _subject = v;
                              _touch();
                            },
                          ),
                        ),
                        const SizedBox(height: 13),
                        LabeledField(
                          label: 'ازموینه',
                          child: DropdownButtonFormField<int?>(
                            initialValue: _exam,
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem(child: Text('اختیاري')),
                              for (final e in widget.exams)
                                DropdownMenuItem(
                                  value: e.id,
                                  child: Text(
                                    e.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              _exam = v;
                              _touch();
                            },
                          ),
                        ),
                        const SizedBox(height: 13),
                        FieldRow(
                          children: [
                            LabeledField(
                              label: 'وخت (دقیقې)',
                              child: TextBox(
                                controller: _min,
                                number: true,
                                onChanged: (_) => _touch(),
                              ),
                            ),
                            LabeledField(
                              label: 'بشپړې نمرې',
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
                          label: 'سرلیک',
                          child: TextBox(
                            controller: _title,
                            hint: _autoTitle.isEmpty
                                ? 'پخپله جوړېږي'
                                : _autoTitle,
                            onChanged: (_) => _touch(),
                          ),
                        ),
                        const SizedBox(height: 13),
                        LabeledField(
                          label: 'لارښوونه',
                          child: TextBox(
                            controller: _hint,
                            lines: 2,
                            hint: 'لکه: څلورو پوښتنو ته ځواب ورکړئ',
                            onChanged: (_) => _touch(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, q) in _qs.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _questionCard(i, q, l),
                        ),
                      Panel(
                        icon: Icons.add_circle_rounded,
                        color: AppColors.modExams,
                        title: _qs.isEmpty ? 'لومړۍ پوښتنه' : 'بله پوښتنه',
                        subtitle: 'ډول يې وټاکئ',
                        child: Wrap(
                          spacing: 9,
                          runSpacing: 9,
                          children: [
                            for (final t in QuestionType.values)
                              Tooltip(
                                message: t.hint,
                                child: OutlinedButton(
                                  onPressed: () {
                                    _qs.add(
                                      _Q(
                                        PaperQuestion(
                                          type: t,
                                          lines: t == QuestionType.essay
                                              ? 6
                                              : 2,
                                        ),
                                      ),
                                    );
                                    _touch();
                                  },
                                  child: Text(t.label),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _questionCard(int i, _Q q, AppLocale l) {
    final p = context.palette;
    final hasLines =
        q.type == QuestionType.short ||
        q.type == QuestionType.essay ||
        q.type == QuestionType.translate;
    return Panel(
      key: ObjectKey(q),
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'پوښتنه ${l.num(i + 1)}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              const SizedBox(width: 10),
              Pill(color: AppColors.modExams, text: q.type.label),
              const Spacer(),
              if (hasLines) ...[
                Text(
                  'د ځواب کرښې',
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
                IconButton(
                  tooltip: 'کمې',
                  onPressed: q.lines <= 0
                      ? null
                      : () {
                          q.lines--;
                          _touch();
                        },
                  icon: const Icon(Icons.remove_rounded, size: 16),
                ),
                Text(
                  l.num(q.lines),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                IconButton(
                  tooltip: 'ډېرې',
                  onPressed: q.lines >= 20
                      ? null
                      : () {
                          q.lines++;
                          _touch();
                        },
                  icon: const Icon(Icons.add_rounded, size: 16),
                ),
                const SizedBox(width: 8),
              ],
              SizedBox(
                width: 104,
                child: TextBox(
                  controller: q.marks,
                  number: true,
                  suffix: 'نمرې',
                  onChanged: (_) => _touch(),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'پورته',
                onPressed: i == 0 ? null : () => _shift(i, -1),
                icon: const Icon(Icons.arrow_upward_rounded, size: 17),
              ),
              IconButton(
                tooltip: 'ښکته',
                onPressed: i == _qs.length - 1 ? null : () => _shift(i, 1),
                icon: const Icon(Icons.arrow_downward_rounded, size: 17),
              ),
              IconButton(
                tooltip: 'ړنګول',
                onPressed: () {
                  _qs.removeAt(i);
                  _touch();
                },
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: AppColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextBox(
            controller: q.text,
            lines: 2,
            autofocus: q.text.text.isEmpty && i == _qs.length - 1,
            hint: switch (q.type) {
              QuestionType.blank => 'جمله ولیکئ او پر تش ځای «______» کېږدئ',
              QuestionType.truefalse => 'هغه جمله چې سمه یا غلطه ده',
              QuestionType.translate => 'عربي متن ولیکئ',
              _ => 'د پوښتنې متن',
            },
            onChanged: (_) => _touch(),
          ),
          if (q.type == QuestionType.choice) ...[
            const SizedBox(height: 10),
            FieldRow(
              children: [
                for (final (k, o) in q.options.indexed)
                  TextBox(
                    controller: o,
                    hint: 'ځواب ${['الف', 'ب', 'ج', 'د'][k]}',
                    onChanged: (_) => _touch(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _shift(int i, int by) {
    final q = _qs.removeAt(i);
    _qs.insert(i + by, q);
    _touch();
  }
}
