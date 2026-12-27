import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../data/db/database.dart';
import '../../data/repositories/exam_repository.dart';
import '../../widgets/filter_bar.dart';

/// **د ازموینو د پاڼو ګډه فلټر کرښه.**
///
/// د نمرو ثبت او د پایلو کتنه دواړه هماغه پوښتنه لري: «کوم ټولګی،
/// کوم مضمون؟» نو یوه کرښه دواړو ته — که دوه جلا جوړې شوې وای، یوه
/// به ژر له بلې سره توپیر پیدا کړ او کارن به ګیج شو.
///
/// توپیر يې یوازې دا دی چې د پایلو په حالت کې «ټول» هم شته.
class ExamFilterBar extends StatefulWidget {
  final List<Grade> grades;
  final List<Subject> subjects;
  final ResultFilter filter;
  final ValueChanged<ResultFilter> onChanged;

  /// ایا «ټول» اختیار شته؟ د نمرو د ثبت پر مهال نه — یوه نمره یوه
  /// ټاکلې خانه ته ځي.
  final bool allowAll;

  /// د ترتیب او پایلې فلټرونه — یوازې د پایلو په پاڼه کې.
  final bool showSortAndOutcome;

  final bool madrasa;
  final String? countLabel;
  final List<Widget> trailing;

  const ExamFilterBar({
    super.key,
    required this.grades,
    required this.subjects,
    required this.filter,
    required this.onChanged,
    this.allowAll = false,
    this.showSortAndOutcome = false,
    this.madrasa = false,
    this.countLabel,
    this.trailing = const [],
  });

  @override
  State<ExamFilterBar> createState() => _ExamFilterBarState();
}

class _ExamFilterBarState extends State<ExamFilterBar> {
  late final _search = TextEditingController(text: widget.filter.query);
  bool _open = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _grade(int? v) {
    if (v == null && !widget.allowAll) return;
    widget.onChanged(
      v == null
          ? widget.filter.copyWith(
              allGrades: true,
              fallbackSubjectId: widget.subjects.firstOrNull?.id,
            )
          : widget.filter.copyWith(gradeId: v),
    );
  }

  void _subject(int? v) {
    if (v == null && !widget.allowAll) return;
    widget.onChanged(
      v == null
          ? widget.filter.copyWith(
              allSubjects: true,
              fallbackGradeId: widget.grades.firstOrNull?.id,
            )
          : widget.filter.copyWith(subjectId: v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = context.palette;
    final f = widget.filter;
    final grade = widget.madrasa ? 'درجه' : s.grade;
    final active = (f.sort == 'rank' ? 0 : 1) + (f.outcome == 'all' ? 0 : 1);

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilterBar(
            searchController: _search,
            searchHint: 'د شاګرد نوم یا نمبر…',
            searchWidth: 260,
            onSearchChanged: (v) => widget.onChanged(f.copyWith(query: v)),
            primary: [
              QuickFilter<int>(
                label: widget.allowAll
                    ? 'ټولې ${widget.madrasa ? 'درجې' : 'ټولګي'}'
                    : grade,
                icon: Icons.school_rounded,
                value: f.gradeId,
                clearable: widget.allowAll,
                options: [
                  for (final g in widget.grades) (value: g.id, label: g.name),
                ],
                onChanged: _grade,
              ),
              QuickFilter<int>(
                label: widget.allowAll ? 'ټول مضامین' : 'مضمون',
                icon: Icons.menu_book_rounded,
                value: f.subjectId,
                clearable: widget.allowAll,
                options: [
                  for (final x in widget.subjects) (value: x.id, label: x.name),
                ],
                onChanged: _subject,
              ),
            ],
            activeCount: active,
            open: _open,
            onToggle: widget.showSortAndOutcome
                ? () => setState(() => _open = !_open)
                : null,
            countLabel: widget.countLabel,
            actions: widget.trailing,
          ),
          if (widget.showSortAndOutcome)
            FilterSheet(
              open: _open,
              activeCount: active,
              onClear: () =>
                  widget.onChanged(f.copyWith(sort: 'rank', outcome: 'all')),
              children: [
                FilterField(
                  label: 'پایله',
                  child: QuickFilter<String>(
                    label: s.all,
                    expand: true,
                    value: f.outcome == 'all' ? null : f.outcome,
                    options: [
                      (value: 'passed', label: s.passed),
                      (value: 'failed', label: s.failed),
                      (value: 'absent', label: s.absent),
                      (value: 'pending', label: 'نیمګړې نمرې'),
                    ],
                    onChanged: (v) =>
                        widget.onChanged(f.copyWith(outcome: v ?? 'all')),
                  ),
                ),
                FilterField(
                  label: 'ترتیب',
                  child: QuickFilter<String>(
                    label: s.sortByMarks,
                    expand: true,
                    value: f.sort == 'rank' ? null : f.sort,
                    options: [
                      (value: 'name', label: s.sortByName),
                      (value: 'roll', label: 'د حاضرۍ نمبر'),
                    ],
                    onChanged: (v) =>
                        widget.onChanged(f.copyWith(sort: v ?? 'rank')),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// د اکسپورټ تڼۍ — چاپ، کارنامې، او CSV.
///
/// **ولې درې؟** لیست هغه وخت چاپېږي چې پر دیوال ونښلوي؛ کارنامه هر
/// کور ته جلا ځي؛ CSV هغه وخت چې پایلې ایکسل ته ولاړې شي (د معارف
/// ریاست ته لېږل). (PDF فایل د چاپ له کړکۍ راځي.)
class ExportButton extends StatelessWidget {
  final VoidCallback? onCsv;
  final VoidCallback? onPrint;

  /// د هر شاګرد کارنامه، هره پر خپله پاڼه.
  final VoidCallback? onCards;

  const ExportButton({super.key, this.onCsv, this.onPrint, this.onCards});

  static PopupMenuItem<String> _item(String key, IconData icon, String label) =>
      PopupMenuItem(
        value: key,
        child: Row(
          children: [
            Icon(icon, size: 17),
            const SizedBox(width: 10),
            Text(label),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = context.palette;

    return PopupMenuButton<String>(
      tooltip: '',
      enabled: onCsv != null || onPrint != null || onCards != null,
      onSelected: (v) => switch (v) {
        'csv' => onCsv?.call(),
        'cards' => onCards?.call(),
        _ => onPrint?.call(),
      },
      itemBuilder: (_) => [
        if (onPrint != null)
          _item('print', Icons.print_rounded, 'دا لیست چاپ کړه'),
        if (onCards != null)
          _item(
            'cards',
            Icons.assignment_ind_rounded,
            'د هر شاګرد کارنامه چاپ کړه',
          ),
        if (onCsv != null)
          _item('csv', Icons.table_view_rounded, 'CSV — ایکسل ته'),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: p.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.ios_share_rounded, size: 15, color: p.muted),
            const SizedBox(width: 7),
            Text(s.export, style: TextStyle(fontSize: 12.5, color: p.inkSoft)),
          ],
        ),
      ),
    );
  }
}

/// د نمرې رنګ — د سلنې له مخې. یو ځای، چې ټولې پاڼې يې یو شان وښيي.
Color markColor(double percent) {
  if (percent >= 80) return AppColors.success;
  if (percent >= 60) return AppColors.modReports;
  if (percent >= 40) return AppColors.warning;
  return AppColors.danger;
}

/// «۴۵ / ۱۰۰» — د ختیځو شمېرو سره.
String markText(double? obtained, int full, AppLocale locale) {
  if (obtained == null) return '—';
  final v = obtained == obtained.roundToDouble()
      ? obtained.round().toString()
      : obtained.toStringAsFixed(1);
  return '${locale.num(v)} / ${locale.num(full)}';
}

/// د پایلې نوم — په لیست، پروفایل، CSV او کارنامه کې یو شان.
String outcomeLabel(ExamOutcome o) => switch (o) {
  ExamOutcome.none => 'نمرې نشته',
  ExamOutcome.partial => 'نیمګړې',
  ExamOutcome.passed => 'کامیاب',
  ExamOutcome.failed => 'ناکام',
};

Color outcomeColor(ExamOutcome o) => switch (o) {
  ExamOutcome.none => AppColors.modSettings,
  ExamOutcome.partial => AppColors.warning,
  ExamOutcome.passed => AppColors.success,
  ExamOutcome.failed => AppColors.danger,
};

/// د CSV او چاپ لپاره خامه نمره — «36» نه «36.0»؛ «36.5» هماغسې.
String rawMark(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
