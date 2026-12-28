import 'package:flutter/material.dart';

import '../../core/widgets/date_field.dart';
import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/calendars.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/actor.dart';
import '../../data/repositories/event_repository.dart';
import '../../data/repositories/holiday_repository.dart';
import 'event_dialog.dart';
import '../../core/l10n/tr.dart';

/// ═══════════════════════════════════════════════════════════
///  **د رخصتیو کلیز.**
///
///  **ولې دا پاڼه پکار وه؟**
///
///  رسمي رخصتي **د ورځې** ځانګړتیا ده، نه **د شاګرد**. مخکې زموږ
///  سیستم یوازې دا پوښتنه ځوابولی شوه: «دا شاګرد نن حاضر و؟» — نو
///  د اختر ورځ به یا هېڅ نه وه ثبته (او رپوټ به يې «نه‌نښه‌شوې»
///  ګڼله)، یا مدیر به درې سوه ځله «رخصت» نښه کاوه. دواړه غلط دي:
///  لومړی معلومات ورکوي، دویم د ورځې مانا شاګرد ته لېږدوي.
///
///  **د ښودنې لار — کلیز، نه لیست.**
///
///  یو لیست وايي «۲۰۲۶/۳/۲۰ تر ۲۰۲۶/۳/۲۳». یو کلیز وايي **دا** —
///  او سترګه سمدستي ویني چې څلور ورځې دي، له کومې اونۍ سره لګېږي،
///  او د جمعې سره یو ځای څو ورځې کار نه کېږي. د نېټو په اړه هره
///  پوښتنه د کلیز پر مخ ژر ځواب مومي.
/// ═══════════════════════════════════════════════════════════
class HolidaysPage extends StatefulWidget {
  final HolidayRepository holidays;
  final AcademicRepository academic;
  final bool canEdit;
  final int byUserId;

  /// د تفتیش تاریخچې لپاره — چا پېښه ثبته کړه.
  final Actor actor;

  /// د ازموینو لپاره — چې «نن» ثابته وي.
  final DateTime Function() clock;

  const HolidaysPage({
    super.key,
    required this.holidays,
    required this.academic,
    this.canEdit = true,
    this.byUserId = 1,
    this.actor = Actor.system,
    this.clock = appNow,
  });

  @override
  State<HolidaysPage> createState() => _HolidaysPageState();
}

class _HolidaysPageState extends State<HolidaysPage>
    with LiveReload<HolidaysPage> {
  late final _eventRepo = EventRepository(widget.holidays.db);

  /// **د ټاکل شوي کلیز میاشت** — د هغې لومړۍ ورځ، د میلادي نېټې په
  /// بڼه. پخوا دا میلادي میاشت وه، خو سرلیک يې «عقرب» لیکه — یعنې
  /// جدول د نومبر ورځې ښودلې (نن «۳» و، نه «۱۲ عقرب»). اوس جدول،
  /// سرلیک او رخصتۍ ټول د یوه کلیز له مخې دي.
  DateTime? _anchor;
  CalendarSystem? _system;

  AppCalendar get _cal => context.cal;
  DateParts get _parts => _cal.parts(_anchor!);
  int get _length => _cal.daysInMonth(_parts.year, _parts.month);
  DateTime _dayOf(int n) => _cal.toGregorian(_parts.year, _parts.month, n);

  DateTime _firstOfMonthContaining(DateTime g) {
    final d = _cal.parts(g);
    return _cal.toGregorian(d.year, d.month, 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // که کلیز بدل شي، هماغه ورځ ساتو خو د نوي کلیز میاشتې ته ځو.
    final system = _cal.system;
    if (_system != system) {
      _anchor = _firstOfMonthContaining(_anchor ?? widget.clock());
      _system = system;
      _load();
    }
  }

  List<Holiday> _all = const [];
  List<CalendarEvent> _events = const [];
  Set<int> _weekend = const {4, 5};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final db = widget.holidays.db;
    watchTables(db, [db.holidays, db.calendarEvents, db.schools], _load);
  }

  Future<void> _load() async {
    final (from, to) = (_dayOf(1), _dayOf(_length));
    final all = await widget.holidays.all();
    final events = await _eventRepo.between(from, to);
    final school = await widget.academic.school();
    final weekend = weekendSet(school?.weekendDays);
    if (!mounted) return;
    setState(() {
      _all = all;
      _events = events;
      _weekend = weekend;
      _loading = false;
    });
  }

  /// د دې میاشتې هغه ورځې چې رخصتي دي → کومه رخصتي.
  Map<int, Holiday> get _daysOfMonth {
    final out = <int, Holiday>{};
    final last = _length;
    for (var d = 1; d <= last; d++) {
      final day = _dayOf(d);
      for (final h in _all) {
        if (HolidayRepository.covers(h, day)) {
          out[d] = h;
          break;
        }
      }
    }
    return out;
  }

  void _shift(int by) {
    var y = _parts.year;
    var m = _parts.month + by;
    if (m < 1) {
      m = 12;
      y--;
    } else if (m > 12) {
      m = 1;
      y++;
    }
    _goTo(_cal.toGregorian(y, m, 1));
  }

  void _goTo(DateTime first) {
    setState(() => _anchor = first);
    _load();
  }

  /// د دې میاشتې پېښې، د ورځې له مخې.
  Map<int, List<CalendarEvent>> get _eventsOfMonth {
    final out = <int, List<CalendarEvent>>{};
    for (final e in _events) {
      (out[_cal.parts(e.date).day] ??= []).add(e);
    }
    return out;
  }

  Future<void> _editEvent({CalendarEvent? existing, DateTime? date}) =>
      showDialog<bool>(
        context: context,
        builder: (_) => EventDialog(
          events: _eventRepo,
          by: widget.actor,
          existing: existing,
          date: date ?? _defaultDay,
        ),
      );

  /// نوې پېښه: نن — یا که بله میاشت پرانیستې وي، د هغې لومړۍ ورځ.
  DateTime get _defaultDay {
    final now = widget.clock();
    return _firstOfMonthContaining(now) == _anchor ? now : _anchor!;
  }

  /// پر یوه ورځ کلیک: دلته څه دي، او څه ورزیاتولی شم؟
  Future<void> _openDay(int d, Holiday? holiday) async {
    final day = _dayOf(d);
    final choice = await showDialog<Object>(
      context: context,
      builder: (_) => _DayDialog(
        day: day,
        holiday: holiday,
        events: _eventsOfMonth[d] ?? const [],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case final Holiday h:
        await _edit(existing: h);
      case final CalendarEvent e:
        await _editEvent(existing: e);
      case 'holiday':
        await _edit(preset: day);
      case 'event':
        await _editEvent(date: day);
    }
  }

  Future<void> _edit({Holiday? existing, DateTime? preset}) async {
    final r = await showDialog<_HolidayDraft>(
      context: context,
      builder: (_) => _HolidayDialog(existing: existing, preset: preset),
    );
    if (r == null) return;

    if (r.delete && existing != null) {
      await widget.holidays.remove(existing.id);
    } else if (existing == null) {
      await widget.holidays.add(
        name: r.name,
        fromDate: r.from,
        toDate: r.to,
        kind: r.kind,
        note: r.note,
        isAnnual: r.isAnnual,
        byUserId: widget.byUserId,
      );
    } else {
      await widget.holidays.update(
        id: existing.id,
        name: r.name,
        fromDate: r.from,
        toDate: r.to,
        kind: r.kind,
        note: r.note ?? '',
        isAnnual: r.isAnnual,
      );
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    final s = S.of(context);
    final locale = s.locale;
    final p = context.palette;
    final marked = _daysOfMonth;

    // د دې میاشتې رخصتۍ — د څنګ لیست لپاره.
    final ofMonth = <Holiday>[];
    for (final h in marked.values) {
      if (!ofMonth.contains(h)) ofMonth.add(h);
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: Row(
              children: [
                Text(
                  tr('د ښوونځي کلیز'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
                const SizedBox(width: 14),
                _MonthNav(
                  label: _cal.monthYear(_anchor!),
                  onPrev: () => _shift(-1),
                  onNext: () => _shift(1),
                  onToday: () => _goTo(_firstOfMonthContaining(widget.clock())),
                ),
                const Spacer(),
                Text(
                  tr('{0} رخصتي · {1} پېښې', [
                    locale.days(marked.length),
                    locale.num(_events.length),
                  ]),
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
                const SizedBox(width: 14),
                if (widget.canEdit) ...[
                  OutlinedButton.icon(
                    onPressed: _editEvent,
                    icon: const Icon(Icons.event_available_rounded, size: 17),
                    label: Text(tr('نوې پېښه')),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: () => _edit(),
                    icon: const Icon(Icons.event_busy_rounded, size: 17),
                    label: Text(tr('نوې رخصتي')),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.modLeave,
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                final narrow = c.maxWidth < 940;
                final calendar = FadeSlideIn.staggered(
                  index: 0,
                  child: Panel(
                    title: tr('میاشت'),
                    icon: Icons.calendar_month_rounded,
                    color: AppColors.modLeave,
                    subtitle: tr(
                      'پر یوه ورځ کېکاږئ — رخصتي یا پېښه ورزیاتېږي او سمېږي.',
                    ),
                    child: _MonthGrid(
                      length: _length,
                      dayOf: _dayOf,
                      marked: marked,
                      events: _eventsOfMonth,
                      weekend: _weekend,
                      today: widget.clock(),
                      onTapDay: !widget.canEdit
                          ? null
                          : (d) => _openDay(d, marked[d]),
                    ),
                  ),
                );

                final list = FadeSlideIn.staggered(
                  index: 1,
                  child: Column(
                    children: [
                      _EventList(
                        events: _events,
                        today: widget.clock(),
                        onTap: !widget.canEdit
                            ? null
                            : (e) => _editEvent(existing: e),
                      ),
                      const SizedBox(height: 16),
                      _HolidayList(
                        holidays: ofMonth,
                        all: _all,
                        canEdit: widget.canEdit,
                        onEdit: (h) => _edit(existing: h),
                      ),
                    ],
                  ),
                );

                if (narrow) {
                  return SingleChildScrollView(
                    child: Column(
                      children: [calendar, const SizedBox(height: 16), list],
                    ),
                  );
                }
                return SingleChildScrollView(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: calendar),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: list),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  د میاشتې شبکه
// ═══════════════════════════════════════════════════════════

/// د اونۍ سرلیکونه — **له شنبې پیل**، لکه افغانستان کې.
List<String> get _weekLabels => [
  tr('شنبه'),
  tr('یکشنبه'),
  tr('دوشنبه'),
  tr('سه‌شنبه'),
  tr('چهارشنبه'),
  tr('پنجشنبه'),
  tr('جمعه'),
];

/// `DateTime.weekday` (دوشنبه=۱ … یکشنبه=۷) → زموږ ستنه (شنبه=۰).
int _column(DateTime d) => (d.weekday + 1) % 7;

class _MonthGrid extends StatelessWidget {
  /// د میاشتې د ورځو شمېر — د ټاکل شوي کلیز په حساب.
  final int length;

  /// د میاشتې n-مه ورځ → میلادي نېټه.
  final DateTime Function(int n) dayOf;
  final Map<int, Holiday> marked;
  final Map<int, List<CalendarEvent>> events;
  final Set<int> weekend;
  final DateTime today;
  final ValueChanged<int>? onTapDay;

  const _MonthGrid({
    required this.length,
    required this.dayOf,
    required this.marked,
    required this.events,
    required this.weekend,
    required this.today,
    this.onTapDay,
  });

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final p = context.palette;

    final first = dayOf(1);
    final lastDay = length;
    final lead = _column(first);
    final cells = lead + lastDay;
    final rows = (cells / 7).ceil();

    return Column(
      children: [
        Row(
          children: [
            for (final w in _weekLabels)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    w,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: p.faint,
                    ),
                  ),
                ),
              ),
          ],
        ),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final n = r * 7 + c - lead + 1;
                      if (n < 1 || n > lastDay) {
                        return const SizedBox(height: _DayCell.height);
                      }
                      final day = dayOf(n);
                      return _DayCell(
                        day: n,
                        label: locale.num(n),
                        holiday: marked[n],
                        events: events[n] ?? const [],
                        isWeekend: weekend.contains(day.weekday),
                        isToday:
                            day.year == today.year &&
                            day.month == today.month &&
                            day.day == today.day,
                        onTap: onTapDay == null ? null : () => onTapDay!(n),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatefulWidget {
  final int day;
  final String label;
  final Holiday? holiday;
  final List<CalendarEvent> events;
  final bool isWeekend;
  final bool isToday;
  final VoidCallback? onTap;

  static const double height = 76;

  const _DayCell({
    required this.day,
    required this.label,
    required this.holiday,
    required this.events,
    required this.isWeekend,
    required this.isToday,
    this.onTap,
  });

  @override
  State<_DayCell> createState() => _DayCellState();
}

class _DayCellState extends State<_DayCell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final h = widget.holiday;
    final c = h == null ? null : holidayColor(h.kind);

    return MouseRegion(
      cursor: widget.onTap == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          height: _DayCell.height,
          margin: const EdgeInsets.all(2),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            color: c != null
                ? c.withValues(alpha: _hover ? 0.24 : 0.16)
                : widget.isWeekend
                // **د اونۍ رخصت لږ خړ دی، نه رنګین.** هغه هره اونۍ
                // راځي؛ که رنګ يې درلود، سترګه به له رسمي رخصتۍ سره
                // ګډ کړی و.
                ? p.surfaceAlt
                : (_hover ? p.surfaceAlt : Colors.transparent),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: widget.isToday
                  ? AppColors.primary
                  : (c != null ? c.withValues(alpha: 0.35) : p.line),
              width: widget.isToday ? 1.6 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: AppTheme.tabular(
                  TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c ?? (widget.isWeekend ? p.faint : p.inkSoft),
                  ),
                ),
              ),
              if (h != null) ...[
                const SizedBox(height: 2),
                Flexible(
                  child: Text(
                    h.name,
                    maxLines: widget.events.isEmpty ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: c,
                    ),
                  ),
                ),
              ] else if (widget.isWeekend && widget.events.isEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  tr('اونیز رخصت'),
                  style: TextStyle(fontSize: 9, color: p.faint),
                ),
              ],
              for (final e in widget.events.take(h == null ? 2 : 1))
                _EventChip(event: e),
              if (widget.events.length > (h == null ? 2 : 1))
                Text(
                  tr('+ نور'),
                  style: TextStyle(fontSize: 8.5, height: 1.1, color: p.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// په ورځ کې د پېښې کوچنۍ نښه.
class _EventChip extends StatelessWidget {
  final CalendarEvent event;
  const _EventChip({required this.event});

  @override
  Widget build(BuildContext context) {
    final c = eventColor(event.kind);
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        event.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 9,
          height: 1.35,
          fontWeight: FontWeight.w700,
          color: c,
        ),
      ),
    );
  }
}

Color holidayColor(String kind) => switch (kind) {
  'religious' => AppColors.modHifz,
  'weather' => AppColors.info,
  'exam' => AppColors.modExams,
  'other' => AppColors.info,
  _ => AppColors.modLeave,
};

// ═══════════════════════════════════════════════════════════
//  د څنګ لیست
// ═══════════════════════════════════════════════════════════

class _EventList extends StatelessWidget {
  final List<CalendarEvent> events;
  final DateTime today;
  final ValueChanged<CalendarEvent>? onTap;

  const _EventList({
    required this.events,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Panel(
    title: tr('د دې میاشتې پېښې'),
    icon: Icons.event_available_rounded,
    color: AppColors.modCalendar,
    subtitle: tr('غونډې، مراسم او سیالۍ — حاضري نه بندوي'),
    child: events.isEmpty
        ? EmptyState(
            icon: Icons.event_note_rounded,
            text: tr('دې میاشت کې پېښه نشته'),
            hint: tr('«نوې پېښه» کېکاږئ، یا پر یوه ورځ.'),
          )
        : Column(
            children: [
              for (final e in events)
                _EventRow(
                  event: e,
                  past: e.date.isBefore(
                    DateTime(today.year, today.month, today.day),
                  ),
                  onTap: onTap == null ? null : () => onTap!(e),
                ),
            ],
          ),
  );
}

class _EventRow extends StatelessWidget {
  final CalendarEvent event;
  final bool past;
  final VoidCallback? onTap;
  const _EventRow({required this.event, this.past = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final c = past ? p.faint : eventColor(event.kind);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(eventIcon(event.kind), size: 17, color: c),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: past ? p.muted : p.ink,
                    ),
                  ),
                  Text(
                    [
                      context.cal.dayMonth(event.date),
                      if (event.time != null) l.num(event.time!),
                      if (event.place != null) event.place!,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: p.muted),
                  ),
                ],
              ),
            ),
            Pill(
              color: c,
              text: past ? tr('تېره') : eventKindLabel(event.kind),
            ),
          ],
        ),
      ),
    );
  }
}

/// **د یوې ورځې کړکۍ** — هغه څه چې پکې دي، او دوه روښانه ټاکنې.
class _DayDialog extends StatelessWidget {
  final DateTime day;
  final Holiday? holiday;
  final List<CalendarEvent> events;

  const _DayDialog({
    required this.day,
    required this.holiday,
    required this.events,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final h = holiday;

    Widget choice(
      IconData icon,
      Color c,
      String title,
      String hint,
      Object v,
    ) => Expanded(
      child: Material(
        color: c.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: InkWell(
          onTap: () => Navigator.pop(context, v),
          borderRadius: BorderRadius.circular(AppTheme.radius),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radius),
              border: Border.all(color: c.withValues(alpha: 0.3)),
            ),
            child: Column(
              children: [
                Icon(icon, color: c, size: 24),
                const SizedBox(height: 7),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.cal.full(day),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('بندول'),
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (h != null)
                _HolidayRow(
                  holiday: h,
                  canEdit: true,
                  onTap: () => Navigator.pop(context, h),
                ),
              for (final e in events)
                _EventRow(event: e, onTap: () => Navigator.pop(context, e)),
              if (h != null || events.isNotEmpty) const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (h == null) ...[
                      choice(
                        Icons.event_busy_rounded,
                        AppColors.modLeave,
                        tr('دا ورځ رخصتي ده'),
                        tr('حاضري پکې بندېږي'),
                        'holiday',
                      ),
                      const SizedBox(width: 12),
                    ],
                    choice(
                      Icons.event_available_rounded,
                      AppColors.modCalendar,
                      tr('پېښه لرو'),
                      tr('غونډه، مراسم، سیالي…'),
                      'event',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HolidayList extends StatelessWidget {
  final List<Holiday> holidays;
  final List<Holiday> all;
  final bool canEdit;
  final ValueChanged<Holiday> onEdit;

  const _HolidayList({
    required this.holidays,
    required this.all,
    required this.canEdit,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;

    return Panel(
      title: tr('د دې میاشتې رخصتۍ'),
      icon: Icons.event_busy_rounded,
      color: AppColors.modLeave,
      subtitle: tr('{0} رخصتۍ په ټول کلیز کې', [locale.num(all.length)]),
      child: holidays.isEmpty
          // **ثابته لوړوالی نشته.** پخوا دا ۱۸۰ پکسله وه، خو تش حالت
          // له یادښت سره ۲۰۶ غواړي — نو د ریښتینې وینډو ازموینې
          // «۲۶ پکسله overflow» وموند. اوس خپله اندازه ټاکي.
          ? EmptyState(
              icon: Icons.event_available_rounded,
              text: tr('دې میاشت کې رسمي رخصتي نشته'),
              hint: tr('پر یوه ورځ کلیک وکړئ چې رخصتي جوړه شي.'),
            )
          : Column(
              children: [
                for (final h in holidays)
                  _HolidayRow(
                    holiday: h,
                    canEdit: canEdit,
                    onTap: () => onEdit(h),
                  ),
              ],
            ),
    );
  }
}

class _HolidayRow extends StatefulWidget {
  final Holiday holiday;
  final bool canEdit;
  final VoidCallback onTap;

  const _HolidayRow({
    required this.holiday,
    required this.canEdit,
    required this.onTap,
  });

  @override
  State<_HolidayRow> createState() => _HolidayRowState();
}

class _HolidayRowState extends State<_HolidayRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final p = context.palette;
    final h = widget.holiday;
    final c = holidayColor(h.kind);
    final days = h.toDate.difference(h.fromDate).inDays + 1;

    final cal = context.cal;
    String d(DateTime x) => cal.dayMonth(x);

    return MouseRegion(
      cursor: widget.canEdit ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.canEdit ? widget.onTap : null,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: _hover ? p.surfaceAlt : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 34,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      h.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      days == 1
                          ? tr('{0} · یوه ورځ', [d(h.fromDate)])
                          : '${d(h.fromDate)} – ${d(h.toDate)} · '
                                '${locale.days(days)}',
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              if (h.isAnnual)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: Tooltip(
                    message: tr('هر کال تکرارېږي'),
                    child: Icon(Icons.repeat_rounded, size: 15, color: p.faint),
                  ),
                ),
              Pill(color: c, text: holidayKindLabel(h.kind)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthNav extends StatelessWidget {
  final String label;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;

  const _MonthNav({
    required this.label,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: p.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onPrev,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_left_rounded, size: 18),
          ),
          GestureDetector(
            onTap: onToday,
            child: Tooltip(
              message: tr('روانې میاشتې ته'),
              child: Text(
                label,
                style: AppTheme.tabular(
                  TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onNext,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  ډیالوګ
// ═══════════════════════════════════════════════════════════

class _HolidayDraft {
  final String name;
  final DateTime from;
  final DateTime to;
  final String kind;
  final String? note;
  final bool isAnnual;
  final bool delete;

  const _HolidayDraft({
    required this.name,
    required this.from,
    required this.to,
    required this.kind,
    required this.isAnnual,
    this.note,
    this.delete = false,
  });
}

class _HolidayDialog extends StatefulWidget {
  final Holiday? existing;
  final DateTime? preset;

  const _HolidayDialog({this.existing, this.preset});

  @override
  State<_HolidayDialog> createState() => _HolidayDialogState();
}

class _HolidayDialogState extends State<_HolidayDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _note = TextEditingController(text: widget.existing?.note ?? '');

  late DateTime _from = widget.existing?.fromDate ?? widget.preset ?? appNow();
  late DateTime _to = widget.existing?.toDate ?? widget.preset ?? appNow();
  late String _kind = widget.existing?.kind ?? 'official';
  late bool _annual = widget.existing?.isAnnual ?? false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool start}) async {
    final base = start ? _from : _to;
    final picked = await pickDate(
      context,
      initial: base,
      title: start ? tr('رخصتي له کومې ورځې؟') : tr('رخصتي تر کومې ورځې؟'),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _from = picked;
        // **پای پخپله ورسره ځي.** که پیل له پایه وروسته شي، کارن
        // به یوه تشه موده جوړه کړې وه او نه به پوهېده ولې رخصتي
        // هېڅ ورځ نه نیسي.
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_to.isBefore(_from)) _from = _to;
      }
    });
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = tr('نوم اړین دی.'));
      return;
    }
    Navigator.pop(
      context,
      _HolidayDraft(
        name: name,
        from: _from,
        to: _to,
        kind: _kind,
        note: _note.text,
        isAnnual: _annual,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = s.locale;
    final p = context.palette;
    final days = _to.difference(_from).inDays + 1;

    final cal = context.cal;
    String d(DateTime x) => cal.long(x);

    return AlertDialog(
      title: Text(
        widget.existing == null ? tr('نوې رخصتي') : tr('د رخصتۍ سمون'),
        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: tr('د رخصتۍ نوم'),
                  hintText: tr('لکه: د کوچني اختر رخصتي'),
                  isDense: true,
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _DateBox(
                      label: tr('له'),
                      value: d(_from),
                      onTap: () => _pick(start: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DateBox(
                      label: tr('تر'),
                      value: d(_to),
                      onTap: () => _pick(start: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                days == 1
                    ? tr('یوه ورځ رخصتي.')
                    : tr('{0} رخصتي.', [locale.days(days)]),
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
              const SizedBox(height: 16),
              Text(
                tr('ډول'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: p.muted,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final k in holidayKinds)
                    ChoiceChip(
                      label: Text(
                        k.label,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: _kind == k.key,
                      showCheckmark: false,
                      selectedColor: holidayColor(
                        k.key,
                      ).withValues(alpha: 0.16),
                      onSelected: (_) => setState(() => _kind = k.key),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                value: _annual,
                onChanged: (v) => setState(() => _annual = v ?? false),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  tr('هر کال تکرارېږي'),
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  tr('لکه د استقلال ورځ — کال يې نه شمېرل کېږي.'),
                  style: TextStyle(fontSize: 11, color: p.faint),
                ),
              ),
              TextField(
                controller: _note,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: tr('یادښت (اختیاري)'),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      ),
      // **`actions` یو `OverflowBar` دی، نه یو `Row`.**
      //
      // یو `Spacer` هلته د `Flex` مور غواړي — او نه يې مومي. پایله
      // يې یوه استثنا وه چې ټول ډیالوګ يې تش پرېښود: کارن به یوه
      // سپینه پاڼه لیدله او فکر يې کاوه چې پروګرام مات دی.
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        if (widget.existing != null)
          TextButton.icon(
            onPressed: () => Navigator.pop(
              context,
              _HolidayDraft(
                name: widget.existing!.name,
                from: widget.existing!.fromDate,
                to: widget.existing!.toDate,
                kind: widget.existing!.kind,
                isAnnual: widget.existing!.isAnnual,
                delete: true,
              ),
            ),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            icon: const Icon(Icons.delete_outline_rounded, size: 17),
            label: Text(s.delete),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.cancel),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.modLeave,
              ),
              child: Text(s.save),
            ),
          ],
        ),
      ],
    );
  }
}

class _DateBox extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateBox({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2, bottom: 5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: p.muted,
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.calendar_today_rounded, size: 15),
          label: Text(value, style: const TextStyle(fontSize: 12.5)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 42),
            alignment: AlignmentDirectional.centerStart,
          ),
        ),
      ],
    );
  }
}
