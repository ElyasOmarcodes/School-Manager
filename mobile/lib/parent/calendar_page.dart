import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';

/// یوه رخصتي یا پېښه — په کور کې او د کلیز په پاڼه کې یو شان.
class CalLine extends StatelessWidget {
  final CalDay day;
  final DateTime now;
  const CalLine({super.key, required this.day, required this.now});

  @override
  Widget build(BuildContext context) {
    final d = day;
    final color = d.off ? M.danger : M.primary;
    final today = d.has(now);
    return Line(
      lead: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Text(
          num_(dayNumber(d.from)),
          style: TextStyle(
            fontSize: 18,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
      title: d.name,
      detail: [
        if (dayOf(d.from) == dayOf(d.to))
          tr('{0}، {1}', [weekdayName(d.from), dateShort(d.from)])
        else
          dateRange(d.from, d.to),
        if (d.time != null) num_(d.time),
        ?d.place,
        ?d.note,
      ].join(' · '),
      trail: Pill(
        today
            ? tr('نن')
            : d.off
            ? tr('رخصتي')
            : tr('پېښه'),
        color: today ? M.success : color,
      ),
    );
  }
}

class CalendarPage extends StatelessWidget {
  final PhoneLink link;
  const CalendarPage({super.key, required this.link});

  @override
  Widget build(BuildContext context) {
    final now = Engine.of(context).now();
    final all = link.calendar..sort((a, b) => a.from.compareTo(b.from));
    final next = all.where((d) => !dayOf(d.to).isBefore(dayOf(now))).toList();
    final past = all.reversed
        .where((d) => dayOf(d.to).isBefore(dayOf(now)))
        .take(10)
        .toList();
    // د میاشتې له مخې.
    final months = <String, List<CalDay>>{};
    for (final d in next) {
      final at = d.from.isBefore(now) ? now : d.from;
      (months[CalMonth.of(at).label] ??= []).add(d);
    }
    return PageFrame(
      title: tr('رخصتۍ او پېښې'),
      list: true,
      child: Pull(
        link: link,
        children: [
          if (next.isEmpty)
            Nothing(
              Icons.celebration_rounded,
              tr('راتلونکې رخصتۍ یا پېښې نشته'),
            ),
          for (final m in months.entries) ...[
            Heading(m.key),
            Lines([for (final d in m.value) CalLine(day: d, now: now)]),
          ],
          if (past.isNotEmpty) ...[
            Heading(tr('تېرې')),
            Lines([for (final d in past) CalLine(day: d, now: now)]),
          ],
        ],
      ),
    );
  }
}
