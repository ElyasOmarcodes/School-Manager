import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';

class TimetablePage extends StatefulWidget {
  final PhoneLink link;
  final Child child;
  const TimetablePage({super.key, required this.link, required this.child});

  @override
  State<TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<TimetablePage> {
  /// شنبه = ۶ … جمعه = ۵ (`DateTime.weekday`).
  static const _week = [6, 7, 1, 2, 3, 4, 5];
  int? _day;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = Engine.of(context).now();
    final t = widget.link.timetable(widget.child.id);
    final days = [
      for (final d in _week)
        if (t.of(d).isNotEmpty) d,
    ];
    final today = t.of(now.weekday).isNotEmpty ? now.weekday : null;
    final day = _day ?? today ?? days.firstOrNull;
    final clock =
        '${'${now.hour}'.padLeft(2, '0')}:${'${now.minute}'.padLeft(2, '0')}';
    var no = 0;

    return PageFrame(
      title: tr('مهالویش'),
      list: true,
      child: Pull(
        link: widget.link,
        children: [
          if (day == null)
            Nothing(Icons.view_week_rounded, tr('مهالویش لا نه دی جوړ شوی')),
          if (!t.daily && days.isNotEmpty) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final d in days)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(
                          d == now.weekday
                              ? tr('نن')
                              : tr(weekdayNames[(d + 1) % 7]),
                        ),
                        selected: d == day,
                        onSelected: (_) => setState(() => _day = d),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (day != null)
            Lines([
              for (final x in t.of(day))
                if (x.slot.rest)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${x.subject} · ${num_(x.slot.from)}–${num_(x.slot.to)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  )
                else
                  Line(
                    lead: _No(
                      ++no,
                      now:
                          (t.daily || day == now.weekday) &&
                          x.slot.from.compareTo(clock) <= 0 &&
                          x.slot.to.compareTo(clock) > 0,
                    ),
                    title: x.subject,
                    detail: [
                      ?x.teacher,
                      if (x.room case final r?)
                        RegExp(r'^\d+$').hasMatch(r)
                            ? tr('خونه {0}', [num_(r)])
                            : num_(r),
                    ].join(' · '),
                    trail: Text(
                      '${num_(x.slot.from)}\n${num_(x.slot.to)}',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.6,
                        color: p.muted,
                      ),
                    ),
                  ),
            ]),
        ],
      ),
    );
  }
}

class _No extends StatelessWidget {
  final int no;
  final bool now;
  const _No(this.no, {required this.now});

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: now ? M.success : M.info.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      num_(no),
      style: TextStyle(
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: now ? Colors.white : M.info,
      ),
    ),
  );
}
