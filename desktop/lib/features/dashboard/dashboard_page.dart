import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../core/platform/system_bridge.dart';
import '../../data/db/backup.dart';
import '../../data/db/safety.dart';
import '../../data/repositories/health_repository.dart';
import '../../data/db/database.dart';
import '../../data/repositories/dashboard_repository.dart';
import '../../widgets/data_table_view.dart';
import '../attendance/live_attendance.dart';
import '../attendance/live_badge.dart';
import '../../core/l10n/tr.dart';

/// **د ډاشبورډ یو کلیک — چېرته ځي.**
///
/// ډاشبورډ یوازې د شمېرو یوه تخته نه ده؛ د پاڼو یوه دروازه ده. کله
/// چې مدیر «نن غیرحاضر ۴۷» ویني، بله پوښتنه يې تل یوه ده: **کوم
/// څلوېښت اووه؟** که کلیک کار ونه کړي، هغه بیا سایډبار، بیا ناسته،
/// بیا فلټر — درې ګامه چې ځواب يې مخې ته پروت و.
class DashboardLink {
  final String route;

  /// د حاضرۍ لیست کوم حالت ښکاره کړي — `present` | `absent` |
  /// `late` | `leave`.
  final String? status;

  /// مستقیم یو شاګرد پرانیزي — د «پاملرنې لیست» کرښې يې کاروي.
  final int? studentId;

  const DashboardLink(this.route, {this.status, this.studentId});
}

/// **ژوندی ډاشبورډ.** د ډیټابیس هر بدلون سره پخپله نوی کېږي — که یو
/// استاد د مبایل له لارې حاضري واخلي، شمېره همدلته بدلېږي.
class LiveDashboard extends StatefulWidget {
  final AppDatabase db;
  final String userName;
  final Set<String> disabled;
  final bool Function(String module) canView;
  final String? backupPath;

  /// د ډیټابیس ځای — د کمپیوټر خطرونه (ډک ډیسک، غلطه نېټه…) پرې ګورو.
  final String? databasePath;
  final SystemBridge? system;
  final ValueChanged<DashboardLink> onOpen;

  /// د پیل ګامونه یوازې مدیر ته — نور يې نه شي سمولی.
  final bool showSetup;

  /// د ازموینې لپاره — چې «نن» ثابت وي.
  final DateTime Function() clock;

  const LiveDashboard({
    super.key,
    required this.db,
    required this.userName,
    required this.disabled,
    required this.canView,
    required this.onOpen,
    this.backupPath,
    this.databasePath,
    this.system,
    this.showSetup = false,
    this.clock = appNow,
  });

  @override
  State<LiveDashboard> createState() => _LiveDashboardState();
}

class _LiveDashboardState extends State<LiveDashboard>
    with LiveReload<LiveDashboard> {
  late final _repo = DashboardRepository(widget.db);
  DashboardData? _data;
  List<HealthIssue> _risks = const [];
  DateTime? _risksAt;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, _repo.watched, _load);
  }

  @override
  void didUpdateWidget(LiveDashboard old) {
    super.didUpdateWidget(old);
    if (old.disabled != widget.disabled ||
        old.backupPath != widget.backupPath) {
      _load();
    }
  }

  Future<void> _load() async {
    DateTime? last;
    final dir = widget.backupPath;
    if (dir != null) {
      final list = await DatabaseBackup.list(dir);
      if (list.isNotEmpty) last = list.first.takenAt;
    }
    final d = await _repo.load(
      risks: _risks,
      now: widget.clock(),
      disabled: widget.disabled,
      lastBackup: last,
    );
    if (!mounted) return;
    setState(() => _data = d);
    unawaited(_checkComputer());
  }

  /// ډیسک، نېټه، پوښۍ — وروسته له دې چې پاڼه ښکاره شي، او په لسو دقیقو کې
  /// یو ځل: ورو ډرایو باید ډاشبورډ ونه دروي.
  Future<void> _checkComputer() async {
    final path = widget.databasePath, last = _risksAt;
    if (path == null ||
        last != null && DateTime.now().difference(last).inMinutes < 10) {
      return;
    }
    _risksAt = DateTime.now();
    final found = await SafetyCheck.run(
      db: widget.db,
      databasePath: path,
      backupPath: widget.backupPath,
      system: widget.system,
      now: widget.clock(),
    );
    if (!mounted || found.isEmpty && _risks.isEmpty) return;
    _risks = found;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    return DashboardPage(
      data: d,
      userName: widget.userName,
      now: widget.clock(),
      canView: widget.canView,
      showSetup: widget.showSetup,
      onOpen: widget.onOpen,
    );
  }
}

/// **ډاشبورډ — درې پوښتنې، په همدې ترتیب:**
///
///   ۱. نن څه حال دی؟ (پورتني کارتونه)
///   ۲. اوس څه وکړم؟ (کارونه، د هر یوه تڼۍ سره)
///   ۳. راتلونکي کې څه دي؟ (نېټې، ډېر غیرحاضر، پیسې)
///
/// هر څه چې دې دریو ته ځواب نه وي، دلته نشته.
class DashboardPage extends StatelessWidget {
  final DashboardData data;
  final String userName;
  final DateTime now;
  final bool Function(String module) canView;
  final bool showSetup;

  /// **هر توکی تعاملي دی.** که `null` وي، ډاشبورډ یوازې لوستل کېږي.
  final ValueChanged<DashboardLink>? onOpen;

  const DashboardPage({
    super.key,
    required this.data,
    required this.userName,
    required this.now,
    this.canView = _allowAll,
    this.showSetup = false,
    this.onOpen,
  });

  static bool _allowAll(String _) => true;

  void _open(String route, {String? status, int? studentId}) =>
      onOpen?.call(DashboardLink(route, status: status, studentId: studentId));

  @override
  Widget build(BuildContext context) {
    // هغه کار مه ښیه چې پاڼه يې دا کارن نه شي پرانیستی.
    final tasks = [
      for (final t in data.tasks)
        if (canView(_moduleOf(t))) t,
    ];
    final setup = showSetup && !data.setupDone;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _LiveStrip(),
          FadeSlideIn(child: _Greeting(page: this)),
          const SizedBox(height: 18),
          FadeSlideIn(
            delay: AppMotion.staggerFor(1),
            child: _KpiRow(page: this),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              final right = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (setup) ...[
                    _SetupCard(data: data, open: _open),
                    const SizedBox(height: 16),
                  ],
                  _TasksCard(tasks: tasks, open: _open),
                  const SizedBox(height: 16),
                  _WeekCard(data: data, open: _open),
                ],
              );
              final left = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _UpcomingCard(data: data, now: now, open: _open),
                  if (canView('cash') || canView('fees')) ...[
                    const SizedBox(height: 16),
                    _MoneyCard(data: data, now: now, open: _open),
                  ],
                  const SizedBox(height: 16),
                  _ChronicCard(data: data, open: _open),
                ],
              );
              if (c.maxWidth < 900) {
                return Column(
                  children: [right, const SizedBox(height: 16), left],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: right),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: left),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  static String _moduleOf(DashTask t) => switch (t.key) {
    'behaviour' => 'behaviour',
    _ =>
      t.route.split('/').where((e) => e.isNotEmpty).first.replaceAll('-', '_'),
  };
}

/// د ژوندۍ حاضرۍ کرښه — نښه او د پرمختګ کرښه.
class _LiveStrip extends StatelessWidget {
  const _LiveStrip();

  @override
  Widget build(BuildContext context) {
    final live = LiveAttendanceScope.maybeOf(context);
    if (live == null || !live.isLive) return const SizedBox.shrink();

    final p = context.palette;
    final totals = live.totals;
    final ratio = totals.target == 0 ? 0.0 : totals.marked / totals.target;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const LiveBadge(),
            const SizedBox(width: 16),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
                  duration: AppMotion.slow,
                  curve: AppMotion.emphasized,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 6,
                    backgroundColor: p.surfaceAlt,
                    valueColor: const AlwaysStoppedAnimation(AppColors.success),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Text(
              tr('سکینر روان دی — پر هره پاڼه کار کوي.'),
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ښه راغلاست — نېټه، د ورځې حالت، او څلور چټکې تڼۍ
// ═══════════════════════════════════════════════════════════

class _Greeting extends StatelessWidget {
  final DashboardPage page;
  const _Greeting({required this.page});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = page.data;
    final h = page.now.hour;
    final hello = h < 11
        ? tr('سهار مو په خیر')
        : h < 16
        ? tr('ورځ مو په خیر')
        : tr('ماښام مو په خیر');
    final (String day, Color c, IconData icon) = d.holiday != null
        ? (
            tr('رخصتي: {0}', [d.holiday]),
            AppColors.danger,
            Icons.celebration_rounded,
          )
        : d.isWeekend
        ? (tr('د اونۍ رخصتي'), AppColors.warning, Icons.weekend_rounded)
        : (tr('درسي ورځ'), AppColors.success, Icons.school_rounded);

    final actions = <(String, IconData, Color, String, String)>[
      (
        tr('حاضري'),
        Icons.fact_check_rounded,
        AppColors.modAttendance,
        '/attendance',
        'attendance',
      ),
      (
        tr('نوی شاګرد'),
        Icons.person_add_rounded,
        AppColors.modStudents,
        '/students/enroll',
        'students',
      ),
      (
        tr('فیس اخیستل'),
        Icons.payments_rounded,
        AppColors.modFees,
        '/fees',
        'fees',
      ),
      (
        tr('پیغام'),
        Icons.campaign_rounded,
        AppColors.modMessages,
        '/messages',
        'messages',
      ),
    ].where((a) => page.canView(a.$5)).toList();

    return LayoutBuilder(
      builder: (context, box) {
        final head = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('{0}، {1}', [hello, page.userName]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    context.cal.full(page.now),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: p.muted),
                  ),
                ),
                const SizedBox(width: 10),
                Pill(icon: icon, color: c, text: day),
              ],
            ),
          ],
        );
        final buttons = Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            for (final (label, icon, color, route, _) in actions)
              OutlinedButton.icon(
                onPressed: () => page._open(route),
                style: OutlinedButton.styleFrom(
                  backgroundColor: p.surface,
                  side: BorderSide(color: p.line),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
                icon: Icon(icon, size: 17, color: color),
                label: Text(label, style: const TextStyle(fontSize: 13)),
              ),
          ],
        );
        if (box.maxWidth < 980) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [head, const SizedBox(height: 14), buttons],
          );
        }
        return Row(
          children: [
            Expanded(child: head),
            buttons,
          ],
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  پورتني کارتونه
// ═══════════════════════════════════════════════════════════

class _KpiRow extends StatelessWidget {
  final DashboardPage page;
  const _KpiRow({required this.page});

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final d = page.data;
    final p = context.palette;
    final taken = d.marked > 0;

    final cards = <Widget>[
      if (page.canView('students'))
        _Kpi(
          label: tr('شاګردان'),
          value: l.grouped(d.students),
          note: tr('{0} استادان · {1} کارمندان', [
            l.num(d.teachers),
            l.num(d.staff),
          ]),
          icon: Icons.school_rounded,
          color: AppColors.primary,
          onTap: () => page._open('/students'),
        ),
      if (page.canView('attendance')) ...[
        _Kpi(
          label: tr('نن حاضر'),
          value: taken ? l.num(d.here) : '—',
          note: taken
              ? tr('{0}٪ له {1} نښه شویو', [
                  l.num(d.presentPercent.round()),
                  l.num(d.marked),
                ])
              : tr('لا نه ده اخیستل شوې'),
          icon: Icons.check_circle_rounded,
          color: AppColors.success,
          progress: taken ? d.presentPercent / 100 : null,
          onTap: () => page._open('/attendance/today', status: 'present'),
        ),
        _Kpi(
          label: tr('نن غیرحاضر'),
          value: taken ? l.num(d.today.absent) : '—',
          note: tr('{0} ناوخته · {1} رخصت', [
            l.num(d.today.late),
            l.num(d.today.onLeave),
          ]),
          icon: Icons.cancel_rounded,
          color: AppColors.danger,
          onTap: () => page._open('/attendance/today', status: 'absent'),
        ),
      ],
      if (page.canView('fees'))
        _Kpi(
          label: tr('راټول شوی فیس'),
          value: d.feesPayable == 0
              ? '—'
              : tr('{0}٪', [l.num(d.feePercent.round())]),
          note: d.feesPayable == 0
              ? tr('د دې میاشتې بلونه نشته')
              : tr('{0} له {1} ؋', [
                  l.grouped(d.feesCollected),
                  l.grouped(d.feesPayable),
                ]),
          icon: Icons.payments_rounded,
          color: AppColors.warning,
          progress: d.feesPayable == 0 ? null : d.feePercent / 100,
          onTap: () => page._open('/fees'),
        ),
      if (page.canView('cash'))
        _Kpi(
          label: tr('په صندوق کې'),
          value: l.grouped(d.balance),
          note: tr('افغانۍ — تر نن پورې'),
          icon: Icons.savings_rounded,
          color: AppColors.info,
          valueColor: d.balance < 0 ? AppColors.danger : p.ink,
          onTap: () => page._open('/cash'),
        ),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, c) {
        const gap = 14.0;
        final per = c.maxWidth / cards.length < 176
            ? (cards.length / 2).ceil()
            : cards.length;
        final w = (c.maxWidth - gap * (per - 1)) / per;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final x in cards) SizedBox(width: w, child: x)],
        );
      },
    );
  }
}

class _Kpi extends StatefulWidget {
  final String label;
  final String value;
  final String note;
  final IconData icon;
  final Color color;
  final Color? valueColor;
  final double? progress;
  final VoidCallback onTap;

  const _Kpi({
    required this.label,
    required this.value,
    required this.note,
    required this.icon,
    required this.color,
    required this.onTap,
    this.valueColor,
    this.progress,
  });

  @override
  State<_Kpi> createState() => _KpiState();
}

class _KpiState extends State<_Kpi> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = widget;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: w.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(
              color: _hover ? w.color.withValues(alpha: 0.55) : p.line,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: w.color.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(w.icon, size: 17, color: w.color),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      w.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.inkSoft,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: _hover ? w.color : p.faint,
                  ),
                ],
              ),
              const SizedBox(height: 11),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  w.value,
                  style: TextStyle(
                    fontSize: 27,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: w.valueColor ?? p.ink,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              SizedBox(
                height: 5,
                child: w.progress == null
                    ? null
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: w.progress!.clamp(0, 1),
                          backgroundColor: w.color.withValues(alpha: 0.14),
                          valueColor: AlwaysStoppedAnimation(w.color),
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                w.note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _Open = void Function(String route, {String? status, int? studentId});

// ═══════════════════════════════════════════════════════════
//  اوس څه وکړم؟
// ═══════════════════════════════════════════════════════════

(IconData, Color) _taskLook(String key) => switch (key) {
  'attendance' => (Icons.fact_check_rounded, AppColors.modAttendance),
  'substitute' => (Icons.swap_horiz_rounded, AppColors.modTimetable),
  'leave' => (Icons.event_available_rounded, AppColors.modLeave),
  'notify' => (Icons.campaign_rounded, AppColors.modMessages),
  'behaviour' => (Icons.report_rounded, AppColors.modDiscipline),
  'hifz' => (Icons.auto_stories_rounded, AppColors.modHifz),
  'fees' => (Icons.payments_rounded, AppColors.modFees),
  'exam' => (Icons.assignment_rounded, AppColors.modExams),
  'library' => (Icons.local_library_rounded, AppColors.modLibrary),
  'inventory' => (Icons.inventory_2_rounded, AppColors.modInventory),
  'cards' => (Icons.qr_code_2_rounded, AppColors.modIdCards),
  'backup' => (Icons.save_rounded, AppColors.warning),
  'safety' => (Icons.shield_rounded, AppColors.danger),
  _ => (Icons.task_alt_rounded, AppColors.primary),
};

class _TasksCard extends StatelessWidget {
  final List<DashTask> tasks;
  final _Open open;
  const _TasksCard({required this.tasks, required this.open});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    return Panel(
      icon: Icons.checklist_rounded,
      title: tr('اوس څه وکړم؟'),
      subtitle: tasks.isEmpty
          ? null
          : tr('پر هر کار کېکاږئ — سم هغه پاڼه پرانیستل کېږي'),
      actions: [
        if (tasks.isNotEmpty)
          Pill(color: AppColors.primary, text: l.num(tasks.length)),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: tasks.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 26),
              child: Column(
                children: [
                  const Icon(
                    Icons.task_alt_rounded,
                    size: 34,
                    color: AppColors.success,
                  ),
                  const SizedBox(height: 9),
                  Text(
                    tr('اوس هېڅ کار ستاسو په تمه نه دی.'),
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                for (final t in tasks)
                  _RowButton(
                    icon: _taskLook(t.key).$1,
                    color: _taskLook(t.key).$2,
                    title: t.title,
                    detail: t.detail,
                    onTap: () => open(t.route),
                    trailing: t.count > 0 && t.key != 'backup'
                        ? Pill(
                            color: t.priority == 'high'
                                ? AppColors.danger
                                : _taskLook(t.key).$2,
                            text: l.num(t.count),
                          )
                        : t.priority == 'high'
                        ? Pill(color: AppColors.danger, text: tr('مهم'))
                        : null,
                  ),
              ],
            ),
    );
  }
}

class _RowButton extends StatefulWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? detail;
  final Widget? trailing;
  final Widget? leading;
  final VoidCallback? onTap;
  const _RowButton({
    required this.icon,
    required this.color,
    required this.title,
    this.detail,
    this.trailing,
    this.leading,
    this.onTap,
  });

  @override
  State<_RowButton> createState() => _RowButtonState();
}

class _RowButtonState extends State<_RowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final w = widget;
    return MouseRegion(
      cursor: w.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: w.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: _hover && w.onTap != null ? p.surfaceAlt : null,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            children: [
              w.leading ??
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: w.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(w.icon, size: 18, color: w.color),
                  ),
              const SizedBox(width: 12),
              Expanded(child: TwoLine(w.title, w.detail)),
              if (w.trailing != null) ...[
                const SizedBox(width: 10),
                w.trailing!,
              ],
              if (w.onTap != null) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: _hover ? w.color : p.faint,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  د پیل ګامونه
// ═══════════════════════════════════════════════════════════

class _SetupCard extends StatelessWidget {
  final DashboardData data;
  final _Open open;
  const _SetupCard({required this.data, required this.open});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final done = data.setup.length - data.setupLeft;
    final next = data.setup.firstWhere((s) => !s.done);

    return Panel(
      icon: Icons.rocket_launch_rounded,
      color: AppColors.accent,
      title: tr('د پیل ګامونه'),
      subtitle: tr('{0} له {1} بشپړ شوي — بل ګام: {2}', [
        l.num(done),
        l.num(data.setup.length),
        next.title,
      ]),
      actions: [
        SizedBox(
          width: 110,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: done / data.setup.length,
              minHeight: 7,
              backgroundColor: p.surfaceAlt,
              valueColor: const AlwaysStoppedAnimation(AppColors.success),
            ),
          ),
        ),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        children: [
          for (final s in data.setup.where((s) => !s.done).take(4))
            _RowButton(
              icon: Icons.radio_button_unchecked_rounded,
              color: s == next ? AppColors.primary : p.faint,
              title: s.title,
              detail: s.hint,
              onTap: () => open(s.route),
              trailing: s == next
                  ? Pill(
                      color: AppColors.primary,
                      text: tr('له دې پیل وکړئ'),
                      filled: true,
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  د تېرو درسي ورځو حاضري
// ═══════════════════════════════════════════════════════════

class _WeekCard extends StatelessWidget {
  final DashboardData data;
  final _Open open;
  const _WeekCard({required this.data, required this.open});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final any = data.week.any((b) => b.taken);
    final taken = data.week.where((b) => b.taken).toList();
    final avg = taken.isEmpty
        ? 0.0
        : taken.fold(0.0, (a, b) => a + b.percent) / taken.length;

    return Panel(
      icon: Icons.bar_chart_rounded,
      color: AppColors.modAttendance,
      title: tr('د وروستیو درسي ورځو حاضري'),
      subtitle: any ? tr('منځنۍ کچه {0}٪', [l.num(avg.round())]) : null,
      actions: [
        TextButton(
          onPressed: () => open('/reports'),
          child: Text(tr('بشپړ راپور'), style: const TextStyle(fontSize: 12.5)),
        ),
      ],
      child: !any
          ? EmptyState(
              icon: Icons.bar_chart_rounded,
              text: tr('لا حاضري نه ده ثبت شوې'),
            )
          : SizedBox(
              height: 190,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final b in data.week)
                    Expanded(child: _bar(context, b, l, p)),
                ],
              ),
            ),
    );
  }

  Widget _bar(BuildContext context, DayBar b, AppLocale l, AppPalette p) {
    final cal = context.cal;
    // یو رنګ د ټولو لپاره؛ ټیټه ورځ (تر ۷۵٪ کم) د سور نښې سره.
    final low = b.taken && b.percent < 75;
    return Tooltip(
      message: b.taken
          ? tr('{0} — {1}٪', [
              cal.full(b.date),
              l.num(b.percent.toStringAsFixed(1)),
            ])
          : tr('{0} — حاضري نه ده اخیستل شوې', [cal.full(b.date)]),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (low)
                const Icon(
                  Icons.arrow_downward_rounded,
                  size: 12,
                  color: AppColors.danger,
                ),
              Text(
                b.taken ? tr('{0}٪', [l.num(b.percent.round())]) : '—',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: b.taken ? p.ink : p.faint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: 34,
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                  ),
                ),
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: (b.percent / 100).clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: low ? AppColors.danger : AppColors.success,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(height: 1, color: p.lineStrong),
          const SizedBox(height: 7),
          Text(
            cal.weekday(b.date),
            style: TextStyle(fontSize: 12, color: p.inkSoft),
          ),
          Text(
            l.num(cal.parts(b.date).day),
            style: TextStyle(fontSize: 11, color: p.faint),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  راتلونکې ورځې
// ═══════════════════════════════════════════════════════════

class _UpcomingCard extends StatelessWidget {
  final DashboardData data;
  final DateTime now;
  final _Open open;
  const _UpcomingCard({
    required this.data,
    required this.now,
    required this.open,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final cal = context.cal;
    final today = DateTime(now.year, now.month, now.day);

    String when(DateTime d) {
      final n = DateTime(d.year, d.month, d.day).difference(today).inDays;
      return n <= 0
          ? tr('نن')
          : n == 1
          ? tr('سبا')
          : tr('{0} پاتې', [l.days(n)]);
    }

    return Panel(
      icon: Icons.event_rounded,
      color: AppColors.modCalendar,
      title: tr('راتلونکې ورځې'),
      actions: [
        TextButton(
          onPressed: () => open('/attendance/holidays'),
          child: Text(tr('کلیز'), style: const TextStyle(fontSize: 12.5)),
        ),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: data.upcoming.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                tr('په راتلونکو ۳۰ ورځو کې هېڅ نشته.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
            )
          : Column(
              children: [
                for (final u in data.upcoming.take(5))
                  () {
                    final (
                      IconData i,
                      Color c,
                      String kind,
                      String route,
                    ) = switch (u.kind) {
                      'holiday' => (
                        Icons.celebration_rounded,
                        AppColors.danger,
                        tr('رخصتي'),
                        '/attendance/holidays',
                      ),
                      'exam' => (
                        Icons.assignment_rounded,
                        AppColors.modExams,
                        tr('ازموینه'),
                        '/exams',
                      ),
                      _ => (
                        Icons.groups_rounded,
                        AppColors.modCalendar,
                        tr('پېښه'),
                        '/attendance/holidays',
                      ),
                    };
                    return _RowButton(
                      icon: i,
                      color: c,
                      title: u.title,
                      detail: [
                        kind,
                        cal.range(u.date, u.to ?? u.date),
                        if ((u.detail ?? '').isNotEmpty) l.num(u.detail!),
                      ].join(' · '),
                      onTap: () => open(route),
                      trailing: Text(
                        when(u.date),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: p.inkSoft,
                        ),
                      ),
                    );
                  }(),
              ],
            ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  د دې میاشتې پیسې
// ═══════════════════════════════════════════════════════════

class _MoneyCard extends StatelessWidget {
  final DashboardData data;
  final DateTime now;
  final _Open open;
  const _MoneyCard({required this.data, required this.now, required this.open});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final top = [data.cashIn, data.cashOut, 1].reduce((a, b) => a > b ? a : b);
    final net = data.cashIn - data.cashOut;

    Widget line(String label, int v, Color c, IconData i) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(i, size: 15, color: c),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 12.5, color: p.inkSoft)),
              const Spacer(),
              Text(
                money(l, v),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v / top,
              minHeight: 9,
              backgroundColor: p.surfaceAlt,
              valueColor: AlwaysStoppedAnimation(c),
            ),
          ),
        ],
      ),
    );

    return Panel(
      icon: Icons.account_balance_wallet_rounded,
      color: AppColors.modFees,
      title: tr('د دې میاشتې پیسې'),
      subtitle: context.cal.monthYear(now),
      actions: [
        TextButton(
          onPressed: () => open('/cash'),
          child: Text(tr('صندوق'), style: const TextStyle(fontSize: 12.5)),
        ),
      ],
      child: Column(
        children: [
          line(
            tr('راغلې'),
            data.cashIn,
            AppColors.success,
            Icons.south_west_rounded,
          ),
          line(
            tr('تللې'),
            data.cashOut,
            AppColors.danger,
            Icons.north_east_rounded,
          ),
          Row(
            children: [
              Text(
                tr('پاتې'),
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
              const Spacer(),
              Text(
                money(l, net),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: net < 0 ? AppColors.danger : AppColors.success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ډېر غیرحاضر شاګردان
// ═══════════════════════════════════════════════════════════

class _ChronicCard extends StatelessWidget {
  final DashboardData data;
  final _Open open;
  const _ChronicCard({required this.data, required this.open});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final list = data.chronic;
    return Panel(
      icon: Icons.event_busy_rounded,
      color: AppColors.danger,
      title: tr('ډېر غیرحاضر شاګردان'),
      subtitle: tr('په دې میاشت کې درې ورځې یا زیات'),
      actions: [
        if (list.length > 5)
          TextButton(
            onPressed: () => open('/reports'),
            child: Text(
              tr('ټول ({0})', [l.num(list.length)]),
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
      ],
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: list.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                tr('هېڅوک نشته — ډېره ښه.'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
            )
          : Column(
              children: [
                for (final a in list.take(5))
                  _RowButton(
                    icon: Icons.person_rounded,
                    leading: AvatarCell(
                      name: a.name,
                      size: 36,
                      color: AppColors.danger,
                    ),
                    color: AppColors.danger,
                    title: a.name,
                    detail: a.className,
                    onTap: () => open('/students', studentId: a.id),
                    trailing: Pill(
                      color: a.monthly >= 5
                          ? AppColors.danger
                          : AppColors.warning,
                      text: l.days(a.monthly),
                    ),
                  ),
              ],
            ),
    );
  }
}
