import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../data/repositories/exam_repository.dart';
import '../../widgets/filter_bar.dart';
import '../../core/l10n/tr.dart';

/// د پایلې فلټرونه — د ټولې ازموینې، ټولګي او مضمون لپاره یو شان.
List<({String value, String label})> get outcomeOptions => [
  (value: 'passed', label: tr('کامیاب')),
  (value: 'failed', label: tr('ناکام')),
  (value: 'top', label: tr('ممتاز')),
  (value: 'first3', label: tr('لومړي درې')),
  (value: 'absent', label: tr('غیرحاضر')),
  (value: 'pending', label: tr('نمرې يې نیمګړې دي')),
];

List<({String value, String label})> get _sorts => [
  (value: 'rank', label: tr('لوړه نمره')),
  (value: 'roll', label: tr('د حاضرۍ نمبر')),
  (value: 'name', label: tr('د نوم له مخې')),
];

/// **د پایلو فلټر کرښه — په هره کچه هماغه یوه.**
///
/// لټون + د ځای فلټر (ټولګی، که پکار وي) + پایله؛ مضمون، د نمرې شرط او
/// ترتیب په «پرمختللي فلټرونه» کې. کارن يې یو ځل زده کوي او هر ځای يې
/// پېژني.
class ResultFilterBar extends StatefulWidget {
  final ResultFilter filter;
  final ValueChanged<ResultFilter> onChanged;

  /// ټولګي — تش = د ټولګي فلټر نه ښکاري (موږ لا د یوه ټولګي دننه یو).
  final List<({int value, String label})> sections;
  final List<({int value, String label})> subjects;
  final bool madrasa;
  final String defaultSort;

  /// د یوه مضمون بشپړه نمره — د «۳۰ او پورته» لپاره. `null` = سلنه.
  final int? fullMark;
  final String? countLabel;
  final List<Widget> actions;

  const ResultFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
    this.sections = const [],
    this.subjects = const [],
    this.madrasa = false,
    this.defaultSort = 'rank',
    this.fullMark,
    this.countLabel,
    this.actions = const [],
  });

  @override
  State<ResultFilterBar> createState() => _ResultFilterBarState();
}

class _ResultFilterBarState extends State<ResultFilterBar> {
  late final _search = TextEditingController(text: widget.filter.query);
  bool _open = false;

  @override
  void didUpdateWidget(ResultFilterBar old) {
    super.didUpdateWidget(old);
    // «ټول پاک کړه» له بهره هم راځي.
    if (widget.filter.query != _search.text) _search.text = widget.filter.query;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.filter;
    final active =
        (f.sort == widget.defaultSort ? 0 : 1) +
        (f.mark == null ? 0 : 1) +
        (widget.subjects.isNotEmpty && f.subjectId != null ? 1 : 0);
    final sorts = [
      for (final o in _sorts)
        if (o.value != widget.defaultSort) o,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          searchController: _search,
          searchHint: tr('د شاګرد نوم یا نمبر…'),
          searchWidth: 240,
          onSearchChanged: (v) => widget.onChanged(f.copyWith(query: v)),
          primary: [
            if (widget.sections.isNotEmpty)
              QuickFilter<int>(
                label: widget.madrasa ? tr('ټولې درجې') : tr('ټول ټولګي'),
                icon: Icons.school_rounded,
                value: f.sectionId,
                options: widget.sections,
                onChanged: (v) => widget.onChanged(
                  // د بل ټولګي مضمون په نوي ټولګي کې ښايي نه وي.
                  f.copyWith(sectionId: () => v, subjectId: () => null),
                ),
              ),
            QuickFilter<String>(
              label: tr('ټولې پایلې'),
              icon: Icons.rule_rounded,
              value: f.outcome == 'all' ? null : f.outcome,
              options: outcomeOptions,
              onChanged: (v) =>
                  widget.onChanged(f.copyWith(outcome: v ?? 'all')),
            ),
          ],
          activeCount: active,
          open: _open,
          onToggle: () => setState(() => _open = !_open),
          countLabel: widget.countLabel,
          actions: widget.actions,
        ),
        FilterSheet(
          open: _open,
          activeCount: active,
          onClear: () => widget.onChanged(
            ResultFilter(
              gradeId: f.gradeId,
              sectionId: f.sectionId,
              subjectId: widget.subjects.isEmpty ? f.subjectId : null,
              query: f.query,
              outcome: f.outcome,
              sort: widget.defaultSort,
            ),
          ),
          children: [
            if (widget.subjects.isNotEmpty)
              FilterField(
                label: tr('مضمون'),
                child: QuickFilter<int>(
                  label: tr('ټول مضامین'),
                  expand: true,
                  value: f.subjectId,
                  options: widget.subjects,
                  onChanged: (v) => widget.onChanged(
                    f.copyWith(subjectId: () => v, mark: () => null),
                  ),
                ),
              ),
            MarkTestField(
              value: f.mark,
              fullMark: widget.fullMark,
              onChanged: (t) => widget.onChanged(f.copyWith(mark: () => t)),
            ),
            FilterField(
              label: tr('ترتیب'),
              child: QuickFilter<String>(
                label: _sorts
                    .firstWhere((o) => o.value == widget.defaultSort)
                    .label,
                expand: true,
                value: f.sort == widget.defaultSort ? null : f.sort,
                options: sorts,
                onChanged: (v) =>
                    widget.onChanged(f.copyWith(sort: v ?? widget.defaultSort)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// **د نمرې شرط** — «۳۰ او پورته»، «۲۰ او ټیټ»، «مساوي»، «له – تر».
///
/// لومړی شرط ټاکل کېږي، بیا د شمېرې خانه راځي — تشه خانه چې څوک نه
/// پوهېږي څه پکې ولیکي، نه ښکاري.
class MarkTestField extends StatefulWidget {
  final MarkTest? value;
  final int? fullMark;
  final ValueChanged<MarkTest?> onChanged;

  const MarkTestField({
    super.key,
    required this.value,
    required this.onChanged,
    this.fullMark,
  });

  @override
  State<MarkTestField> createState() => _MarkTestFieldState();
}

class _MarkTestFieldState extends State<MarkTestField> {
  late MarkOp? _op = widget.value?.op;
  late final _a = TextEditingController(text: _text(widget.value?.a));
  late final _b = TextEditingController(
    text: widget.value?.op == MarkOp.between ? _text(widget.value?.b) : '',
  );

  static String _text(double? v) => v == null ? '' : Numerals.local(rawMark(v));

  @override
  void didUpdateWidget(MarkTestField old) {
    super.didUpdateWidget(old);
    if (widget.value == null && old.value != null) {
      _op = null;
      _a.clear();
      _b.clear();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _emit() {
    final a = double.tryParse(Numerals.toLatin(_a.text));
    final b = double.tryParse(Numerals.toLatin(_b.text));
    final op = _op;
    final ready =
        op != null && a != null && (op != MarkOp.between || b != null);
    widget.onChanged(ready ? MarkTest(op, a, b ?? 0) : null);
  }

  Widget _box(TextEditingController c, String hint) => SizedBox(
    width: 74,
    child: TextBox(
      controller: c,
      hint: hint,
      number: true,
      autofocus: c == _a,
      onChanged: (_) => _emit(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final full = widget.fullMark;
    return FilterField(
      label: full == null
          ? tr('اوسط سلنه (٪)')
          : tr('نمره (له {0})', [locale.num(full)]),
      width: _op == null
          ? 208
          : _op == MarkOp.between
          ? 340
          : 250,
      child: Row(
        children: [
          Expanded(
            child: QuickFilter<MarkOp>(
              label: tr('هره نمره'),
              expand: true,
              value: _op,
              options: [
                (value: MarkOp.atLeast, label: tr('دومره او پورته')),
                (value: MarkOp.atMost, label: tr('دومره او ټیټ')),
                (value: MarkOp.equal, label: tr('مساوي له')),
                (value: MarkOp.between, label: tr('له … تر …')),
              ],
              onChanged: (v) {
                setState(() => _op = v);
                _emit();
              },
            ),
          ),
          if (_op != null) ...[
            const SizedBox(width: 8),
            _box(_a, locale.num(full == null ? 50 : full ~/ 2)),
          ],
          if (_op == MarkOp.between) ...[
            const SizedBox(width: 8),
            _box(_b, locale.num(full ?? 100)),
          ],
        ],
      ),
    );
  }
}

/// **د شمېرو کرښه چې فلټر هم ده**: پر «ناکام ۵» کېکاږه ← یوازې هغه پنځه.
class OutcomeTiles extends StatelessWidget {
  final ExamStats stats;
  final String outcome;
  final ValueChanged<String> onPick;

  /// اوسط په نمرو («۲۸٫۵ له ۴۰») — د مضمون په کچه؛ که نه، سلنه.
  final int? fullMark;

  const OutcomeTiles({
    super.key,
    required this.stats,
    required this.outcome,
    required this.onPick,
    this.fullMark,
  });

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    Widget tile(String key, IconData icon, Color color, int n, String label) =>
        StatTile(
          icon: icon,
          color: color,
          value: l.num(n),
          label: label,
          selected: outcome == key && key != 'all',
          onTap: () => onPick(outcome == key ? 'all' : key),
        );
    final full = fullMark;
    return StatRow(
      children: [
        tile(
          'all',
          Icons.groups_rounded,
          AppColors.modExams,
          stats.total,
          tr('ټول شاګردان'),
        ),
        tile(
          'passed',
          Icons.check_circle_rounded,
          AppColors.success,
          stats.passed,
          tr('کامیاب'),
        ),
        tile(
          'failed',
          Icons.cancel_rounded,
          AppColors.danger,
          stats.failed,
          tr('ناکام'),
        ),
        tile('top', Icons.emoji_events_rounded, gold, stats.top, tr('ممتاز')),
        tile(
          'pending',
          Icons.hourglass_bottom_rounded,
          AppColors.warning,
          stats.pending,
          tr('نمرې نیمګړې'),
        ),
        StatTile(
          icon: Icons.donut_large_rounded,
          color: AppColors.modReports,
          value: !stats.hasMarks
              ? '—'
              : full == null
              ? tr('{0}٪', [l.num(stats.average.round())])
              : l.num(rawMark(_one(stats.average * full / 100))),
          label: full == null ? tr('اوسط') : tr('اوسط له {0}', [l.num(full)]),
        ),
      ],
    );
  }

  static double _one(double v) => (v * 10).round() / 10;
}

const gold = Color(0xFFD4A017);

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
          _item('print', Icons.print_rounded, tr('دا لیست چاپ کړه')),
        if (onCards != null)
          _item(
            'cards',
            Icons.assignment_ind_rounded,
            tr('د هر شاګرد کارنامه چاپ کړه'),
          ),
        if (onCsv != null)
          _item('csv', Icons.table_view_rounded, tr('CSV — ایکسل ته')),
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

/// د درجې نښه — لومړي درې سره زر، سپین زر، مس؛ نور خړ.
class RankBadge extends StatelessWidget {
  final int rank;
  final double size;
  const RankBadge(this.rank, {super.key, this.size = 28});

  static const _medals = [gold, Color(0xFF8E95AB), Color(0xFFB87333)];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (rank == 0) {
      return SizedBox(
        width: size,
        child: Text(
          '—',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.faint),
        ),
      );
    }
    final medal = rank <= 3 ? _medals[rank - 1] : null;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: medal == null
          ? null
          : BoxDecoration(
              color: medal.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: medal.withValues(alpha: 0.45)),
            ),
      child: Text(
        S.of(context).locale.num(rank),
        style: AppTheme.tabular(
          TextStyle(
            fontSize: size * 0.43,
            fontWeight: FontWeight.w800,
            color: medal ?? p.muted,
          ),
        ),
      ),
    );
  }
}

/// د نمرو د ثبت پرمختګ — یوه نرۍ کرښه له شمېرو سره.
class MarkProgress extends StatelessWidget {
  final int marked;
  final int expected;
  const MarkProgress({super.key, required this.marked, required this.expected});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final done = expected > 0 && marked >= expected;
    final v = expected == 0 ? 0.0 : (marked / expected).clamp(0.0, 1.0);
    final color = done
        ? AppColors.success
        : marked == 0
        ? p.faint
        : AppColors.warning;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                done
                    ? tr('ټولې نمرې ثبت شوې')
                    : marked == 0
                    ? tr('نمرې لا نه دي پیل شوې')
                    : tr('{0} له {1} نمرو ثبت شوې', [
                        l.num(marked),
                        l.num(expected),
                      ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ),
            Text(
              tr('{0}٪', [l.num((v * 100).floor())]),
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: v,
            minHeight: 5,
            backgroundColor: p.surfaceAlt,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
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
String markText(double? obtained, int full, AppLocale locale) =>
    obtained == null
    ? '—'
    : '${locale.num(rawMark(obtained))} / ${locale.num(full)}';

/// د پایلې نوم — په لیست، پروفایل، CSV او کارنامه کې یو شان.
String outcomeLabel(ExamOutcome o) => switch (o) {
  ExamOutcome.none => tr('نمرې نشته'),
  ExamOutcome.partial => tr('نیمګړې'),
  ExamOutcome.passed => tr('کامیاب'),
  ExamOutcome.failed => tr('ناکام'),
};

Color outcomeColor(ExamOutcome o) => switch (o) {
  ExamOutcome.none => AppColors.modSettings,
  ExamOutcome.partial => AppColors.warning,
  ExamOutcome.passed => AppColors.success,
  ExamOutcome.failed => AppColors.danger,
};

/// د CSV او چاپ لپاره خامه نمره — «36» نه «36.0»؛ «36.5» هماغسې.
String rawMark(double v) {
  final r = (v * 10).round() / 10;
  return r == r.roundToDouble() ? '${r.round()}' : r.toStringAsFixed(1);
}
