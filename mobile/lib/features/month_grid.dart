import 'package:flutter/material.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/strings.dart';

/// د یوې میاشتې جدول — اوه ستنې، له شنبې. هم د حاضرۍ لپاره، هم د نېټې
/// ټاکلو لپاره.
class MonthGrid extends StatelessWidget {
  final CalMonth month;

  /// د یوې ورځې رنګ؛ `null` = ساده خانه.
  final Color? Function(DateTime day) colorOf;
  final void Function(DateTime day)? onTap;
  final bool Function(DateTime day)? enabled;

  const MonthGrid({
    super.key,
    required this.month,
    required this.colorOf,
    this.onTap,
    this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = T.of(context).locale;
    final lead = weekdayIndex(month.first);
    final rows = ((lead + month.days) / 7).ceil();

    Widget cell(int i) {
      final d = i - lead + 1;
      if (d < 1 || d > month.days) return const SizedBox(height: 42);
      final day = month.day(d);
      final color = colorOf(day);
      final on = enabled?.call(day) ?? true;
      return GestureDetector(
        onTap: onTap == null || !on ? null : () => onTap!(day),
        child: Container(
          key: ValueKey('day-$d'),
          height: 42,
          margin: const EdgeInsets.all(3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color?.withValues(alpha: 0.14) ?? p.surfaceAlt,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: color?.withValues(alpha: 0.45) ?? Colors.transparent,
            ),
          ),
          child: Text(
            num_(d, l),
            style: TextStyle(
              fontSize: 13,
              fontWeight: color == null ? FontWeight.w500 : FontWeight.w700,
              color: color ?? (on ? p.inkSoft : p.faint),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            for (final w in weekdayShort)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var c = 0; c < 7; c++) Expanded(child: cell(r * 7 + c)),
            ],
          ),
      ],
    );
  }
}

/// «‹ جدي ۱۴۰۵ ›» — تېره میاشت ښي لور ته، راتلونکې کیڼ ته.
class MonthBar extends StatelessWidget {
  final CalMonth month;
  final void Function(CalMonth) onChange;
  final bool canNext;
  const MonthBar({
    super.key,
    required this.month,
    required this.onChange,
    this.canNext = true,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: 'مخکنۍ میاشت',
        onPressed: () => onChange(month.shift(-1)),
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Text(
          month.label(T.of(context).locale),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: context.pal.ink,
          ),
        ),
      ),
      IconButton(
        tooltip: 'راتلونکې میاشت',
        onPressed: canNext ? () => onChange(month.shift(1)) : null,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}

/// له کومې ورځې تر کومې — لومړی کېکاږنه پیل، دویمه پای.
Future<DateTimeRange?> pickSchoolRange(
  BuildContext context, {
  required DateTimeRange initial,
  required DateTime first,
  required DateTime last,
}) => showModalBottomSheet<DateTimeRange>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.pal.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => _RangeSheet(initial: initial, first: first, last: last),
);

DateTime _d(DateTime t) => DateTime(t.year, t.month, t.day);

class _RangeSheet extends StatefulWidget {
  final DateTimeRange initial;
  final DateTime first;
  final DateTime last;
  const _RangeSheet({
    required this.initial,
    required this.first,
    required this.last,
  });

  @override
  State<_RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<_RangeSheet> {
  late DateTime _from = _d(widget.initial.start);
  late DateTime? _to = _d(widget.initial.end);
  late CalMonth _month = CalMonth.of(_from);

  void _tap(DateTime d) => setState(() {
    if (_to != null || d.isBefore(_from)) {
      _from = d;
      _to = null;
    } else {
      _to = d;
    }
  });

  @override
  Widget build(BuildContext context) {
    final l = T.of(context).locale;
    final to = _to ?? _from;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            dateRange(_from, to, l),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: M.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _to == null
                ? 'وروستۍ ورځ وټاکئ — یا همدا یوه ورځ بس ده'
                : 'د بدلون لپاره د رخصتۍ لومړۍ ورځ کېکاږئ',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.pal.muted),
          ),
          const SizedBox(height: 10),
          MonthBar(
            month: _month,
            onChange: (m) => setState(() => _month = m),
          ),
          const SizedBox(height: 6),
          MonthGrid(
            month: _month,
            enabled: (d) =>
                !d.isBefore(_d(widget.first)) && !d.isAfter(_d(widget.last)),
            colorOf: (d) =>
                d.isBefore(_from) || d.isAfter(to) ? null : M.primary,
            onTap: _tap,
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, DateTimeRange(start: _from, end: to)),
            child: const Text('وټاکه'),
          ),
        ],
      ),
    );
  }
}
