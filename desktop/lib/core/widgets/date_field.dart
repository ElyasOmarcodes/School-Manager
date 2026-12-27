import 'package:flutter/material.dart';

import '../utils/clock.dart';
import '../l10n/strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/calendars.dart';
import '../utils/numerals.dart';
import '../../core/l10n/tr.dart';

// ═══════════════════════════════════════════════════════════
//  **د نېټې ټاکل — د ادارې په خپل کلیز کې.**
//
//  د Flutter خپل `showDatePicker` یوازې میلادي پېژني. مدیر چې «۲۰
//  ثور» غواړي، باید يې په ذهن کې «10 May» ته اړولی وای — هر ځل، په
//  هره پاڼه کې. دا کړکۍ د ټاکل شوي کلیز میاشتې ښیي (شمسي، قمري یا
//  میلادي)، او بېرته یو عادي `DateTime` ورکوي.
// ═══════════════════════════════════════════════════════════

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// یوه نېټه. `null` = کارن لغوه کړه.
Future<DateTime?> pickDate(
  BuildContext context, {
  DateTime? initial,
  DateTime? first,
  DateTime? last,
  String? title,
}) => showDialog<DateTime>(
  context: context,
  builder: (_) => _CalendarDialog(
    title: title ?? tr('نېټه وټاکئ'),
    initial: initial ?? appNow(),
    first: first,
    last: last,
  ),
);

/// یوه موده — پیل او پای.
Future<DateTimeRange?> pickDateRange(
  BuildContext context, {
  DateTimeRange? initial,
  DateTime? first,
  DateTime? last,
  String? title,
}) => showDialog<DateTimeRange>(
  context: context,
  builder: (_) => _CalendarDialog(
    title: title ?? tr('موده وټاکئ'),
    initial: initial?.start ?? appNow(),
    range: initial,
    isRange: true,
    first: first,
    last: last,
  ),
);

class _CalendarDialog extends StatefulWidget {
  final String title;
  final DateTime initial;
  final DateTime? first;
  final DateTime? last;
  final bool isRange;
  final DateTimeRange? range;

  const _CalendarDialog({
    required this.title,
    required this.initial,
    this.first,
    this.last,
    this.isRange = false,
    this.range,
  });

  @override
  State<_CalendarDialog> createState() => _CalendarDialogState();
}

class _CalendarDialogState extends State<_CalendarDialog> {
  int? _year;
  int? _month;
  late final DateTime _selected = _day(widget.initial);
  late DateTime? _from = widget.range == null
      ? null
      : _day(widget.range!.start);
  late DateTime? _to = widget.range == null ? null : _day(widget.range!.end);

  /// `days` | `months` | `years` — سرلیک يې بدلوي.
  String _mode = 'days';

  AppCalendar get _cal => context.cal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_year == null) {
      final p = _cal.parts(_selected);
      _year = p.year;
      _month = p.month;
    }
  }

  void _shift(int by) {
    final idx = _year! * 12 + (_month! - 1) + by;
    setState(() {
      _year = idx ~/ 12;
      _month = idx % 12 + 1;
    });
  }

  bool _allowed(DateTime d) =>
      (widget.first == null || !d.isBefore(_day(widget.first!))) &&
      (widget.last == null || !d.isAfter(_day(widget.last!)));

  void _tap(DateTime d) {
    if (!widget.isRange) {
      Navigator.of(context).pop(d);
      return;
    }
    setState(() {
      // لومړی کلیک پیل، دوهم پای؛ که دوهم مخکې وي، ځای يې بدلېږي.
      if (_from == null || _to != null) {
        _from = d;
        _to = null;
      } else if (d.isBefore(_from!)) {
        _to = _from;
        _from = d;
      } else {
        _to = d;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final cal = _cal;
    final today = _day(appNow());
    final names = [
      for (final m in switch (cal.system) {
        CalendarSystem.jalali => jalaliMonths,
        CalendarSystem.hijri => hijriMonths,
        CalendarSystem.gregorian => gregorianMonths,
      })
        trIn(l, m),
    ];

    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: SizedBox(
        width: 356,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
              const SizedBox(height: 4),
              Text(
                widget.isRange
                    ? (_from == null
                          ? tr('د پیل ورځ وټاکئ')
                          : _to == null
                          ? tr('{0} تر …', [cal.long(_from!)])
                          : cal.range(_from!, _to!))
                    : cal.full(_selected),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _arrow(Icons.chevron_left_rounded, tr('مخکینۍ'), () {
                    _mode == 'years'
                        ? setState(() => _year = _year! - 12)
                        : _mode == 'months'
                        ? setState(() => _year = _year! - 1)
                        : _shift(-1);
                  }),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(
                        () => _mode = switch (_mode) {
                          'days' => 'months',
                          'months' => 'years',
                          _ => 'days',
                        },
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _mode == 'days'
                                  ? '${names[_month! - 1]} ${l.num(_year!)}'
                                  : l.num(_year!),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                            Icon(
                              Icons.arrow_drop_down_rounded,
                              size: 20,
                              color: p.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _arrow(Icons.chevron_right_rounded, tr('راتلونکې'), () {
                    _mode == 'years'
                        ? setState(() => _year = _year! + 12)
                        : _mode == 'months'
                        ? setState(() => _year = _year! + 1)
                        : _shift(1);
                  }),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 264,
                child: switch (_mode) {
                  'months' => _grid(3, [
                    for (var m = 1; m <= 12; m++)
                      _pick(names[m - 1], m == _month, () {
                        setState(() {
                          _month = m;
                          _mode = 'days';
                        });
                      }),
                  ]),
                  'years' => _grid(3, [
                    for (var y = _year! - 5; y <= _year! + 6; y++)
                      _pick(l.num(y), y == _year, () {
                        setState(() {
                          _year = y;
                          _mode = 'months';
                        });
                      }),
                  ]),
                  _ => _days(cal, l, today, p),
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    onPressed: () {
                      final t = cal.parts(today);
                      setState(() {
                        _year = t.year;
                        _month = t.month;
                        _mode = 'days';
                      });
                      if (!widget.isRange && _allowed(today)) _tap(today);
                    },
                    child: Text(tr('نن')),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(tr('لغوه')),
                  ),
                  if (widget.isRange) ...[
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _from == null
                          ? null
                          : () => Navigator.of(context).pop(
                              DateTimeRange(start: _from!, end: _to ?? _from!),
                            ),
                      child: Text(tr('ټاکل')),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _arrow(IconData i, String tip, VoidCallback onTap) => IconButton(
    tooltip: tip,
    onPressed: onTap,
    icon: Icon(i, size: 20, color: context.palette.inkSoft),
  );

  Widget _grid(int cols, List<Widget> children) => GridView.count(
    crossAxisCount: cols,
    childAspectRatio: 2.0,
    mainAxisSpacing: 6,
    crossAxisSpacing: 6,
    padding: const EdgeInsets.only(top: 8),
    children: children,
  );

  Widget _pick(String text, bool on, VoidCallback onTap) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? AppColors.primary : p.surfaceAlt,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: on ? Colors.white : p.inkSoft,
          ),
        ),
      ),
    );
  }

  Widget _days(AppCalendar cal, AppLocale l, DateTime today, AppPalette p) {
    final first = cal.toGregorian(_year!, _month!, 1);
    final count = cal.daysInMonth(_year!, _month!);
    // اونۍ له شنبې پیلېږي.
    final lead = (first.weekday + 1) % 7;
    final heads = [
      tr('ش'),
      tr('ی'),
      tr('د'),
      tr('س'),
      tr('چ'),
      tr('پ'),
      tr('ج'),
    ];

    return Column(
      children: [
        Row(
          children: [
            for (final h in heads)
              Expanded(
                child: Center(
                  child: Text(
                    h,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: h == 'ج' ? AppColors.danger : p.faint,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var w = 0; w < 6; w++)
          SizedBox(
            height: 39,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: () {
                      final n = w * 7 + i - lead + 1;
                      if (n < 1 || n > count) return const SizedBox();
                      final d = DateTime(
                        first.year,
                        first.month,
                        first.day + n - 1,
                      );
                      return _dayCell(d, n, i == 6, today, l, p);
                    }(),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dayCell(
    DateTime d,
    int n,
    bool friday,
    DateTime today,
    AppLocale l,
    AppPalette p,
  ) {
    final ok = _allowed(d);
    final isEnd = widget.isRange ? (d == _from || d == _to) : d == _selected;
    final inside =
        widget.isRange &&
        _from != null &&
        _to != null &&
        d.isAfter(_from!) &&
        d.isBefore(_to!);
    return InkWell(
      onTap: ok ? () => _tap(d) : null,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isEnd
              ? AppColors.primary
              : inside
              ? AppColors.primary.withValues(alpha: 0.12)
              : null,
          borderRadius: BorderRadius.circular(10),
          border: d == today && !isEnd
              ? Border.all(color: AppColors.primary, width: 1.3)
              : null,
        ),
        child: Text(
          l.num(n),
          style: TextStyle(
            fontSize: 13,
            fontWeight: isEnd || d == today ? FontWeight.w800 : FontWeight.w500,
            color: !ok
                ? p.faint.withValues(alpha: 0.5)
                : isEnd
                ? Colors.white
                : friday
                ? AppColors.danger
                : p.ink,
          ),
        ),
      ),
    );
  }
}

/// **د فورمې د نېټې ډګر** — کېکاږئ، کلیز پرانیستل کېږي.
class DateField extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first;
  final DateTime? last;
  final String? hint;
  final bool enabled;

  const DateField({
    super.key,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
    this.hint,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => PickerBox(
    icon: Icons.calendar_today_rounded,
    text: value == null ? null : context.cal.long(value!),
    hint: hint ?? tr('نېټه وټاکئ'),
    enabled: enabled,
    onTap: () async {
      final d = await pickDate(
        context,
        initial: value,
        first: first,
        last: last,
      );
      if (d != null) onChanged(d);
    },
  );
}

/// یو کېکاږل کېدونکی ډګر چې د `TextField` بڼه لري.
class PickerBox extends StatelessWidget {
  final IconData icon;
  final String? text;
  final String hint;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final bool enabled;

  const PickerBox({
    super.key,
    required this.icon,
    required this.text,
    required this.hint,
    required this.onTap,
    this.onClear,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surfaceAlt,
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            border: Border.all(color: p.line),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: p.muted),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  text ?? hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: text == null ? p.faint : p.ink,
                  ),
                ),
              ),
              if (text != null && onClear != null)
                InkWell(
                  onTap: onClear,
                  child: Icon(Icons.close_rounded, size: 15, color: p.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// **د دورې (میاشتې) ټاکونکی** — ‹ عقرب ۱۴۰۵ ›.
///
/// فیس، معاش او صندوق ټول میاشتنۍ دي؛ یو بڼه، یو چلند.
class PeriodStepper extends StatelessWidget {
  final String period;
  final ValueChanged<String> onChanged;

  /// تر دې وړاندې تلل نه شي — لکه راتلونکې میاشت چې لا نه ده راغلې.
  final String? max;

  const PeriodStepper({
    super.key,
    required this.period,
    required this.onChanged,
    this.max,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final atMax = max != null && period.compareTo(max!) >= 0;
    Widget btn(IconData i, String tip, VoidCallback? onTap) => Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            i,
            size: 18,
            color: onTap == null ? p.faint.withValues(alpha: 0.4) : p.inkSoft,
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: p.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(
            Icons.chevron_left_rounded,
            tr('مخکینۍ میاشت'),
            () => onChanged(shiftPeriod(period, -1)),
          ),
          SizedBox(
            width: 112,
            child: Text(
              periodLabel(period, l),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
          btn(
            Icons.chevron_right_rounded,
            tr('راتلونکې میاشت'),
            atMax ? null : () => onChanged(shiftPeriod(period, 1)),
          ),
        ],
      ),
    );
  }
}
