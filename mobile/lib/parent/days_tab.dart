import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';
import '../shared/month.dart';
import 'leave_page.dart';

/// د میاشتې حاضري — په رنګونو. هغه څوک چې لیک نه شي لوستلی هم پوهېږي.
class DaysTab extends StatefulWidget {
  final PhoneLink link;
  final Child child;
  const DaysTab({super.key, required this.link, required this.child});

  @override
  State<DaysTab> createState() => _DaysTabState();
}

class _DaysTabState extends State<DaysTab> {
  /// د اوسنۍ میاشتې څو میاشتې مخکې.
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = Engine.of(context).now();
    final att = widget.link.attendance(widget.child.id);
    final month = CalMonth.of(now).shift(-_back);
    final days = att.within(month).toList();
    final n = Attendance.count(days);
    final rate = Attendance.rate(days);
    final first = att.days.isEmpty
        ? now
        : att.days.map((d) => d.on).reduce((a, b) => a.isBefore(b) ? a : b);
    final notable = days.where((d) => d.status != 'present').toList()
      ..sort((a, b) => b.on.compareTo(a.on));

    return Pull(
      link: widget.link,
      children: [
        Box(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
          child: Column(
            children: [
              MonthBar(
                month: month,
                canNext: _back > 0,
                canBack: first.isBefore(month.first),
                onChange: (m) => setState(
                  () => _back += m.first.isBefore(month.first) ? 1 : -1,
                ),
              ),
              MonthGrid(
                month: month,
                today: now,
                off: (d) =>
                    widget.link.weekend(d) || widget.link.holiday(d) != null,
                colorOf: (d) => att.on(d)?.status.statusColor,
                onTap: (d) => _day(context, d, att.on(d)),
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  spacing: 8,
                  children: [
                    for (final s in ['present', 'late', 'absent', 'leave'])
                      Pill(
                        '${attWord(s)} ${num_(n[s])}',
                        color: s.statusColor,
                        icon: s.statusIcon,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (rate != null)
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr('د دې میاشتې حاضري'),
                        style: TextStyle(fontSize: 14, color: p.inkSoft),
                      ),
                    ),
                    Text(
                      percent(rate.roundToDouble()),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Meter(
                  rate / 100,
                  color: rate >= 90
                      ? M.success
                      : rate >= 75
                      ? M.warning
                      : M.danger,
                ),
              ],
            ),
          )
        else
          Nothing(
            Icons.calendar_today_rounded,
            tr('په دې میاشت کې حاضري نشته'),
          ),
        if (notable.isNotEmpty) ...[
          Heading(tr('ناوخته، غیرحاضر او رخصت')),
          Lines([
            for (final d in notable)
              Line(
                lead: IconMark(d.status.statusIcon, d.status.statusColor),
                title: attWord(d.status),
                detail: tr('{0}، {1}', [weekdayName(d.on), dateLong(d.on)]),
                trail: d.inAt == null
                    ? null
                    : Text(
                        num_(d.inAt),
                        style: TextStyle(fontSize: 13, color: p.muted),
                      ),
              ),
          ]),
        ],
        if (widget.link.has('leave')) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () =>
                newLeave(context, widget.link, child: widget.child),
            icon: const Icon(Icons.event_available_rounded, size: 20),
            label: Text(tr('د رخصتۍ غوښتنه')),
          ),
        ],
      ],
    );
  }

  void _day(BuildContext context, DateTime d, AttDay? a) {
    final off = widget.link.holiday(d);
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => Sheet(
        title: tr('{0}، {1}', [weekdayName(d), dateLong(d)]),
        children: [
          if (a != null)
            Line(
              lead: IconMark(a.status.statusIcon, a.status.statusColor),
              title: attWord(a.status),
              detail: [
                if (a.inAt != null) tr('راتګ {0}', [num_(a.inAt)]),
                if (a.outAt != null) tr('وتل {0}', [num_(a.outAt)]),
              ].join(' · '),
            )
          else
            Line(
              lead: const IconMark(Icons.weekend_rounded, M.info),
              title:
                  off?.name ??
                  (widget.link.weekend(d)
                      ? tr('د اونۍ رخصتي')
                      : tr('حاضري نه ده ثبت شوې')),
            ),
        ],
      ),
    );
  }
}
