import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/tone.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/attendance_session_repository.dart';
import '../../data/repositories/staff_attendance_repository.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import 'manual_roster.dart'
    show AllPresentButton, StatusFilter, attendanceColor, statusText;
import '../../core/l10n/tr.dart';

/// **د استادانو او کارمندانو لاسي حاضري.**
///
/// د شاګردانو له لیسټ سره ورته ښکاري — او دا قصداً دی. یو کارکوونکی
/// چې د شاګردانو لیست پېژني، باید دلته څه نوي زده کولو ته اړ نه وي.
/// توپیر یوازې دا دی چې دلته ټولګی نشته، د دندې نوم يې پر ځای دی.
class PersonnelRoster extends StatefulWidget {
  final StaffAttendanceRepository staff;
  final AttendanceSession? session;
  final Session user;
  final DateTime Function() clock;
  final VoidCallback? onChanged;

  /// وګوره `ManualRoster.status`.
  final String? status;
  final ValueChanged<String?> onStatus;

  const PersonnelRoster({
    super.key,
    required this.staff,
    required this.session,
    required this.user,
    required this.clock,
    this.onChanged,
    this.status,
    required this.onStatus,
  });

  @override
  State<PersonnelRoster> createState() => _PersonnelRosterState();
}

class _PersonnelRosterState extends State<PersonnelRoster> {
  List<PersonnelRosterEntry> _rows = const [];
  bool _loading = true;
  String? _kindFilter;
  final _search = TextEditingController();
  bool _open = false;
  final Set<String> _selected = {};

  /// د ناستې خپل هدف تل غالب دی — که ناسته «یوازې استادان» وي،
  /// کارن يې کارمندانو ته نه شي اړولی.
  String? get _kind => widget.session?.personnelKind ?? _kindFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PersonnelRoster old) {
    super.didUpdateWidget(old);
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
    final rows = await widget.staff.roster(
      date: widget.clock(),
      sessionId: widget.session?.storageId ?? 0,
      kind: _kind,
      query: _search.text,
      status: widget.status,
    );
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
      _selected.retainWhere(
        (k) => rows.any((r) => '${r.person.kind}:${r.person.id}' == k),
      );
    });
  }

  Future<void> _mark(Iterable<Personnel> people, String status) async {
    final now = widget.clock();
    for (final p in people) {
      await widget.staff.mark(
        personKind: p.kind,
        personId: p.id,
        date: now,
        status: status,
        sessionId: widget.session?.storageId ?? 0,
        method: 'manual',
        byUserId: widget.user.userId,
        checkInAt: status == 'present' || status == 'late' ? now : null,
        now: now,
      );
    }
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

    final chosen = _rows
        .where((r) => _selected.contains('${r.person.kind}:${r.person.id}'))
        .map((r) => r.person)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterBar(
          searchController: _search,
          onSearchChanged: (_) => _load(),
          searchHint: tr('نوم یا د کار نمبر…'),
          primary: [
            // که ناسته يې خپله ټاکلې وي، دا ټاکنه نشته.
            if (widget.session?.personnelKind == null)
              QuickFilter<String>(
                label: tr('استادان او کارمندان'),
                icon: Icons.groups_2_rounded,
                value: _kindFilter,
                options: [
                  (value: 'teacher', label: s.teachers),
                  (value: 'staff', label: s.staff),
                ],
                onChanged: (v) {
                  setState(() => _kindFilter = v);
                  _load();
                },
              ),
          ],
          activeCount: widget.status == null ? 0 : 1,
          open: _open,
          onToggle: () => setState(() => _open = !_open),
          countLabel: tr('{0} کسان', [locale.num(_rows.length)]),
          actions: [
            AllPresentButton(
              unmarked: [
                for (final r in _rows)
                  if (r.status == null) r.person,
              ],
              onMark: (people) => _mark(people, 'present'),
            ),
          ],
        ),
        FilterSheet(
          open: _open,
          activeCount: widget.status == null ? 0 : 1,
          onClear: () => widget.onStatus(null),
          children: [
            StatusFilter(value: widget.status, onChanged: widget.onStatus),
          ],
        ),
        const SizedBox(height: 10),

        AnimatedSize(
          duration: AppMotion.normal,
          curve: AppMotion.standard,
          alignment: Alignment.topCenter,
          child: chosen.isEmpty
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
                          tr('{0} کسان ټاکل شوي', [locale.num(chosen.length)]),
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
                          OutlinedButton(
                            onPressed: () => _mark(chosen, st),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: attendanceColor(st),
                              minimumSize: const Size(0, 34),
                            ),
                            child: Text(statusText(st, s)),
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
                  icon: Icons.groups_2_rounded,
                  text: tr('هېڅ استاد یا کارمند ونه موندل شو.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: _rows.length,
                  itemBuilder: (context, i) {
                    final key = '${_rows[i].person.kind}:${_rows[i].person.id}';
                    return _PersonRow(
                      entry: _rows[i],
                      locale: locale,
                      selected: _selected.contains(key),
                      onSelect: () => setState(() {
                        if (!_selected.remove(key)) _selected.add(key);
                      }),
                      onMark: (st) => _mark([_rows[i].person], st),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PersonRow extends StatefulWidget {
  final PersonnelRosterEntry entry;
  final AppLocale locale;
  final bool selected;
  final VoidCallback onSelect;
  final ValueChanged<String> onMark;

  const _PersonRow({
    required this.entry,
    required this.locale,
    required this.selected,
    required this.onSelect,
    required this.onMark,
  });

  @override
  State<_PersonRow> createState() => _PersonRowState();
}

class _PersonRowState extends State<_PersonRow> {
  bool _hover = false;

  static const _icons = {
    'present': Icons.check_rounded,
    'absent': Icons.close_rounded,
    'leave': Icons.event_available_rounded,
  };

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
            Icon(
              e.person.isTeacher ? Icons.person_rounded : Icons.badge_rounded,
              size: 15,
              color: e.person.isTeacher
                  ? AppColors.modTeachers
                  : AppColors.modStaff,
            ),
            const SizedBox(width: 9),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    e.person.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    e.person.jobTitle ??
                        (e.person.isTeacher ? tr('استاد') : tr('کارمند')),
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
                widget.locale.num(e.person.employeeNo),
                style: AppTheme.tabular(
                  TextStyle(fontSize: 11.5, color: p.muted),
                ),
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
            for (final st in const ['present', 'absent', 'leave']) ...[
              Tooltip(
                message: statusText(st, s),
                child: GestureDetector(
                  onTap: () => widget.onMark(st),
                  child: AnimatedContainer(
                    duration: AppMotion.fast,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: e.status == st
                          ? attendanceColor(st)
                          : attendanceColor(st).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      _icons[st],
                      size: 15,
                      color: e.status == st
                          ? Colors.white
                          : attendanceColor(st),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
            ],
          ],
        ),
      ),
    );
  }
}
