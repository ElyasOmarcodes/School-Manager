import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../core/config/modules.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/user_repository.dart';
import '../auth/auth_service.dart';
import '../shell/nav_items.dart';
import '../../core/l10n/tr.dart';

/// **د پروګرام برخې** — هغه څه چې نه يې کاروئ، مه يې وینئ.
///
/// بدلون سمدلاسه په سایډبار، لټون او ډاشبورډ کې ښکاري — پرته له «ثبت»
/// تڼۍ. ډیټا هېڅکله نه ړنګېږي.
class ModulesPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  const ModulesPage({super.key, required this.db, required this.session});

  @override
  State<ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends State<ModulesPage>
    with LiveReload<ModulesPage> {
  School? _school;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [widget.db.schools], _load);
  }

  Future<void> _load() async {
    final s = await widget.db.select(widget.db.schools).getSingleOrNull();
    if (mounted) setState(() => _school = s);
  }

  Future<void> _set(String key, bool on) async {
    final off = disabledModulesOf(_school);
    final next = on ? off.difference({key}) : {...off, key};
    await widget.db
        .update(widget.db.schools)
        .write(
          SchoolsCompanion(
            // تش متن «هېڅ نه دي بندې» معنا لري؛ `null` «لا نه دي ټاکل شوې».
            disabledModules: Value((next.toList()..sort()).join(',')),
          ),
        );
  }

  /// د برخې نښه او رنګ له منو څخه — چې کارن يې سمدلاسه وپېژني.
  static (IconData, Color) _look(String key) {
    for (final g in buildNav()) {
      for (final i in g.items) {
        if (i.moduleKey == key) return (i.icon, i.color);
      }
    }
    return switch (key) {
      'behaviour' => (Icons.thumbs_up_down_rounded, AppColors.modDiscipline),
      'certificates' => (
        Icons.workspace_premium_rounded,
        AppColors.modStudents,
      ),
      'substitutes' => (Icons.swap_horiz_rounded, AppColors.modTimetable),
      'papers' => (Icons.description_rounded, AppColors.modExams),
      _ => (Icons.widgets_rounded, AppColors.modSettings),
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final off = disabledModulesOf(_school);
    final canEdit = widget.session.can('settings', Perm.edit);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Panel(
        icon: Icons.widgets_rounded,
        color: AppColors.modSettings,
        title: tr('د پروګرام برخې'),
        subtitle: tr(
          'هغه برخې بندې کړئ چې نه يې کاروئ — ډیټا نه ړنګېږي، یوازې پټېږي',
        ),
        child: LayoutBuilder(
          builder: (_, c) {
            final per = (c.maxWidth / 330).floor().clamp(1, 4);
            final w = (c.maxWidth - 12 * (per - 1)) / per;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final m in optionalModules)
                  SizedBox(
                    width: w,
                    child: () {
                      final on = !off.contains(m.key);
                      final (icon, color) = _look(m.key);
                      return Material(
                        color: on
                            ? color.withValues(alpha: 0.06)
                            : p.surfaceAlt,
                        borderRadius: BorderRadius.circular(13),
                        child: SwitchListTile(
                          value: on,
                          onChanged: canEdit ? (v) => _set(m.key, v) : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          secondary: Icon(
                            icon,
                            size: 21,
                            color: on ? color : p.faint,
                          ),
                          title: Text(
                            m.label,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: on ? p.ink : p.muted,
                            ),
                          ),
                          subtitle: Text(
                            m.hint,
                            style: TextStyle(fontSize: 11.5, color: p.muted),
                          ),
                        ),
                      );
                    }(),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
