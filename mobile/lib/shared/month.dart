import 'package:flutter/material.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/tr.dart';
import 'kit.dart';

/// یوه میاشت — اوه ستنې، له شنبې. د حاضرۍ او د نېټې ټاکلو لپاره.
class MonthGrid extends StatelessWidget {
  final CalMonth month;

  /// د یوې ورځې رنګ؛ `null` = ساده خانه.
  final Color? Function(DateTime day) colorOf;

  /// رخصتي — خړه لیکنه، رنګه نه.
  final bool Function(DateTime day)? off;
  final void Function(DateTime day)? onTap;
  final bool Function(DateTime day)? enabled;
  final DateTime? today;

  const MonthGrid({
    super.key,
    required this.month,
    required this.colorOf,
    this.off,
    this.onTap,
    this.enabled,
    this.today,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lead = weekdayIndex(month.first);
    final rows = ((lead + month.days) / 7).ceil();

    Widget cell(int i) {
      final d = i - lead + 1;
      if (d < 1 || d > month.days) return const SizedBox(height: 46);
      final day = month.day(d);
      final color = colorOf(day);
      final on = enabled?.call(day) ?? true;
      final rest = off?.call(day) ?? false;
      final now = today != null && dayOf(today!) == day;
      return GestureDetector(
        onTap: onTap == null || !on ? null : () => onTap!(day),
        child: Container(
          key: ValueKey('day-$d'),
          height: 40,
          margin: const EdgeInsets.all(3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color?.withValues(alpha: dark ? 0.24 : 0.16),
            borderRadius: BorderRadius.circular(12),
            border: now
                ? Border.all(
                    color: Theme.of(context).colorScheme.primary,
                    width: 1.8,
                  )
                : null,
          ),
          child: Text(
            num_(d),
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              fontWeight: color == null && !now
                  ? FontWeight.w400
                  : FontWeight.w700,
              color: color != null
                  ? Color.lerp(color, dark ? Colors.white : Colors.black, 0.25)
                  : rest || !on
                  ? p.faint
                  : p.inkSoft,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    weekdayShort(i),
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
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

/// «‹ جدي ۱۴۰۵ ›»
class MonthBar extends StatelessWidget {
  final CalMonth month;
  final void Function(CalMonth) onChange;
  final bool canBack, canNext;
  const MonthBar({
    super.key,
    required this.month,
    required this.onChange,
    this.canBack = true,
    this.canNext = true,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: tr('مخکنۍ میاشت'),
        onPressed: canBack ? () => onChange(month.shift(-1)) : null,
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
      ),
      Expanded(
        child: Text(
          month.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: context.pal.ink,
          ),
        ),
      ),
      IconButton(
        tooltip: tr('راتلونکې میاشت'),
        onPressed: canNext ? () => onChange(month.shift(1)) : null,
        icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
      ),
    ],
  );
}

/// له کومې ورځې تر کومې — لومړی ټک پیل، دویم پای.
Future<DateTimeRange?> pickRange(
  BuildContext context, {
  required DateTime today,
  DateTimeRange? initial,
}) => showModalBottomSheet<DateTimeRange>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _RangeSheet(today: dayOf(today), initial: initial),
);

class _RangeSheet extends StatefulWidget {
  final DateTime today;
  final DateTimeRange? initial;
  const _RangeSheet({required this.today, this.initial});

  @override
  State<_RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<_RangeSheet> {
  late DateTime from = widget.initial?.start ?? widget.today;
  late DateTime to = widget.initial?.end ?? widget.today;
  late CalMonth month = CalMonth.of(from);
  bool ending = false;

  void _tap(DateTime d) => setState(() {
    if (ending && !d.isBefore(from)) {
      to = d;
      ending = false;
    } else {
      from = to = d;
      ending = true;
    }
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final days = to.difference(from).inHours ~/ 24 + 1;
    return Sheet(
      title: tr('له کومې ورځې تر کومې؟'),
      children: [
        Text(
          tr('لومړۍ ورځ وټاکئ، بیا وروستۍ.'),
          style: TextStyle(fontSize: 13, color: context.pal.muted),
        ),
        const SizedBox(height: 8),
        MonthBar(
          month: month,
          onChange: (m) => setState(() => month = m),
          canBack: month.first.isAfter(widget.today),
        ),
        MonthGrid(
          month: month,
          today: widget.today,
          enabled: (d) => !d.isBefore(widget.today),
          colorOf: (d) => !d.isBefore(from) && !d.isAfter(to) ? color : null,
          onTap: _tap,
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, DateTimeRange(start: from, end: to)),
          child: Text(
            '${dateRange(from, to)} · ${tr('{0} {0|ورځ|ورځې}', [days])}',
          ),
        ),
      ],
    );
  }
}
