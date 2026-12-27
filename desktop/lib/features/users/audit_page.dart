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
import '../../data/repositories/audit_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../../core/l10n/tr.dart';

(Color, IconData) _look(String a) => switch (a) {
  'create' => (AppColors.success, Icons.add_circle_rounded),
  'delete' => (AppColors.danger, Icons.remove_circle_rounded),
  'login' => (AppColors.info, Icons.login_rounded),
  'logout' => (AppColors.modSettings, Icons.logout_rounded),
  'rollover' => (AppColors.modClasses, Icons.upgrade_rounded),
  'repair' => (AppColors.warning, Icons.build_rounded),
  'restore' => (AppColors.warning, Icons.settings_backup_restore_rounded),
  _ => (AppColors.primary, Icons.edit_rounded),
};

/// **د فعالیت تاریخچه** — چا، کله، څه.
class AuditPage extends StatefulWidget {
  final AppDatabase db;
  final Future<void> Function(ReportTable) onExport;
  const AuditPage({super.key, required this.db, required this.onExport});

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> with LiveReload<AuditPage> {
  late final _repo = AuditRepository(widget.db);
  final _search = TextEditingController();
  List<AuditRow>? _rows;
  List<({int id, String name})> _users = const [];
  List<String> _entities = const [];
  int? _user;
  String? _entity;
  String? _action;
  DateTimeRange? _range;
  bool _sessions = false;
  bool _open = false;
  int _limit = 100;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [widget.db.auditLogs], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await _repo.list(
      userId: _user,
      entity: _entity,
      action: _action,
      from: _range?.start,
      to: _range?.end,
      query: _search.text,
      hideSessions: !_sessions && _action == null,
      limit: _limit,
    );
    final u = await _repo.users();
    final e = await _repo.entities();
    if (mounted) {
      setState(() {
        _rows = rows;
        _users = u;
        _entities = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    final p = context.palette;
    final cal = context.cal;
    String clock(DateTime t) => l.num(
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}',
    );

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: tr('د کس نوم…'),
            activeCount:
                [_entity, _action, _range].nonNulls.length +
                (_sessions ? 1 : 0),
            open: _open,
            onToggle: () => setState(() => _open = !_open),
            primary: [
              QuickFilter<int>(
                label: tr('ټول کارنان'),
                icon: Icons.person_rounded,
                value: _user,
                options: [for (final u in _users) (value: u.id, label: u.name)],
                onChanged: (v) {
                  _user = v;
                  _load();
                },
              ),
            ],
            countLabel: tr('{0}{1} کرښې', [
              l.num(rows.length),
              rows.length == _limit ? '+' : '',
            ]),
            actions: [
              OutlinedButton.icon(
                onPressed: rows.isEmpty
                    ? null
                    : () => widget.onExport(
                        ReportTable(
                          title: tr('د فعالیت تاریخچه'),
                          subtitle: cal.long(appNow()),
                          columns: [
                            tr('نېټه'),
                            trAs('وخت', 'ساعت'),
                            tr('چا'),
                            tr('څه'),
                            tr('پر چا / څه'),
                            tr('تفصیل'),
                          ],
                          rows: [
                            for (final r in rows)
                              [
                                cal.short(r.log.at),
                                clock(r.log.at),
                                r.who ?? '—',
                                '${r.entityLabel} ${r.actionLabel}',
                                r.target ?? '—',
                                r.detail,
                              ],
                          ],
                        ),
                      ),
                icon: const Icon(Icons.table_view_rounded, size: 17),
                label: Text(tr('اکسل')),
              ),
            ],
          ),
          if (_open) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                QuickFilter<String>(
                  label: tr('ټولې برخې'),
                  icon: Icons.category_rounded,
                  value: _entity,
                  options: [
                    for (final e in _entities)
                      (value: e, label: auditEntities[e] ?? e),
                  ],
                  onChanged: (v) {
                    _entity = v;
                    _load();
                  },
                ),
                QuickFilter<String>(
                  label: tr('ټول کارونه'),
                  icon: Icons.bolt_rounded,
                  value: _action,
                  options: [
                    for (final a in auditActions.entries)
                      (value: a.key, label: a.value),
                  ],
                  onChanged: (v) {
                    _action = v;
                    _load();
                  },
                ),
                QuickFilter<bool>(
                  label: tr('له ننوتلو پرته'),
                  icon: Icons.login_rounded,
                  value: _sessions ? true : null,
                  options: [(value: true, label: tr('ننوتل هم وښیه'))],
                  onChanged: (v) {
                    _sessions = v ?? false;
                    _load();
                  },
                ),
                SizedBox(
                  width: 270,
                  child: PickerBox(
                    icon: Icons.date_range_rounded,
                    text: _range == null
                        ? null
                        : cal.range(_range!.start, _range!.end),
                    hint: tr('هره نېټه'),
                    onTap: () async {
                      final r = await pickDateRange(
                        context,
                        initial: _range,
                        last: appNow(),
                      );
                      if (r != null) {
                        _range = r;
                        await _load();
                      }
                    },
                    onClear: _range == null
                        ? null
                        : () {
                            _range = null;
                            _load();
                          },
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<AuditRow>(
              rows: rows,
              emptyIcon: Icons.history_rounded,
              emptyTitle: tr('هېڅ فعالیت ونه موندل شو'),
              columns: [
                TableColumn(
                  title: tr('کله'),
                  flex: 2,
                  cell: (_, r) => TwoLine(cal.long(r.log.at), clock(r.log.at)),
                ),
                TableColumn(
                  title: tr('چا'),
                  flex: 2,
                  cell: (_, r) => PersonCell(name: r.who ?? tr('سیسټم')),
                ),
                TableColumn(
                  title: tr('څه'),
                  flex: 3,
                  cell: (_, r) {
                    final (c, i) = _look(r.log.action);
                    return Row(
                      children: [
                        Icon(i, size: 17, color: c),
                        const SizedBox(width: 9),
                        Expanded(
                          child: TwoLine(
                            r.isSession
                                ? r.actionLabel
                                : tr('{0} يې {1}', [
                                    r.entityLabel,
                                    r.actionLabel,
                                  ]),
                            r.target,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                TableColumn(
                  title: tr('تفصیل'),
                  flex: 3,
                  cell: (_, r) => Text(
                    l.num(r.detail),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
              ],
            ),
          ),
          if (rows.length == _limit)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TextButton.icon(
                  onPressed: () {
                    _limit += 200;
                    _load();
                  },
                  icon: const Icon(Icons.expand_more_rounded, size: 18),
                  label: Text(tr('زاړه هم راوړه')),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
