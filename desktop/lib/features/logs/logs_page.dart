import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/log_repository.dart';
import '../../data/repositories/people_search.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

(Color, IconData) logLook(LogKind k) => switch (k) {
  LogKind.praise => (AppColors.success, Icons.thumb_up_rounded),
  LogKind.violation => (AppColors.danger, Icons.report_rounded),
  LogKind.medical => (AppColors.info, Icons.medical_services_rounded),
  LogKind.academic => (AppColors.modExams, Icons.menu_book_rounded),
  LogKind.note => (AppColors.modSettings, Icons.sticky_note_2_rounded),
};

Color levelColor(int level) => switch (level) {
  3 => AppColors.danger,
  2 => AppColors.warning,
  _ => AppColors.modSettings,
};

/// **سلوک او یادښتونه** — د شاګرد هغه اړخ چې په نمرو کې نه ځایېږي.
class LogsPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;

  /// پر نوم کېکاږل د شاګرد پروفایل پرانیزي.
  final ValueChanged<int>? onOpenStudent;
  const LogsPage({
    super.key,
    required this.db,
    required this.session,
    this.onOpenStudent,
  });

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> with LiveReload<LogsPage> {
  late final _repo = LogRepository(widget.db);
  final _search = TextEditingController();
  List<LogRow>? _rows;
  Map<LogKind, int> _counts = const {};
  List<SectionOption> _sections = const [];
  int _openCount = 0;
  LogKind? _kind;
  int? _section;
  bool _onlyOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [widget.db.studentLogs, widget.db.students], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await _repo.list(
      kind: _onlyOpen ? null : _kind,
      sectionId: _section,
      query: _search.text,
      onlyOpen: _onlyOpen,
    );
    final counts = await _repo.counts();
    final open = await _repo.openCount();
    final sections = await AcademicRepository(widget.db).sections();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _counts = counts;
      _openCount = open;
      _sections = sections;
    });
  }

  void _edit([LogRow? row]) => showDialog<void>(
    context: context,
    builder: (_) =>
        LogDialog(db: widget.db, session: widget.session, existing: row),
  );

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    final cal = context.cal;
    final p = context.palette;
    final canAdd = widget.session.can('behaviour', Perm.create);
    final canEdit = widget.session.can('behaviour', Perm.edit);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatRow(
            children: [
              StatTile(
                icon: Icons.pending_actions_rounded,
                color: AppColors.warning,
                value: l.num(_openCount),
                label: tr('تعقیب غواړي'),
                selected: _onlyOpen,
                onTap: () {
                  _onlyOpen = !_onlyOpen;
                  _load();
                },
              ),
              for (final k in LogKind.values)
                StatTile(
                  icon: logLook(k).$2,
                  color: logLook(k).$1,
                  value: l.num(_counts[k] ?? 0),
                  label: k.label,
                  selected: !_onlyOpen && _kind == k,
                  onTap: () {
                    _onlyOpen = false;
                    _kind = _kind == k ? null : k;
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: tr('د شاګرد نوم یا د یادښت متن…'),
            primary: [
              QuickFilter<int>(
                label: tr('ټول ټولګي'),
                icon: Icons.meeting_room_rounded,
                value: _section,
                options: [
                  for (final s in _sections)
                    (value: s.sectionId, label: s.label),
                ],
                onChanged: (v) {
                  _section = v;
                  _load();
                },
              ),
            ],
            countLabel: tr('{0} یادښتونه', [l.num(rows.length)]),
            actions: [
              if (canAdd)
                FilledButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوی یادښت')),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<LogRow>(
              rows: rows,
              emptyIcon: Icons.thumbs_up_down_rounded,
              emptyTitle: _onlyOpen
                  ? tr('هېڅ سرغړونه تعقیب ته په تمه نه ده')
                  : tr('لا هېڅ یادښت نشته'),
              emptyHint: _onlyOpen
                  ? null
                  : tr('ښه کار هم ولیکئ — نه یوازې سرغړونه.'),
              columns: [
                TableColumn(
                  title: tr('شاګرد'),
                  flex: 3,
                  cell: (_, r) => InkWell(
                    onTap: widget.onOpenStudent == null
                        ? null
                        : () => widget.onOpenStudent!(r.log.studentId),
                    child: PersonCell(
                      name: r.studentName,
                      detail: r.className,
                      photoPath: r.photoPath,
                    ),
                  ),
                ),
                TableColumn(
                  title: tr('ډول'),
                  width: 126,
                  cell: (_, r) => Row(
                    children: [
                      Icon(
                        logLook(r.kind).$2,
                        size: 15,
                        color: logLook(r.kind).$1,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          r.kind.label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: p.ink),
                        ),
                      ),
                    ],
                  ),
                ),
                TableColumn(
                  title: tr('څه پېښ شول'),
                  flex: 5,
                  cell: (_, r) => TwoLine(
                    r.log.category ?? r.log.detail,
                    [
                      if (r.log.category != null &&
                          r.log.detail != r.log.category)
                        r.log.detail,
                      if (r.log.action != null)
                        tr('اقدام: {0}', [r.log.action]),
                    ].join(' — '),
                  ),
                ),
                TableColumn(
                  title: tr('کچه'),
                  width: 80,
                  cell: (_, r) => r.kind == LogKind.violation
                      ? StatusChip(
                          label: logLevelLabel(r.log.level),
                          color: levelColor(r.log.level),
                        )
                      : const SizedBox.shrink(),
                ),
                TableColumn(
                  title: tr('نېټه'),
                  width: 150,
                  cell: (_, r) =>
                      TwoLine(cal.long(r.log.date), r.log.createdByName),
                ),
                TableColumn(
                  title: '',
                  width: 204,
                  align: AlignmentDirectional.centerEnd,
                  cell: (_, r) => Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (r.isOpen && canEdit)
                        TextButton.icon(
                          onPressed: () => _repo.setResolved(r.log.id, true),
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: Text(
                            tr('تعقیب شو'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        )
                      else if (r.log.resolvedAt != null)
                        StatusChip(
                          label: tr('تعقیب شوی'),
                          color: AppColors.success,
                        ),
                      if (canEdit)
                        RowMenu(
                          items: [
                            (
                              key: 'edit',
                              label: tr('سمول'),
                              icon: Icons.edit_rounded,
                              danger: false,
                            ),
                            if (r.log.resolvedAt != null)
                              (
                                key: 'reopen',
                                label: tr('بېرته پرانیستل'),
                                icon: Icons.undo_rounded,
                                danger: false,
                              ),
                            (
                              key: 'delete',
                              label: tr('ړنګول'),
                              icon: Icons.delete_outline_rounded,
                              danger: true,
                            ),
                          ],
                          onSelected: (k) => _menu(k, r),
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

  Future<void> _menu(String key, LogRow r) async {
    switch (key) {
      case 'edit':
        _edit(r);
      case 'reopen':
        await _repo.setResolved(r.log.id, false);
      case 'delete':
        final ok = await confirmDialog(
          context,
          title: tr('یادښت ړنګ شي؟'),
          detail: tr('د {0} دا یادښت به له پروفایله هم ورک شي.', [
            r.studentName,
          ]),
          yes: tr('ړنګ يې کړه'),
        );
        if (ok) await _repo.remove(r.log.id, by: widget.session.actor);
    }
  }
}

/// نوی یا سمون — د پروفایل پاڼه يې هم کاروي ([student] ورکړئ).
class LogDialog extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final LogRow? existing;
  final PersonHit? student;
  const LogDialog({
    super.key,
    required this.db,
    required this.session,
    this.existing,
    this.student,
  });

  @override
  State<LogDialog> createState() => _LogDialogState();
}

class _LogDialogState extends State<LogDialog> {
  late final StudentLog? _old = widget.existing?.log;
  late PersonHit? _who =
      widget.student ??
      (_old == null
          ? null
          : PersonHit(
              kind: 'student',
              id: _old.studentId,
              name: widget.existing!.studentName,
              detail: widget.existing!.className ?? '',
              code: '',
            ));
  late LogKind _kind = _old == null ? LogKind.praise : LogKind.of(_old.kind);
  late String? _category = _old?.category;
  late int _level = _old?.level ?? 1;
  late DateTime _date = _old?.date ?? appNow();
  late final _detail = TextEditingController(text: _old?.detail ?? '');
  late final _action = TextEditingController(text: _old?.action ?? '');
  String? _error;

  @override
  void dispose() {
    _detail.dispose();
    _action.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_who == null) return setState(() => _error = tr('شاګرد وټاکئ.'));
    final detail = _detail.text.trim().isEmpty
        ? (_category ?? '')
        : _detail.text.trim();
    if (detail.isEmpty) {
      return setState(() => _error = tr('کټګوري وټاکئ یا څو کلمې ولیکئ.'));
    }
    final repo = LogRepository(widget.db);
    final by = widget.session.actor;
    if (_old == null) {
      await repo.add(
        studentId: _who!.id,
        kind: _kind,
        detail: detail,
        category: _category,
        level: _level,
        action: _action.text,
        date: _date,
        by: by,
      );
    } else {
      await repo.update(
        id: _old.id,
        kind: _kind,
        detail: detail,
        category: _category,
        level: _level,
        action: _action.text,
        date: _date,
        by: by,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cats = logCategories[_kind]!;
    return AppDialog(
      icon: Icons.thumbs_up_down_rounded,
      color: logLook(_kind).$1,
      title: _old == null ? tr('نوی یادښت') : tr('یادښت سمول'),
      hint: tr('د شاګرد په پروفایل کې تل پاتې کېږي.'),
      width: 580,
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('شاګرد'),
            required: true,
            child: PersonPicker(
              db: widget.db,
              value: _who,
              autofocus: _who == null,
              onChanged: (v) => setState(() => _who = v),
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('ډول'),
            child: ChipChoice<LogKind>(
              value: _kind,
              onChanged: (k) => setState(() {
                _kind = k;
                if (!logCategories[k]!.contains(_category)) _category = null;
              }),
              options: [
                for (final k in LogKind.values)
                  (
                    value: k,
                    label: k.label,
                    color: logLook(k).$1,
                    icon: logLook(k).$2,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('کټګوري'),
            child: ChipChoice<String>(
              dense: true,
              value: _category,
              onChanged: (c) =>
                  setState(() => _category = _category == c ? null : c),
              options: [
                for (final c in cats)
                  (value: c, label: c, color: logLook(_kind).$1, icon: null),
              ],
            ),
          ),
          if (_kind == LogKind.violation) ...[
            const SizedBox(height: 16),
            LabeledField(
              label: tr('کچه'),
              help: tr('منځنۍ او جدي سرغړونې د «تعقیب» په لیست کې ځي.'),
              child: ChipChoice<int>(
                value: _level,
                onChanged: (v) => setState(() => _level = v),
                options: [
                  for (final i in [1, 2, 3])
                    (
                      value: i,
                      label: logLevelLabel(i),
                      color: levelColor(i),
                      icon: null,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          LabeledField(
            label: tr('تفصیل'),
            child: TextBox(
              controller: _detail,
              lines: 2,
              hint: tr('څه پېښ شول؟ (که کټګوري بس وي، تش يې پرېږدئ)'),
            ),
          ),
          const SizedBox(height: 14),
          FieldRow(
            flex: const [2, 1],
            children: [
              LabeledField(
                label: tr('څه اقدام وشو؟'),
                child: TextBox(
                  controller: _action,
                  hint: tr('لکه: له پلار سره خبرې وشوې'),
                ),
              ),
              LabeledField(
                label: tr('نېټه'),
                child: DateField(
                  value: _date,
                  last: appNow(),
                  onChanged: (d) => setState(() => _date = d),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
