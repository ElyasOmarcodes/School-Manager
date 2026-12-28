import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/exam_repository.dart';
import '../subjects/subjects_page.dart' show subjectTitle;
import '../../core/l10n/tr.dart';

/// **نوې ازموینه — لومړی ډول، نور ټول پخپله.**
///
/// ډول چې وټاکل شي، نوم، بشپړه نمره، د بریا حد او ټول مضامین پخپله
/// ډکېږي. مدیر معمولاً یوازې نېټې ګوري او «جوړه کړه» وهي؛ پاتې هر شی
/// «نور تنظیمات» کې دی.
///
/// بېرته راګرځي: د ازموینې `id`.
class ExamFormDialog extends StatefulWidget {
  final ExamRepository exams;
  final AcademicRepository academic;
  final Exam? existing;

  /// مخکې ټاکل شوی ډول — «کلنۍ جوړه کړه» له کوره پاڼې.
  final String? kind;

  const ExamFormDialog({
    super.key,
    required this.exams,
    required this.academic,
    this.existing,
    this.kind,
  });

  @override
  State<ExamFormDialog> createState() => _ExamFormDialogState();
}

class _ExamFormDialogState extends State<ExamFormDialog> {
  final _name = TextEditingController();
  final _full = TextEditingController();
  final _pass = TextEditingController();

  ExamScheme _scheme = ExamScheme.standard;
  AcademicYear? _year;
  bool _madrasa = false;
  List<Grade> _grades = const [];
  final Map<int, List<Subject>> _all = {};

  /// تلواله ټول مضامین ټاکل شوي — مدیر تقریباً تل ټول غواړي.
  final Map<int, Set<int>> _picked = {};

  /// د دې کال هغه ډولونه چې ازموینه يې لا شته.
  final Set<String> _have = {};

  String? _kind;
  late DateTime _from = widget.existing?.startsOn ?? appNow();
  late DateTime _to =
      widget.existing?.endsOn ?? appNow().add(const Duration(days: 7));

  bool _loading = true;
  bool _more = false;
  bool _busy = false;

  /// کارن نوم پخپله لیکلی — بیا يې مه بدلوه.
  bool _ownName = false;
  bool _ownPass = false;
  String? _error;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _name.dispose();
    _full.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final e = widget.existing;
    final scheme = await widget.exams.scheme();
    final year = await widget.academic.currentYear();
    final madrasa = await widget.academic.isMadrasa();
    final chosen = <int, Set<int>>{};
    ExamSubject? sample;
    if (e != null) {
      for (final es in await widget.exams.subjectsOf(e.id)) {
        sample ??= es.examSubject;
        chosen
            .putIfAbsent(es.examSubject.gradeId, () => {})
            .add(es.examSubject.subjectId);
      }
    } else if (year != null) {
      for (final r in await widget.exams.list(academicYearId: year.id)) {
        _have.add(r.exam.examType);
      }
    }
    // یوازې هغه ټولګي چې سږکال بخش لري.
    final byGrade = await widget.academic.gradesWithSections(
      academicYearId: e?.academicYearId,
    );
    final grades = [
      for (final g in byGrade)
        if (g.sections.isNotEmpty || chosen.containsKey(g.grade.id)) g.grade,
    ];
    for (final g in grades) {
      final subs = await widget.academic.subjects(gradeId: g.id);
      _all[g.id] = subs;
      _picked[g.id] = e == null
          ? {for (final s in subs) s.id}
          : (chosen[g.id] ?? {});
    }
    if (!mounted) return;
    setState(() {
      _scheme = scheme;
      _year = year;
      _madrasa = madrasa;
      _grades = grades;
      _loading = false;
      if (e != null) {
        _kind = e.examType;
        _name.text = e.name;
        _ownName = true;
        _ownPass = true;
        final kind = scheme.kindOf(e.examType);
        final full = sample?.fullMark ?? kind.fullMark;
        _full.text = Numerals.local('$full');
        _pass.text = Numerals.local(
          '${sample?.passMark ?? scheme.passMarkFor(full)}',
        );
      }
    });
    if (widget.kind != null) _pickKind(widget.kind!);
  }

  void _pickKind(String key) {
    final k = _scheme.kindOf(key);
    setState(() {
      _kind = key;
      _error = null;
      _full.text = Numerals.local('${k.fullMark}');
      _ownPass = false;
      _autoPass();
      _autoName();
    });
  }

  void _autoPass() {
    if (_ownPass) return;
    final full = parseInt(_full.text) ?? 0;
    _pass.text = Numerals.local('${_scheme.passMarkFor(full)}');
  }

  void _autoName() {
    final key = _kind;
    if (_ownName || key == null) return;
    final k = _scheme.kindOf(key);
    final l = S.of(context).locale;
    final year = _year == null ? '' : ' ${l.num(_year!.label)}';
    _name.text = key == 'monthly'
        ? tr('د {0} میاشتنۍ ازموینه', [context.cal.monthYear(_from)])
        : k.counts
        ? tr('{0} ازموینه{1}', [k.name, year])
        : tr('{0} ازموینه — {1}', [k.name, context.cal.dayMonth(_from)]);
  }

  int get _count => _picked.values.fold(0, (a, s) => a + s.length);
  int get _gradeCount => _picked.values.where((s) => s.isNotEmpty).length;

  Future<void> _save() async {
    final name = _name.text.trim();
    final full = parseInt(_full.text) ?? 0;
    final pass = parseInt(_pass.text) ?? 0;
    final error = _kind == null
        ? tr('لومړی د ازموینې ډول وټاکئ.')
        : name.isEmpty
        ? tr('د ازموینې نوم ولیکئ.')
        : full < 1 || full > 1000
        ? tr('بشپړه نمره باید له ۱ تر ۱۰۰۰ وي.')
        : pass < 0 || pass > full
        ? tr('د بریا نمره تر بشپړې نمرې ډېره نه شي کېدی.')
        : _count == 0
        ? tr('لږ تر لږه یو مضمون وټاکئ.')
        : _isNew && _year == null
        ? tr('لومړی درسي کال جوړ کړئ.')
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    final kind = _scheme.kindOf(_kind!);
    // د دې ازموینې خپله بشپړه نمره = د کال په نمره کې يې ونډه — یوازې
    // که د ډول معیاري نمره بدله شوې نه وي؛ که له ۱۰۰ لیکل کېږي، ونډه يې
    // لا هم ۴۰ ده او پخپله راوړل کېږي.
    final subjects = {
      for (final e in _picked.entries)
        if (e.value.isNotEmpty) e.key: e.value.toList(),
    };
    String? err;
    int id;
    if (widget.existing case final Exam e) {
      id = e.id;
      err = await widget.exams.setSubjects(
        examId: id,
        subjectsByGrade: subjects,
        fullMark: full,
        passMark: pass,
      );
      if (err == null) {
        await widget.exams.update(
          id: id,
          name: name,
          examType: _kind,
          weightPercent: _kind == e.examType ? null : kind.weight,
          startsOn: _from,
          endsOn: _to,
        );
      }
    } else {
      id = await widget.exams.create(
        name: name,
        examType: _kind!,
        academicYearId: _year!.id,
        weightPercent: kind.weight,
        startsOn: _from,
        endsOn: _to,
      );
      err = await widget.exams.setSubjects(
        examId: id,
        subjectsByGrade: subjects,
        fullMark: full,
        passMark: pass,
      );
    }
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final full = parseInt(_full.text);

    return AppDialog(
      icon: Icons.assignment_rounded,
      color: AppColors.modExams,
      title: _isNew ? tr('نوې ازموینه') : tr('د ازموینې سمون'),
      hint: _isNew ? tr('ډول وټاکئ — نوم، نمرې او مضامین پخپله ډکېږي.') : null,
      width: 660,
      saveLabel: _isNew ? tr('جوړه کړه') : tr('ثبت'),
      onSave: _loading || _kind == null ? null : _save,
      busy: _busy,
      error: _error,
      child: _loading
          ? const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                LayoutBuilder(
                  builder: (context, c) {
                    final w = (c.maxWidth - 12) / 2;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final k in _scheme.kinds)
                          SizedBox(
                            width: w,
                            child: _KindCard(
                              kind: k,
                              selected: _kind == k.key,
                              exists: _have.contains(k.key) && k.counts,
                              onTap: () => _pickKind(k.key),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                if (_kind != null) ...[
                  const SizedBox(height: 18),
                  LabeledField(
                    label: tr('د ازموینې نوم'),
                    required: true,
                    child: TextBox(
                      controller: _name,
                      onChanged: (_) => _ownName = true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FieldRow(
                    children: [
                      LabeledField(
                        label: tr('پیل'),
                        child: DateField(
                          value: _from,
                          onChanged: (d) => setState(() {
                            _from = d;
                            if (_to.isBefore(d)) _to = d;
                            _autoName();
                          }),
                        ),
                      ),
                      LabeledField(
                        label: tr('پای'),
                        child: DateField(
                          value: _to,
                          first: _from,
                          onChanged: (d) => setState(() => _to = d),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FieldRow(
                    children: [
                      LabeledField(
                        label: tr('د هر مضمون بشپړه نمره'),
                        child: TextBox(
                          controller: _full,
                          number: true,
                          onChanged: (_) => setState(_autoPass),
                        ),
                      ),
                      LabeledField(
                        label: tr('د بریا نمره'),
                        child: TextBox(
                          controller: _pass,
                          number: true,
                          suffix: full == null
                              ? null
                              : tr('له {0}', [l.num(full)]),
                          onChanged: (_) => _ownPass = true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _subjectsBox(p, l),
                ],
              ],
            ),
    );
  }

  Widget _subjectsBox(AppPalette p, AppLocale l) {
    final all = _all.values.fold(0, (a, s) => a + s.length);
    final what = _madrasa ? tr('درجې') : tr('ټولګي');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.menu_book_rounded, size: 17, color: p.muted),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  _count == all
                      ? tr('ټول {0} او ټول مضامین ({1})', [what, l.num(_count)])
                      : tr('{0} {1} · {2} مضامین', [
                          l.num(_gradeCount),
                          what,
                          l.num(_count),
                        ]),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _more = !_more),
                child: Text(_more ? tr('وتړه') : tr('بدل يې کړه')),
              ),
            ],
          ),
          if (_more) ...[
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    for (final g in _grades) {
                      _picked[g.id] = {for (final s in _all[g.id]!) s.id};
                    }
                  }),
                  child: Text(tr('ټول وټاکه')),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    for (final g in _grades) {
                      _picked[g.id] = {};
                    }
                  }),
                  child: Text(tr('ټول لرې کړه')),
                ),
              ],
            ),
            for (final g in _grades)
              if (_all[g.id]!.isNotEmpty) _gradeRow(g, p),
          ],
        ],
      ),
    );
  }

  Widget _gradeRow(Grade g, AppPalette p) {
    final subs = _all[g.id]!;
    final set = _picked[g.id]!;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 10, end: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(
              () => _picked[g.id] = set.length == subs.length
                  ? {}
                  : {for (final s in subs) s.id},
            ),
            child: Row(
              children: [
                IgnorePointer(
                  child: Checkbox(
                    tristate: true,
                    value: set.isEmpty
                        ? false
                        : set.length == subs.length
                        ? true
                        : null,
                    onChanged: (_) {},
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                Text(
                  g.name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 34, top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in subs)
                  FilterChip(
                    label: Text(
                      subjectTitle(s),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: set.contains(s.id),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      if (!set.remove(s.id)) set.add(s.id);
                    }),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// د ازموینې د ډول کارت: نوم، نمره، او دا چې په کال کې شمېرل کېږي که نه.
class _KindCard extends StatelessWidget {
  final ExamKind kind;
  final bool selected;
  final bool exists;
  final VoidCallback onTap;

  const _KindCard({
    required this.kind,
    required this.selected,
    required this.exists,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    const c = AppColors.modExams;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: selected ? c.withValues(alpha: 0.07) : p.surface,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(
              color: selected ? c : p.line,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 19,
                color: selected ? c : p.faint,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: TwoLine(
                  kind.name,
                  exists
                      ? tr('سږکال يې یوه لا شته')
                      : kind.counts
                      ? tr('د کال په نمره کې شمېرل کېږي')
                      : tr('غیر رسمي — په کال کې نه شمېرل کېږي'),
                ),
              ),
              const SizedBox(width: 6),
              Pill(
                color: selected ? c : p.muted,
                text: tr('{0} نمرې', [l.num(kind.fullMark)]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
