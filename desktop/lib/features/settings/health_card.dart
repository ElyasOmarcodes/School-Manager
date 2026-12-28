import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/actor.dart';
import '../../data/repositories/health_repository.dart';
import '../../core/l10n/tr.dart';

/// **د ډیټابیس روغتیا** — یوه تڼۍ چې وايي «هر څه سم دي» یا دقیقاً
/// ښیي چې څه نه جوړېږي، او که بې‌خطره وي پخپله يې سموي.
class HealthCard extends StatefulWidget {
  final AppDatabase db;
  final Actor by;
  final bool canFix;

  /// د ډیټابیس شاوخوا: ډیسک، نېټه، پوښۍ ([SafetyCheck]).
  final Future<List<HealthIssue>> Function()? around;

  const HealthCard({
    super.key,
    required this.db,
    required this.by,
    this.canFix = true,
    this.around,
  });

  @override
  State<HealthCard> createState() => _HealthCardState();
}

class _HealthCardState extends State<HealthCard> {
  late final _repo = HealthRepository(widget.db);
  HealthReport? _report;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    final r = await _repo.check();
    if (!mounted) return;
    setState(() {
      _report = r;
      _busy = false;
    });
    // ډیسک ښايي ورو ځواب ورکړي — پاتې پایله دې ورته انتظار نه کوي.
    final more = await widget.around?.call() ?? const [];
    if (mounted && more.isNotEmpty) setState(() => _report = r.plus(more));
  }

  Future<void> _fix(List<HealthIssue> issues) async {
    setState(() => _busy = true);
    for (final i in issues) {
      await _repo.fix(i.key, by: widget.by);
    }
    if (!mounted) return;
    await _check();
    if (!mounted) return;
    final left = _report!.issues.where((i) => i.fixable).length;
    showToast(
      context,
      left == 0
          ? tr('سم شول — ډیټابیس اوس همغږی دی.')
          : tr('ځینې موندنې لا پاتې دي.'),
      color: left == 0 ? AppColors.success : AppColors.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final r = _report;
    final fixable = [...?r?.issues.where((i) => i.fixable)];
    final (Color c, IconData icon, String title) = r == null
        ? (p.muted, Icons.health_and_safety_rounded, tr('کتل کېږي…'))
        : !r.fileOk
        ? (
            AppColors.danger,
            Icons.dangerous_rounded,
            tr('فایل زیانمن دی — وروستی بیک‌اپ بېرته راولئ'),
          )
        : r.healthy
        ? (AppColors.success, Icons.verified_rounded, tr('هر څه سم دي'))
        : (
            AppColors.warning,
            Icons.build_circle_rounded,
            tr('{0} موندنې پاملرنه غواړي', [
              l.num(r.issues.where((i) => i.severity != 'info').length),
            ]),
          );

    return Panel(
      title: tr('د ډیټابیس روغتیا'),
      icon: Icons.health_and_safety_rounded,
      color: AppColors.modSettings,
      subtitle: tr('ګوري چې ټولې برخې یوه له بلې سره سمون خوري'),
      actions: [
        TextButton.icon(
          onPressed: _busy ? null : _check,
          icon: const Icon(Icons.refresh_rounded, size: 17),
          label: Text(tr('بیا وګوره')),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppTheme.radius),
            ),
            child: Row(
              children: [
                Icon(icon, color: c, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                      if (r != null)
                        Text(
                          tr('{0} جدولونه · {1} کرښې وکتل شوې', [
                            l.num(r.tables),
                            l.grouped(r.rows),
                          ]),
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                    ],
                  ),
                ),
                if (widget.canFix && fixable.isNotEmpty)
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _fix(fixable),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                    label: Text(tr('ټول سم کړه')),
                  ),
              ],
            ),
          ),
          for (final i in r?.issues ?? const <HealthIssue>[]) _row(i, p, l),
        ],
      ),
    );
  }

  Widget _row(HealthIssue i, AppPalette p, AppLocale l) {
    final (Color c, IconData icon) = switch (i.severity) {
      'error' => (AppColors.danger, Icons.error_outline_rounded),
      'warn' => (AppColors.warning, Icons.warning_amber_rounded),
      _ => (AppColors.info, Icons.info_outline_rounded),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: c),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        i.title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (i.count > 0) Pill(color: c, text: l.num(i.count)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  i.detail,
                  style: TextStyle(fontSize: 12, height: 1.7, color: p.muted),
                ),
              ],
            ),
          ),
          if (i.fixable && widget.canFix)
            TextButton(
              onPressed: _busy ? null : () => _fix([i]),
              child: Text(tr('سم يې کړه')),
            ),
        ],
      ),
    );
  }
}
