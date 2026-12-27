import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/year_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// رنګ او نښه د برخلیک لپاره — هر ځای یو شان.
(Color, IconData) outcomeLook(YearOutcome o) => switch (o) {
  YearOutcome.promoted => (AppColors.success, Icons.arrow_upward_rounded),
  YearOutcome.repeated => (AppColors.warning, Icons.replay_rounded),
  YearOutcome.graduated => (AppColors.primary, Icons.school_rounded),
  YearOutcome.left => (AppColors.danger, Icons.logout_rounded),
};

/// **درسي کالونه او ارتقا.**
class YearsPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final String? databasePath;

  const YearsPage({
    super.key,
    required this.db,
    required this.session,
    this.databasePath,
  });

  @override
  State<YearsPage> createState() => _YearsPageState();
}

class _YearsPageState extends State<YearsPage> with LiveReload<YearsPage> {
  late final _repo = YearRepository(widget.db);
  List<YearRow>? _years;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.academicYears,
      widget.db.enrollments,
      widget.db.sections,
    ], _load);
  }

  Future<void> _load() async {
    final y = await _repo.years();
    if (mounted) setState(() => _years = y);
  }

  Future<void> _edit(YearRow row) async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          _YearDialog(repo: _repo, year: row.year, session: widget.session),
    );
  }

  @override
  Widget build(BuildContext context) {
    final years = _years;
    if (years == null) return const Center(child: CircularProgressIndicator());
    if (_closing) {
      return _RolloverView(
        repo: _repo,
        session: widget.session,
        databasePath: widget.databasePath,
        onBack: () => setState(() => _closing = false),
        onDone: () {
          setState(() => _closing = false);
          _load();
        },
      );
    }

    final p = context.palette;
    final l = S.of(context).locale;
    final cal = context.cal;
    final current = years.where((y) => y.year.isCurrent).firstOrNull;
    final past = years.where((y) => !y.year.isCurrent).toList();
    final canEdit = widget.session.can('classes', Perm.edit);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (current != null)
            FadeSlideIn(
              child: Panel(
                icon: Icons.today_rounded,
                color: AppColors.modClasses,
                title: tr('روان درسي کال'),
                actions: [
                  if (canEdit) ...[
                    OutlinedButton.icon(
                      onPressed: () => _edit(current),
                      icon: const Icon(Icons.edit_rounded, size: 16),
                      label: Text(tr('سمول')),
                    ),
                    const SizedBox(width: 9),
                    FilledButton.icon(
                      onPressed: () => setState(() => _closing = true),
                      icon: const Icon(Icons.upgrade_rounded, size: 18),
                      label: Text(tr('کال تړل او ارتقا')),
                    ),
                  ],
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          l.num(current.year.label),
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          cal.range(current.year.startsOn, current.year.endsOn),
                          style: TextStyle(fontSize: 13.5, color: p.muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _YearBar(year: current.year),
                    const SizedBox(height: 16),
                    StatRow(
                      children: [
                        StatTile(
                          icon: Icons.groups_rounded,
                          color: AppColors.modStudents,
                          value: l.num(current.students),
                          label: tr('شاګردان'),
                        ),
                        StatTile(
                          icon: Icons.meeting_room_rounded,
                          color: AppColors.modClasses,
                          value: l.num(current.sections),
                          label: tr('ټولګي او جزونه'),
                        ),
                        StatTile(
                          icon: Icons.assignment_rounded,
                          color: AppColors.modExams,
                          value: l.num(current.exams),
                          label: tr('ازموینې'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          FadeSlideIn(
            delay: AppMotion.staggerFor(2),
            child: Panel(
              icon: Icons.history_rounded,
              color: AppColors.modSettings,
              title: tr('تېر کالونه'),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: past.isEmpty
                  ? EmptyState(
                      icon: Icons.history_rounded,
                      text: tr('لا هېڅ کال نه دی تړل شوی'),
                      hint: tr('کله چې کال وتړئ، پایله به يې دلته پاتې شي.'),
                    )
                  : Column(
                      children: [
                        for (final y in past)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 90,
                                  child: Text(
                                    l.num(y.year.label),
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: p.ink,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    tr('{0} · {1} شاګردان', [
                                      cal.range(y.year.startsOn, y.year.endsOn),
                                      l.num(y.students),
                                    ]),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: p.muted,
                                    ),
                                  ),
                                ),
                                for (final (o, n) in [
                                  (YearOutcome.promoted, y.promoted),
                                  (YearOutcome.repeated, y.repeated),
                                  (YearOutcome.graduated, y.graduated),
                                  (YearOutcome.left, y.left),
                                ])
                                  if (n > 0) ...[
                                    Pill(
                                      icon: outcomeLook(o).$2,
                                      color: outcomeLook(o).$1,
                                      text: '${o.label} ${l.num(n)}',
                                    ),
                                    const SizedBox(width: 7),
                                  ],
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// د کال پرمختګ — څومره تېر شوی.
class _YearBar extends StatelessWidget {
  final AcademicYear year;
  const _YearBar({required this.year});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final all = year.endsOn.difference(year.startsOn).inDays;
    final done = appNow().difference(year.startsOn).inDays.clamp(0, all);
    final left = all - done;
    final over = appNow().isAfter(year.endsOn);
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: all == 0 ? 0 : done / all,
              minHeight: 9,
              backgroundColor: p.surfaceAlt,
              valueColor: AlwaysStoppedAnimation(
                over ? AppColors.warning : AppColors.modClasses,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          over
              ? tr('کال پای ته رسېدلی — اوس يې تړلی شئ')
              : tr('{0} پاتې', [l.days(left)]),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: over ? AppColors.warning : p.inkSoft,
          ),
        ),
      ],
    );
  }
}

class _YearDialog extends StatefulWidget {
  final YearRepository repo;
  final AcademicYear year;
  final Session session;
  const _YearDialog({
    required this.repo,
    required this.year,
    required this.session,
  });

  @override
  State<_YearDialog> createState() => _YearDialogState();
}

class _YearDialogState extends State<_YearDialog> {
  late final _label = TextEditingController(
    text: Numerals.local(widget.year.label),
  );
  late DateTime _from = widget.year.startsOn;
  late DateTime _to = widget.year.endsOn;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_label.text.trim().isEmpty) {
      return setState(() => _error = tr('د کال نوم ولیکئ.'));
    }
    if (!_to.isAfter(_from)) {
      return setState(() => _error = tr('پای باید له پیله وروسته وي.'));
    }
    await widget.repo.updateYear(
      id: widget.year.id,
      label: Numerals.toLatin(_label.text),
      startsOn: _from,
      endsOn: _to,
      by: widget.session.actor,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: Icons.edit_calendar_rounded,
    color: AppColors.modClasses,
    title: tr('روان کال سمول'),
    onSave: _save,
    error: _error,
    child: _YearFields(
      label: _label,
      from: _from,
      to: _to,
      onFrom: (d) => setState(() => _from = d),
      onTo: (d) => setState(() => _to = d),
    ),
  );
}

class _YearFields extends StatelessWidget {
  final TextEditingController label;
  final DateTime from;
  final DateTime to;
  final ValueChanged<DateTime> onFrom;
  final ValueChanged<DateTime> onTo;
  const _YearFields({
    required this.label,
    required this.from,
    required this.to,
    required this.onFrom,
    required this.onTo,
  });

  @override
  Widget build(BuildContext context) => FieldRow(
    children: [
      LabeledField(
        label: tr('د کال نوم'),
        required: true,
        child: TextBox(controller: label, hint: tr('لکه ۱۴۰۶')),
      ),
      LabeledField(
        label: tr('پیل'),
        required: true,
        child: DateField(value: from, onChanged: onFrom),
      ),
      LabeledField(
        label: tr('پای'),
        required: true,
        child: DateField(value: to, onChanged: onTo),
      ),
    ],
  );
}

// ═══════════════════════════════════════════════════════════
//  د کال تړل — درې ښکاره ګامونه په یوه پاڼه کې
// ═══════════════════════════════════════════════════════════

class _RolloverView extends StatefulWidget {
  final YearRepository repo;
  final Session session;
  final String? databasePath;
  final VoidCallback onBack;
  final VoidCallback onDone;

  const _RolloverView({
    required this.repo,
    required this.session,
    required this.onBack,
    required this.onDone,
    this.databasePath,
  });

  @override
  State<_RolloverView> createState() => _RolloverViewState();
}

class _RolloverViewState extends State<_RolloverView> {
  final _search = TextEditingController();
  final _label = TextEditingController();
  final _pass = TextEditingController(text: tr('۴۰'));
  final _fail = TextEditingController(text: tr('۲'));
  List<PromotionRow>? _plan;
  final Map<int, YearOutcome> _manual = {};
  int? _section;
  YearOutcome? _only;
  DateTime _from = appNow();
  DateTime _to = appNow().add(const Duration(days: 364));
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load(first: true);
  }

  @override
  void dispose() {
    for (final c in [_search, _label, _pass, _fail]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    final plan = await widget.repo.promotionPlan(
      passPercent: parseNum(_pass.text) ?? 40,
      maxFailed: parseInt(_fail.text) ?? 2,
    );
    if (first) {
      final y = await widget.repo.current();
      if (y != null) {
        final n = int.tryParse(Numerals.toLatin(y.label).trim());
        _label.text = Numerals.local(n == null ? '' : '${n + 1}');
        _from = y.endsOn.add(const Duration(days: 1));
        final len = y.endsOn.difference(y.startsOn);
        _to = DateTime(_from.year, _from.month, _from.day + len.inDays);
      }
    }
    if (mounted) setState(() => _plan = plan);
  }

  YearOutcome _of(PromotionRow r) => _manual[r.studentId] ?? r.suggested;

  Future<void> _run() async {
    final plan = _plan!;
    final l = S.of(context).locale;
    if (_label.text.trim().isEmpty) {
      showToast(context, tr('د نوي کال نوم ولیکئ.'), color: AppColors.danger);
      return;
    }
    if (!_to.isAfter(_from)) {
      showToast(
        context,
        tr('د کال پای باید له پیله وروسته وي.'),
        color: AppColors.danger,
      );
      return;
    }
    final n = {
      for (final o in YearOutcome.values)
        o: plan.where((r) => _of(r) == o).length,
    };
    final ok = await confirmDialog(
      context,
      icon: Icons.upgrade_rounded,
      danger: false,
      title: tr('کال وتړل شي؟'),
      detail: tr(
        '{0} شاګردان راتلونکي ټولګي ته ځي، {1} تکرار کوي، {2} فارغېږي، او {3} وځي.\n\nمخکې له بدلون یو بشپړ بیک‌اپ پخپله اخیستل کېږي.',
        [
          l.num(n[YearOutcome.promoted]!),
          l.num(n[YearOutcome.repeated]!),
          l.num(n[YearOutcome.graduated]!),
          l.num(n[YearOutcome.left]!),
        ],
      ),
      yes: tr('هو، کال وتړه'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await widget.repo.rollover(
        newLabel: Numerals.toLatin(_label.text.trim()),
        startsOn: _from,
        endsOn: _to,
        decisions: {for (final x in plan) x.studentId: _of(x)},
        by: widget.session.actor,
        databasePath: widget.databasePath,
      );
      if (!mounted) return;
      showToast(
        context,
        r.unplaced.isEmpty
            ? tr('نوی کال پیل شو — ټول شاګردان په خپلو ټولګیو کې دي.')
            : tr(
                'نوی کال پیل شو. {0} شاګردانو ته ټولګی ونه موندل شو — په پروفایل کې يې وټاکئ.',
                [l.num(r.unplaced.length)],
              ),
        color: r.unplaced.isEmpty ? AppColors.success : AppColors.warning,
      );
      widget.onDone();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(
        context,
        tr('ونه شو: {0}', [e is StateError ? e.message : e]),
        color: AppColors.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final plan = _plan;
    if (plan == null) return const Center(child: CircularProgressIndicator());

    final sections = <int, String>{
      for (final r in plan) r.sectionId: r.sectionLabel,
    };
    final q = _search.text.trim();
    final rows = plan.where((r) {
      if (_section != null && r.sectionId != _section) return false;
      if (_only != null && _of(r) != _only) return false;
      if (q.isEmpty) return true;
      return '${r.name} ${r.fatherName} ${r.admissionNo}'.contains(
        Numerals.toLatin(q),
      );
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: tr('شاته'),
                onPressed: _busy ? null : widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('کال تړل او ارتقا'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      tr(
                        'وړاندیزونه د نمرو له مخې دي — د هر چا پرېکړه بدلولی شئ.',
                      ),
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _busy || plan.isEmpty ? null : _run,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: Text(tr('نوی کال پیل کړه')),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Panel(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: _YearFields(
                    label: _label,
                    from: _from,
                    to: _to,
                    onFrom: (d) => setState(() => _from = d),
                    onTo: (d) => setState(() => _to = d),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: FieldRow(
                    children: [
                      LabeledField(
                        label: tr('د ارتقا لږ تر لږه ٪'),
                        child: TextBox(
                          controller: _pass,
                          number: true,
                          onChanged: (_) => _load(),
                        ),
                      ),
                      LabeledField(
                        label: tr('تر څو ناکام مضامین'),
                        child: TextBox(
                          controller: _fail,
                          number: true,
                          onChanged: (_) => _load(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          StatRow(
            children: [
              for (final o in YearOutcome.values)
                StatTile(
                  icon: outcomeLook(o).$2,
                  color: outcomeLook(o).$1,
                  value: l.num(plan.where((r) => _of(r) == o).length),
                  label: o.label,
                  selected: _only == o,
                  onTap: () => setState(() => _only = _only == o ? null : o),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => setState(() {}),
            searchHint: tr('د شاګرد نوم یا نمبر…'),
            primary: [
              QuickFilter<int>(
                label: tr('ټول ټولګي'),
                icon: Icons.meeting_room_rounded,
                value: _section,
                options: [
                  for (final e in sections.entries)
                    (value: e.key, label: e.value),
                ],
                onChanged: (v) => setState(() => _section = v),
              ),
            ],
            countLabel: tr('{0} شاګردان', [l.num(rows.length)]),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<PromotionRow>(
              rows: rows,
              emptyIcon: Icons.groups_rounded,
              emptyTitle: tr('هېڅ شاګرد نشته'),
              columns: [
                TableColumn(
                  title: tr('شاګرد'),
                  flex: 3,
                  cell: (_, r) => PersonCell(
                    name: r.name,
                    detail: tr('ولد {0}', [r.fatherName]),
                  ),
                ),
                TableColumn(
                  title: tr('اوسنی ټولګی'),
                  flex: 2,
                  cell: (_, r) => Text(
                    r.sectionLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
                TableColumn(
                  title: tr('د کال پایله'),
                  flex: 3,
                  cell: (_, r) => Text(
                    l.num(r.reason),
                    maxLines: 2,
                    style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
                TableColumn(
                  title: tr('حاضري'),
                  width: 80,
                  cell: (_, r) => Text(
                    r.attendance == null
                        ? '—'
                        : tr('{0}٪', [l.num(r.attendance!.round())]),
                    style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
                TableColumn(
                  title: tr('پرېکړه'),
                  width: 330,
                  cell: (_, r) => ChipChoice<YearOutcome>(
                    dense: true,
                    value: _of(r),
                    onChanged: (o) => setState(() => _manual[r.studentId] = o),
                    options: [
                      for (final o in YearOutcome.values)
                        (
                          value: o,
                          label: o.label,
                          color: outcomeLook(o).$1,
                          icon: null,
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
