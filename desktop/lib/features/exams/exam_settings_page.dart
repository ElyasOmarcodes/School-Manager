import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/panel.dart';
import '../../data/repositories/exam_repository.dart';
import '../../core/l10n/tr.dart';

/// **د نمرو طرحه** — کومې ازموینې لرئ، هره څو نمرې، او د بریا حد.
///
/// یو ځل ټاکل کېږي؛ وروسته هره نوې ازموینه خپلې نمرې له دې ځایه اخلي.
/// پخپله ثبتېږي.
class ExamSettingsPage extends StatefulWidget {
  final ExamRepository exams;
  final bool canEdit;

  const ExamSettingsPage({super.key, required this.exams, this.canEdit = true});

  @override
  State<ExamSettingsPage> createState() => _ExamSettingsPageState();
}

class _KindRow {
  final String key;
  final TextEditingController name;
  final TextEditingController full;
  bool counts;
  _KindRow(ExamKind k)
    : key = k.key,
      name = TextEditingController(text: k.name),
      full = TextEditingController(text: Numerals.local('${k.fullMark}')),
      counts = k.counts;

  void dispose() {
    name.dispose();
    full.dispose();
  }
}

class _ExamSettingsPageState extends State<ExamSettingsPage> {
  ExamScheme _scheme = ExamScheme.standard;
  List<_KindRow> _rows = [];
  final _pass = TextEditingController();
  final _top = TextEditingController();

  /// هغه ډولونه چې ازموینه لري — نه ړنګېږي.
  Set<String> _used = {};
  bool _loading = true;
  bool _dirty = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_dirty) unawaited(widget.exams.saveScheme(_scheme));
    for (final r in _rows) {
      r.dispose();
    }
    _pass.dispose();
    _top.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final scheme = await widget.exams.scheme();
    final used = {for (final e in await widget.exams.list()) e.exam.examType};
    if (!mounted) return;
    setState(() {
      _used = used;
      _show(scheme);
      _loading = false;
    });
  }

  void _show(ExamScheme s) {
    _scheme = s;
    for (final r in _rows) {
      r.dispose();
    }
    _rows = [for (final k in s.kinds) _KindRow(k)];
    _pass.text = Numerals.local('${s.passPercent}');
    _top.text = Numerals.local('${s.topPercent}');
  }

  /// ناسمه یا تشه خانه پخوانی ارزښت ساتي — نیمه لیکل شوې شمېره طرحه نه
  /// ماتوي.
  void _changed() {
    int num(TextEditingController c, int old, int max) {
      final v = parseInt(c.text);
      return v == null || v < 1 || v > max ? old : v;
    }

    setState(() {
      _scheme = ExamScheme(
        kinds: [
          for (final r in _rows)
            ExamKind(
              key: r.key,
              name: r.name.text.trim().isEmpty
                  ? _scheme.kindOf(r.key).name
                  : r.name.text.trim(),
              fullMark: num(r.full, _scheme.kindOf(r.key).fullMark, 1000),
              counts: r.counts,
            ),
        ],
        passPercent: num(_pass, _scheme.passPercent, 100),
        topPercent: num(_top, _scheme.topPercent, 100),
      );
      _dirty = true;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      await widget.exams.saveScheme(_scheme);
      if (mounted) setState(() => _dirty = false);
    });
  }

  void _add() {
    _rows.add(
      _KindRow(
        ExamKind(key: _scheme.nextKey(), name: tr('نوې ازموینه'), fullMark: 20),
      ),
    );
    _changed();
  }

  void _remove(_KindRow r) {
    _rows.remove(r);
    WidgetsBinding.instance.addPostFrameCallback((_) => r.dispose());
    _changed();
  }

  Future<void> _reset() async {
    final ok = await confirmDialog(
      context,
      title: tr('معیاري طرحې ته بېرته ولاړ شو؟'),
      detail: tr(
        'څلورنیم‌میاشتنۍ ۴۰ + کلنۍ ۶۰ = ۱۰۰، د بریا حد ۴۰٪. لیکل شوې نمرې نه بدلېږي.',
      ),
      yes: tr('هو، بېرته يې راوړه'),
      danger: false,
      icon: Icons.restart_alt_rounded,
    );
    if (!ok || !mounted) return;
    setState(
      () => _show(
        ExamScheme(
          kinds: [
            ...ExamScheme.standard.kinds,
            // هغه خپل ډولونه چې ازموینې لري، پاتې کېږي.
            for (final k in _scheme.kinds)
              if (!k.isBuiltIn && _used.contains(k.key))
                k.copyWith(counts: false),
          ],
        ),
      ),
    );
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final p = context.palette;
    final l = S.of(context).locale;
    final total = _scheme.yearTotal;
    final sum = _scheme.counted
        .map((k) => '${k.name} ${l.num(k.fullMark)}')
        .join(' + ');
    final ok = total == 100;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
      children: [
        Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: AbsorbPointer(
              absorbing: !widget.canEdit,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Panel(
                    title: tr('د ازموینو ډولونه او نمرې'),
                    subtitle: tr(
                      'هره نوې ازموینه خپله بشپړه نمره له دې ځایه اخلي.',
                    ),
                    icon: Icons.assignment_rounded,
                    color: AppColors.modExams,
                    actions: [
                      Pill(
                        color: _dirty ? AppColors.warning : AppColors.success,
                        icon: _dirty
                            ? Icons.sync_rounded
                            : Icons.cloud_done_rounded,
                        text: _dirty ? tr('ثبتېږي…') : tr('پخپله ثبتېږي'),
                      ),
                    ],
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(p),
                        for (final r in _rows) _kindRow(r, p),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: _add,
                              icon: const Icon(Icons.add_rounded, size: 17),
                              label: Text(tr('بل ډول زیات کړه')),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: _reset,
                              icon: const Icon(
                                Icons.restart_alt_rounded,
                                size: 17,
                              ),
                              label: Text(tr('معیاري طرحه (۴۰ + ۶۰)')),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _totalBar(ok, total, sum, l, p),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Panel(
                    title: tr('کامیاب، ناکام او ممتاز'),
                    icon: Icons.rule_rounded,
                    color: AppColors.success,
                    child: FieldRow(
                      children: [
                        LabeledField(
                          label: tr('د بریا حد (سلنه)'),
                          help: [
                            for (final k in _scheme.counted)
                              tr('په {0} کې {1}', [
                                l.num(k.fullMark),
                                l.num(_scheme.passMarkFor(k.fullMark)),
                              ]),
                          ].join(tr('، ')),
                          child: TextBox(
                            controller: _pass,
                            number: true,
                            suffix: tr('٪'),
                            onChanged: (_) => _changed(),
                          ),
                        ),
                        LabeledField(
                          label: tr('ممتاز له کومې سلنې پیلېږي؟'),
                          help: tr('او هېڅ مضمون يې ناکام نه وي'),
                          child: TextBox(
                            controller: _top,
                            number: true,
                            suffix: tr('٪'),
                            onChanged: (_) => _changed(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr(
                      'د طرحې بدلون یوازې پر هغو ازموینو پلی کېږي چې لا هېڅ نمره نه لري. د لیکل شویو نمرو ازموینه د خپل «سمون» له لارې بدلېږي.',
                    ),
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _header(AppPalette p) {
    final style = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: p.muted,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(tr('د ازموینې ډول'), style: style)),
          const SizedBox(width: 12),
          SizedBox(width: 130, child: Text(tr('بشپړه نمره'), style: style)),
          SizedBox(
            width: 210,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 16),
              child: Text(tr('د کال په نمره کې شمېرل کېږي؟'), style: style),
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  Widget _kindRow(_KindRow r, AppPalette p) {
    final builtIn = ExamScheme.standard.kinds.any((k) => k.key == r.key);
    final locked = _used.contains(r.key);
    return Padding(
      key: ValueKey(r.key),
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: TextBox(controller: r.name, onChanged: (_) => _changed()),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 130,
            child: TextBox(
              controller: r.full,
              number: true,
              suffix: tr('نمرې'),
              onChanged: (_) => _changed(),
            ),
          ),
          SizedBox(
            width: 210,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: Row(
                children: [
                  Switch(
                    value: r.counts,
                    activeThumbColor: AppColors.success,
                    onChanged: (v) {
                      r.counts = v;
                      _changed();
                    },
                  ),
                  const SizedBox(width: 8),
                  Text(
                    r.counts ? tr('هو') : tr('نه — غیر رسمي'),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: r.counts ? p.ink : p.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: builtIn
                ? null
                : IconButton(
                    tooltip: locked
                        ? tr('دا ډول ازموینې لري — ړنګېدی نه شي')
                        : tr('ړنګ يې کړه'),
                    onPressed: locked ? null : () => _remove(r),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    color: AppColors.danger,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _totalBar(bool ok, int total, String sum, AppLocale l, AppPalette p) {
    final c = ok ? AppColors.success : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: c.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.info_rounded,
            size: 18,
            color: c,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              sum.isEmpty
                  ? tr('هېڅ ازموینه د کال په نمره کې نه شمېرل کېږي.')
                  : tr('د کال نمره: {0} = {1}{2}', [
                      sum,
                      l.num(total),
                      ok ? '' : tr(' — معمولاً باید ۱۰۰ وي'),
                    ]),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
