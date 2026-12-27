import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/holiday_repository.dart';
import '../../data/repositories/people_search.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/substitution_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// **عوضي استادان** — نن څوک نشته، او د هغوی ټولګي ته څوک ځي؟
class SubstitutesPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Future<void> Function(ReportTable) onPrint;
  final DateTime? today;
  const SubstitutesPage({
    super.key,
    required this.db,
    required this.session,
    required this.onPrint,
    this.today,
  });

  @override
  State<SubstitutesPage> createState() => _SubstitutesPageState();
}

class _SubstitutesPageState extends State<SubstitutesPage>
    with LiveReload<SubstitutesPage> {
  late final _repo = SubstitutionRepository(widget.db);
  late DateTime _day = widget.today ?? appNow();
  final Set<int> _manual = {};
  List<AbsentTeacher>? _plan;
  Holiday? _holiday;
  bool _adding = false;
  bool _busy = false;

  bool get _canEdit => widget.session.can('timetable', Perm.edit);

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.staffAttendances,
      widget.db.substitutions,
      widget.db.timetableEntries,
      widget.db.teachers,
      widget.db.holidays,
    ], _load);
  }

  Future<void> _load() async {
    final p = await _repo.dayPlan(_day, manual: _manual);
    final h = await HolidayRepository(widget.db).on(_day);
    if (mounted) {
      setState(() {
        _plan = p;
        _holiday = h;
      });
    }
  }

  void _go(DateTime d) {
    _day = d;
    _manual.clear();
    _load();
  }

  Future<void> _auto() async {
    setState(() => _busy = true);
    final n = await _repo.autoAssign(
      _day,
      manual: _manual,
      by: widget.session.actor,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final l = S.of(context).locale;
    final left = (await _repo.dayPlan(
      _day,
      manual: _manual,
    )).fold<int>(0, (a, t) => a + t.uncovered);
    if (!mounted) return;
    showToast(
      context,
      left == 0
          ? tr('{0} درسونو ته عوضي وټاکل شو — هېڅ ټولګی خالي نه دی.', [
              l.num(n),
            ])
          : tr('{0} وټاکل شول؛ {1} ته هېڅ وزګار استاد نشته.', [
              l.num(n),
              l.num(left),
            ]),
      color: left == 0 ? AppColors.success : AppColors.warning,
    );
  }

  ReportTable _table() => ReportTable(
    title: tr('د عوضي استادانو مهالویش'),
    subtitle: context.cal.full(_day),
    columns: [
      tr('ساعت'),
      tr('وخت'),
      tr('ټولګی'),
      tr('کتاب'),
      tr('غیرحاضر'),
      tr('عوضي'),
    ],
    rows: [
      for (final t in _plan!)
        for (final x in t.lessons)
          [
            x.slotName,
            x.time,
            x.section,
            x.subject,
            t.name,
            x.substituteName ?? '—',
          ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    if (plan == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    final p = context.palette;
    final cal = context.cal;
    final lessons = plan.fold(0, (a, t) => a + t.lessons.length);
    final open = plan.fold(0, (a, t) => a + t.uncovered);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: tr('مخکینۍ ورځ'),
                onPressed: () =>
                    _go(DateTime(_day.year, _day.month, _day.day - 1)),
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
              SizedBox(
                width: 250,
                child: PickerBox(
                  icon: Icons.calendar_today_rounded,
                  text: cal.full(_day),
                  hint: '',
                  onTap: () async {
                    final d = await pickDate(context, initial: _day);
                    if (d != null) _go(d);
                  },
                ),
              ),
              IconButton(
                tooltip: tr('راتلونکې ورځ'),
                onPressed: () =>
                    _go(DateTime(_day.year, _day.month, _day.day + 1)),
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: lessons == 0 ? null : () => widget.onPrint(_table()),
                icon: const Icon(Icons.print_rounded, size: 17),
                label: Text(tr('چاپ')),
              ),
              if (_canEdit) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _adding = !_adding),
                  icon: const Icon(Icons.person_off_rounded, size: 17),
                  label: Text(tr('یو استاد نشته')),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: open == 0 || _busy ? null : _auto,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text(tr('پخپله وټاکه')),
                ),
              ],
            ],
          ),
          if (_adding) ...[
            const SizedBox(height: 14),
            Panel(
              icon: Icons.person_off_rounded,
              color: AppColors.warning,
              title: tr('کوم استاد نن نشته؟'),
              subtitle: tr(
                'که د استادانو حاضري واخلئ، غیرحاضر پخپله دلته راځي',
              ),
              child: PersonPicker(
                db: widget.db,
                value: null,
                kinds: const {'teacher'},
                autofocus: true,
                hint: tr('د استاد نوم…'),
                onChanged: (PersonHit? h) {
                  if (h == null) return;
                  _manual.add(h.id);
                  setState(() => _adding = false);
                  _load();
                },
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (_holiday != null)
            Panel(
              child: EmptyState(
                icon: Icons.celebration_rounded,
                text: tr('نن رخصتي ده — {0}', [_holiday!.name]),
                hint: tr('درسونه نشته، نو عوضي ته اړتیا نشته.'),
              ),
            )
          else if (plan.isEmpty)
            Panel(
              child: EmptyState(
                icon: Icons.task_alt_rounded,
                text: tr('ټول استادان حاضر دي'),
                hint: tr(
                  'کله چې یو استاد غیرحاضر یا رخصت ثبت شي، درسونه يې دلته راځي او وزګار استادان ورته وړاندیز کېږي.',
                ),
              ),
            )
          else ...[
            StatRow(
              children: [
                StatTile(
                  icon: Icons.person_off_rounded,
                  color: AppColors.danger,
                  value: l.num(plan.length),
                  label: tr('استادان نشته'),
                ),
                StatTile(
                  icon: Icons.schedule_rounded,
                  color: AppColors.modTimetable,
                  value: l.num(lessons),
                  label: tr('اغېزمن درسونه'),
                ),
                StatTile(
                  icon: open == 0
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  color: open == 0 ? AppColors.success : AppColors.warning,
                  value: l.num(open),
                  label: open == 0 ? tr('ټول پوښل شوي') : tr('لا بې‌استاده'),
                ),
              ],
            ),
            for (final t in plan) ...[
              const SizedBox(height: 14),
              Panel(
                icon: Icons.person_rounded,
                color: AppColors.modTeachers,
                title: t.name,
                subtitle: switch (t.reason) {
                  'absent' => tr('غیرحاضر'),
                  'leave' => tr('رخصت'),
                  _ => tr('په لاس ټاکل شوی'),
                },
                actions: [
                  if (t.reason == 'manual' &&
                      _manual.contains(t.id) &&
                      t.lessons.every((x) => !x.covered))
                    TextButton(
                      onPressed: () {
                        _manual.remove(t.id);
                        _load();
                      },
                      child: Text(tr('حاضر دی')),
                    ),
                ],
                child: t.lessons.isEmpty
                    ? Text(
                        tr('نن هېڅ درس نه لري.'),
                        style: TextStyle(fontSize: 13, color: p.muted),
                      )
                    : Column(
                        children: [for (final x in t.lessons) _lesson(t, x, l)],
                      ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _lesson(AbsentTeacher t, UncoveredLesson x, AppLocale l) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: TwoLine(l.num(x.slotName), l.num(x.time)),
          ),
          Expanded(flex: 3, child: TwoLine(x.subject, x.section)),
          Icon(
            x.covered
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 18,
            color: x.covered ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<int>(
              key: ValueKey('${x.entryId}-${x.substituteId}'),
              initialValue:
                  x.candidates.any((c) => c.teacherId == x.substituteId)
                  ? x.substituteId
                  : null,
              isExpanded: true,
              hint: Text(
                x.candidates.isEmpty
                    ? tr('په دې ساعت هېڅوک وزګار نه دی')
                    : tr('عوضي وټاکئ — {0} وزګار', [
                        l.num(x.candidates.length),
                      ]),
                style: TextStyle(fontSize: 13, color: p.muted),
              ),
              items: [
                for (final c in x.candidates)
                  DropdownMenuItem(
                    value: c.teacherId,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: p.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (c.sameSubject)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: Pill(
                              color: AppColors.success,
                              text: tr('هماغه مضمون'),
                            ),
                          ),
                        Text(
                          tr('نن {0} درسه', [l.num(c.lessonsToday)]),
                          style: TextStyle(fontSize: 11.5, color: p.muted),
                        ),
                      ],
                    ),
                  ),
              ],
              onChanged: !_canEdit
                  ? null
                  : (v) {
                      if (v == null) return;
                      _repo.assign(
                        date: _day,
                        entryId: x.entryId,
                        absentTeacherId: t.id,
                        substituteTeacherId: v,
                        by: widget.session.actor,
                      );
                    },
            ),
          ),
          SizedBox(
            width: 40,
            child: x.covered && _canEdit
                ? IconButton(
                    tooltip: tr('لرې کول'),
                    onPressed: () => _repo.clear(_day, x.entryId),
                    icon: Icon(Icons.close_rounded, size: 17, color: p.muted),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
