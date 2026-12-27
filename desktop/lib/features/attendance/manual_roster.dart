import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/tone.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/repositories/attendance_session_repository.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// **په لاس نښه کول — پرته له سکینه.**
///
/// سکینر هر څه نه شي کولی. یو شاګرد کارت هېر کړی، بل ناروغ دی او
/// راغلی نه دی، دریم د اجازې سره تللی. د دې درې واړو لپاره باید
/// مدیر په لاس ونښلوي — او هغه هم ژر، له فلټر سره، نه د اته سوو
/// نومونو په سکرول کولو کې.
///
/// **د «رخصت» نښه کول د اجازت‌نامو ډیټابیس ته هم لیکل کېږي.** که
/// نه وای، د میاشتې د اجازو رپوټ به له حاضرۍ سره ټکر خوړ.
class ManualRoster extends StatefulWidget {
  final AttendanceSessionRepository sessions;
  final AttendanceRepository attendance;
  final AcademicRepository academic;
  final AttendanceSession? session;
  final Session user;
  final DateTime Function() clock;
  final VoidCallback? onChanged;

  /// د حالت فلټر د پاڼې پورتني کارتونه ټاکي (او له ډاشبورډه «نن
  /// غیرحاضر»)، نو همدلته نه ساتل کېږي — یو ځای، دوه لارې.
  final String? status;
  final ValueChanged<String?> onStatus;

  const ManualRoster({
    super.key,
    required this.sessions,
    required this.attendance,
    required this.academic,
    required this.session,
    required this.user,
    required this.clock,
    this.onChanged,
    this.status,
    required this.onStatus,
  });

  @override
  State<ManualRoster> createState() => _ManualRosterState();
}

class _ManualRosterState extends State<ManualRoster> {
  late RosterFilter _filter = RosterFilter(status: widget.status);
  final _search = TextEditingController();
  bool _open = false;
  bool _madrasa = false;
  List<SessionRosterEntry> _rows = const [];
  List<Grade> _grades = const [];
  bool _loading = true;
  final Set<int> _selected = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ManualRoster old) {
    super.didUpdateWidget(old);
    if (old.status != widget.status) {
      _filter = widget.status == null
          ? _filter.copyWith(clearStatus: true)
          : _filter.copyWith(status: widget.status);
    }
    if (old.session?.id != widget.session?.id || old.status != widget.status) {
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await widget.sessions.roster(
      session: widget.session,
      date: widget.clock(),
      filter: _filter,
    );
    final grades = _grades.isEmpty ? await widget.academic.grades() : _grades;
    final madrasa = await widget.academic.isMadrasa();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _grades = grades;
      _madrasa = madrasa;
      _loading = false;
      // هغه ټاکنې چې نور په لیسټ کې نشته، پاکېږي — که نه، د یوه
      // پټ شوي شاګرد حالت به په پټه بدل شوی و.
      _selected.retainWhere((id) => rows.any((r) => r.student.id == id));
    });
  }

  int get _advanced => [widget.status, _filter.residency].nonNulls.length;

  void _setFilter(RosterFilter f) {
    setState(() => _filter = f);
    _load();
  }

  Future<void> _mark(Map<int, String> statuses) async {
    if (statuses.isEmpty) return;

    await widget.attendance.markRoster(
      date: widget.clock(),
      statusByStudentId: statuses,
      byUserId: widget.user.userId,
      sessionId: widget.session?.storageId ?? 0,
      method: 'manual',
      // **دا هغه ټکی دی چې رخصت له حاضرۍ ډیټابیس ته ورځي.**
      recordLeave: true,
      now: widget.clock(),
    );

    // د غږ پای ته نه پاتې کېږو — لیست باید سمدلاسه تازه شي.
    unawaited(Tone.play(Tone.accept));
    if (!mounted) return;
    setState(_selected.clear);
    await _load();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = s.locale;
    final p = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          searchController: _search,
          onSearchChanged: (v) => _setFilter(_filter.copyWith(query: v)),
          searchHint: tr('نوم، د پلار نوم یا آی‌ډي…'),
          primary: [
            if (_grades.isNotEmpty)
              QuickFilter<int>(
                label: _madrasa ? tr('ټولې درجې') : tr('ټول ټولګي'),
                icon: Icons.class_rounded,
                value: _filter.gradeId,
                options: [
                  for (final g in _grades) (value: g.id, label: g.name),
                ],
                onChanged: (v) => _setFilter(
                  v == null
                      ? _filter.copyWith(clearGrade: true)
                      : _filter.copyWith(gradeId: v),
                ),
              ),
          ],
          activeCount: _advanced,
          open: _open,
          onToggle: () => setState(() => _open = !_open),
          countLabel: tr('{0} کسان', [locale.num(_rows.length)]),
          actions: [
            AllPresentButton(
              unmarked: [
                for (final r in _rows)
                  // چې منل شوې اجازه لري، «حاضر» نه دی.
                  if (r.status == null && !r.hasApprovedLeave) r.student.id,
              ],
              onMark: (ids) => _mark({for (final id in ids) id: 'present'}),
            ),
          ],
        ),
        FilterSheet(
          open: _open,
          activeCount: _advanced,
          onClear: () {
            _filter = _filter.copyWith(clearResidency: true);
            widget.onStatus(null);
            _load();
          },
          children: [
            StatusFilter(value: widget.status, onChanged: widget.onStatus),
            FilterDropdown<String>(
              label: tr('سکونت'),
              allLabel: tr('ورځني او لیلیه'),
              icon: Icons.night_shelter_rounded,
              value: _filter.residency,
              options: [
                (value: 'day', label: s.dayScholar),
                (value: 'boarding', label: s.boarder),
              ],
              onChanged: (v) => _setFilter(
                v == null
                    ? _filter.copyWith(clearResidency: true)
                    : _filter.copyWith(residency: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── د ډله‌ییز نښه کولو کرښه ────────────────────────
        AnimatedSize(
          duration: AppMotion.normal,
          curve: AppMotion.standard,
          alignment: Alignment.topCenter,
          child: _selected.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.modAttendance.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: Row(
                      children: [
                        Text(
                          tr('{0} کسان ټاکل شوي', [
                            locale.num(_selected.length),
                          ]),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: p.inkSoft,
                          ),
                        ),
                        const Spacer(),
                        for (final st in const [
                          'present',
                          'absent',
                          'leave',
                        ]) ...[
                          _MarkButton(
                            status: st,
                            onTap: () =>
                                _mark({for (final id in _selected) id: st}),
                          ),
                          const SizedBox(width: 7),
                        ],
                        TextButton(
                          onPressed: () => setState(_selected.clear),
                          child: Text(s.cancel),
                        ),
                      ],
                    ),
                  ),
                ),
        ),

        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _rows.isEmpty
              ? EmptyState(
                  icon: Icons.groups_rounded,
                  text: _filter.isEmpty
                      ? tr('د دې ناستې لپاره هېڅ شاګرد نه دی ټاکل شوی.')
                      : tr('د دې فلټر سره هېڅوک ونه موندل شو.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: _rows.length,
                  itemBuilder: (context, i) => _RosterTile(
                    entry: _rows[i],
                    locale: locale,
                    selected: _selected.contains(_rows[i].student.id),
                    onSelect: () => setState(() {
                      final id = _rows[i].student.id;
                      if (!_selected.remove(id)) _selected.add(id);
                    }),
                    onMark: (st) => _mark({_rows[i].student.id: st}),
                  ),
                ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════

/// **«ټول حاضر»** — د ورځې تر ټولو چټکه لار: ټولګی وټاکئ، دا ووهئ، بیا
/// یوازې غیرحاضر بدل کړئ. یوازې **نه ثبت شوي** نښه کوي؛ غیرحاضر، ناوخته
/// او رخصت لاس نه خوري. د شاګردانو او کارمندانو لیست دواړه يې کاروي.
class AllPresentButton<T> extends StatelessWidget {
  final List<T> unmarked;
  final ValueChanged<List<T>> onMark;

  const AllPresentButton({
    super.key,
    required this.unmarked,
    required this.onMark,
  });

  @override
  Widget build(BuildContext context) {
    final n = S.of(context).locale.num(unmarked.length);
    return OutlinedButton.icon(
      onPressed: unmarked.isEmpty
          ? null
          : () async {
              final ok = await confirmDialog(
                context,
                icon: Icons.done_all_rounded,
                title: tr('ټول حاضر ثبت شي؟'),
                detail: tr(
                  '{0} کسان چې په دې لیست کې لا نه دي ثبت شوي، «حاضر» ثبتېږي. غیرحاضر، ناوخته او رخصت نه بدلېږي.\n\nورپسې یوازې هغه کسان بدل کړئ چې نه دي راغلي.',
                  [n],
                ),
                yes: tr('هو، حاضر دي'),
                danger: false,
              );
              if (ok) onMark(unmarked);
            },
      icon: const Icon(Icons.done_all_rounded, size: 18),
      label: Text(tr('ټول حاضر')),
      style: OutlinedButton.styleFrom(foregroundColor: AppColors.success),
    );
  }
}

/// د حالت منو — د شاګردانو او کارمندانو لیست دواړه يې کاروي.
class StatusFilter extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  const StatusFilter({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => FilterDropdown<String>(
    label: tr('حالت'),
    allLabel: tr('ټول حالتونه'),
    icon: Icons.flag_rounded,
    value: value,
    options: [
      for (final st in const ['present', 'late', 'absent', 'leave', 'unmarked'])
        (value: st, label: statusText(st, S.of(context))),
    ],
    onChanged: onChanged,
  );
}

Color attendanceColor(String? status) => switch (status) {
  'present' => AppColors.success,
  'late' => AppColors.warning,
  'absent' => AppColors.danger,
  'leave' => AppColors.info,
  'holiday' => AppColors.modSettings,
  _ => AppColors.modSettings,
};

String statusText(String? status, S s) => switch (status) {
  'present' => s.present,
  'late' => s.late,
  'absent' => s.absent,
  'leave' => s.onLeave,
  'holiday' => tr('رخصتي'),
  _ => s.unmarked,
};

class _RosterTile extends StatefulWidget {
  final SessionRosterEntry entry;
  final AppLocale locale;
  final bool selected;
  final VoidCallback onSelect;
  final ValueChanged<String> onMark;

  const _RosterTile({
    required this.entry,
    required this.locale,
    required this.selected,
    required this.onSelect,
    required this.onMark,
  });

  @override
  State<_RosterTile> createState() => _RosterTileState();
}

class _RosterTileState extends State<_RosterTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = context.palette;
    final e = widget.entry;
    final c = e.status == null ? p.faint : attendanceColor(e.status);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.fast,
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 10, 6),
        decoration: BoxDecoration(
          color: widget.selected
              ? AppColors.modAttendance.withValues(alpha: 0.08)
              : _hover
              ? p.surfaceAlt
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
        child: Row(
          children: [
            Checkbox(
              value: widget.selected,
              onChanged: (_) => widget.onSelect(),
              visualDensity: VisualDensity.compact,
            ),
            Container(
              width: 4,
              height: 30,
              margin: const EdgeInsetsDirectional.only(end: 10),
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          [
                            e.student.firstName,
                            if (e.student.lastName?.isNotEmpty ?? false)
                              e.student.lastName,
                          ].join(' '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                      ),
                      if (e.hasApprovedLeave)
                        const Padding(
                          padding: EdgeInsetsDirectional.only(start: 6),
                          child: Icon(
                            Icons.event_available_rounded,
                            size: 13,
                            color: AppColors.info,
                          ),
                        ),
                      if (e.student.residency == 'boarding')
                        const Padding(
                          padding: EdgeInsetsDirectional.only(start: 6),
                          child: Icon(
                            Icons.night_shelter_rounded,
                            size: 13,
                            color: AppColors.modHostel,
                          ),
                        ),
                    ],
                  ),
                  Text(
                    tr('ولد {0}', [e.student.fatherName]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: p.faint),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                e.className ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ),
            SizedBox(
              width: 96,
              child: Text(
                statusText(e.status, s),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c,
                ),
              ),
            ),
            // د نښې تڼۍ تل ښکاري — د دروازې پر مخ د موږک ښویېدل
            // یو بې‌ځایه ګام دی.
            for (final st in const ['present', 'absent', 'leave']) ...[
              _MarkButton(
                status: st,
                active: e.status == st,
                compact: true,
                onTap: () => widget.onMark(st),
              ),
              const SizedBox(width: 5),
            ],
          ],
        ),
      ),
    );
  }
}

class _MarkButton extends StatelessWidget {
  final String status;
  final bool active;
  final bool compact;
  final VoidCallback onTap;

  const _MarkButton({
    required this.status,
    required this.onTap,
    this.active = false,
    this.compact = false,
  });

  static const _icons = {
    'present': Icons.check_rounded,
    'absent': Icons.close_rounded,
    'leave': Icons.event_available_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = attendanceColor(status);

    return Tooltip(
      message: statusText(status, s),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 9 : 12,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            color: active ? c : c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(7),
          ),
          child: compact
              ? Icon(_icons[status], size: 15, color: active ? Colors.white : c)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _icons[status],
                      size: 14,
                      color: active ? Colors.white : c,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText(status, s),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active ? Colors.white : c,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
