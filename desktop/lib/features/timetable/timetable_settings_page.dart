import 'dart:async';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/timetable_repository.dart';
import 'timetable_page.dart' show CellColorMode, colorModeKey, colorModeOptions;
import '../../core/l10n/tr.dart';

/// **د مهالویش تنظیمات** — د ورځې جوړښت.
///
/// **ولې دلته او نه په عمومي تنظیماتو کې؟** ځکه چې دا شمېرې د
/// مهالویش د جدول بڼه ټاکي: څو ستنې، څو دقیقې، چېرې تفریح. هغه
/// څوک چې مهالویش جوړوي، همدلته يې پکار دي — نه دا چې بلې پاڼې
/// ته ولاړ شي، شمېره بدله کړي، او بېرته راشي چې وګوري څه شو.
class TimetableSettingsPage extends StatefulWidget {
  final TimetableRepository timetable;
  final AcademicRepository academic;
  final bool canEdit;

  /// کله چې ساعتونه له سره جوړ شي — جدول باید بیا ولوستل شي.
  final VoidCallback? onChanged;

  const TimetableSettingsPage({
    super.key,
    required this.timetable,
    required this.academic,
    this.canEdit = true,
    this.onChanged,
  });

  @override
  State<TimetableSettingsPage> createState() => _TimetableSettingsPageState();
}

class _TimetableSettingsPageState extends State<TimetableSettingsPage> {
  bool _loading = true;
  bool _busy = false;
  School? _school;

  String _dayStart = '07:00';
  int _periods = 6;
  int _minutes = 45;
  int _breakAfter = 4;
  int _breakMinutes = 15;
  int _breaksPerDay = 1;

  /// **ټول یو شان که هر یو خپل؟**
  bool _uniform = true;

  /// د هر ساعت خپله اوږدوالی — یوازې کله چې `_uniform == false`.
  List<int> _perPeriod = const [];

  List<TimeSlot> _slots = const [];

  /// `weekly` (مکتب) | `daily` (مدرسه) — دلته ټاکل کېږي، نه پر
  /// کاري پاڼه.
  String _mode = 'weekly';

  /// د خانو رنګ څه ښیي.
  String _colorBy = 'difficulty';

  /// **اتومات ساتل** — کارن باید «ساته» ونه غواړي.
  ///
  /// یو کوچنی ځنډ ورسره دی: که هر ټک سمدستي ساتل کېده، د «۶ → ۸»
  /// لیکل به درې ځله ډیټابیس ته تللي وای او درې ځله به يې ساعتونه
  /// له سره جوړ کړي وای.
  Timer? _autosave;
  bool _saving = false;

  /// هغه څه چې په ډیټابیس کې دي — د «ونه ساتل شو» د پېژندلو لپاره.
  String? _savedSignature;

  String get _signature =>
      '$_dayStart/$_periods/$_minutes/$_breakAfter/$_breakMinutes/'
      '$_breaksPerDay/$_uniform/${_perPeriod.join(",")}';

  /// هغه لیست چې ذخیرې او مخکتنې ته ځي — که «ټول یو شان» وي، تش.
  List<int>? get _lengths => _uniform ? null : _padded;

  /// د ساعتونو شمېر ته برابر شوی لیست — که کارن ساعتونه زیات کړي،
  /// نوي هغه د ګډې اندازې په څېر پیلېږي، نه صفر.
  List<int> get _padded => [
    for (var i = 0; i < _periods; i++)
      i < _perPeriod.length && _perPeriod[i] > 0 ? _perPeriod[i] : _minutes,
  ];

  bool get _dirty => _savedSignature != _signature;

  String get _dayEnd => TimetableRepository.computeDayEnd(
    dayStart: _dayStart,
    periodsPerDay: _periods,
    periodMinutes: _minutes,
    breakAfterPeriods: _breakAfter,
    breakMinutes: _breakMinutes,
    breaksPerDay: _breaksPerDay,
    perPeriodMinutes: _lengths,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final school = await widget.academic.school();
    final slots = await widget.timetable.slots();
    if (!mounted) return;
    setState(() {
      _school = school;
      _slots = slots;
      if (school != null) {
        _dayStart = school.dayStart;
        _periods = school.periodsPerDay;
        _minutes = school.periodMinutes;
        _breakAfter = school.breakAfterPeriods;
        _breakMinutes = school.breakMinutes;
        _breaksPerDay = school.breaksPerDay;
        final csv = school.periodMinutesCsv;
        final parsed = csv == null || csv.trim().isEmpty
            ? const <int>[]
            : csv.split(',').map((e) => int.tryParse(e.trim()) ?? 0).toList();
        _uniform = parsed.isEmpty;
        _perPeriod = parsed;
      }
      if (school != null) {
        _mode = school.timetableMode;
        _colorBy = school.timetableColorBy;
      }
      _savedSignature = _signature;
      _loading = false;
    });
  }

  /// د یوې رنګ‌بڼې کیلي — کوچنۍ رنګینې نښې.
  List<({Color color, String label})> _legendFor(CellColorMode m) =>
      switch (m) {
        CellColorMode.difficulty => [
          (color: AppColors.danger, label: tr('سخت')),
          (color: AppColors.warning, label: tr('منځنی')),
          (color: AppColors.success, label: tr('اسان')),
        ],
        CellColorMode.kind => [
          (color: AppColors.modHifz, label: tr('دیني')),
          (color: AppColors.modTimetable, label: tr('عصري')),
        ],
        // فن او استاد ثابته کیلي نه لري: رنګ يې د نامه/شمېرې له
        // مخې دی. یوه دروغجنه کیلي به له هېڅ کیلي بدتره وه.
        _ => const [],
      };

  /// هر بدلون یو ځنډېدلی ساتل پیلوي.
  void _touch() {
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 700), () {
      if (mounted && _dirty && !_saving) _save();
    });
  }

  /// **د ډول او رنګ ټاکنې سمدستي ساتل کېږي** — هغوی ساعتونه له
  /// سره نه جوړوي، نو هېڅ خطر نه لري.
  Future<void> _saveView() async {
    final school = _school;
    if (school == null) return;
    await (widget.academic.db.update(
      widget.academic.db.schools,
    )..where((x) => x.id.equals(school.id))).write(
      SchoolsCompanion(
        timetableMode: Value(_mode),
        timetableColorBy: Value(_colorBy),
      ),
    );
    widget.onChanged?.call();
  }

  @override
  void dispose() {
    _autosave?.cancel();
    super.dispose();
  }

  /// **ساتل د ساعتونو له سره جوړولو معنا لري** — نو مخکې پوښتنه.
  Future<void> _save() async {
    if (_saving) return;
    final dropped = await _confirmIfLossy();
    if (dropped == null || !mounted) return;

    setState(() {
      _busy = true;
      _saving = true;
    });
    final lost = await widget.timetable.rebuildSlots(
      dayStart: _dayStart,
      periodsPerDay: _periods,
      periodMinutes: _minutes,
      breakAfterPeriods: _breakAfter,
      breakMinutes: _breakMinutes,
      breaksPerDay: _breaksPerDay,
      perPeriodMinutes: _lengths,
    );

    final school = _school;
    if (school != null) {
      await (widget.academic.db.update(
        widget.academic.db.schools,
      )..where((s) => s.id.equals(school.id))).write(
        SchoolsCompanion(
          dayStart: Value(_dayStart),
          dayEnd: Value(_dayEnd),
          periodsPerDay: Value(_periods),
          periodMinutes: Value(_minutes),
          breakAfterPeriods: Value(_breakAfter),
          breakMinutes: Value(_breakMinutes),
          breaksPerDay: Value(_breaksPerDay),
          periodMinutesCsv: Value(_uniform ? null : _padded.join(',')),
        ),
      );
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _saving = false;
    });
    await _load();
    widget.onChanged?.call();
    if (!mounted) return;

    final locale = S.of(context).locale;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 540,
        backgroundColor: lost > 0 ? AppColors.warning : AppColors.success,
        content: Text(
          lost > 0
              ? tr(
                  'ساعتونه له سره جوړ شول — {0} درسونه ځای نه لري، نو ړنګ شول.',
                  [locale.num(lost)],
                )
              : tr('ساعتونه له سره جوړ شول. ټول درسونه خپل ځای کې پاتې دي.'),
        ),
      ),
    );
  }

  /// که نوی جوړښت له زاړه لنډ وي، مخکې خبرداری.
  Future<bool?> _confirmIfLossy() async {
    final oldTeaching = _slots.where((s) => !s.isBreak).length;
    if (_periods >= oldTeaching) return true;

    final locale = S.of(context).locale;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('ځینې درسونه به ړنګ شي')),
        content: Text(
          tr(
            'اوس {0} درسي ساعتونه شته، نوی جوړښت {1} لري. هغه درسونه چې د {2} څخه وروسته دي، ځای نه لري او ړنګېږي.',
            [
              locale.num(oldTeaching),
              locale.num(_periods),
              locale.num(_periods),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context, null),
            child: Text(S.of(context).cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('دوام ورکړه')),
          ),
        ],
      ),
    );
  }

  Future<void> _pickStart() async {
    final parts = _dayStart.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 7,
        minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
      ),
    );
    if (picked == null || !mounted) return;
    _touch();
    setState(
      () => _dayStart =
          '${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    final s = S.of(context);
    final locale = s.locale;
    final p = context.palette;

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
          children: [
            FadeSlideIn(
              child: Panel(
                title: tr('د ورځې جوړښت'),
                icon: Icons.schedule_rounded,
                color: AppColors.modTimetable,
                subtitle: tr(
                  'دا شمېرې د جدول ستنې جوړوي. بدلون يې ساعتونه له سره جوړوي — درسونه خپل ځایونه ساتي.',
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Field(
                      label: tr('د درس پیل'),
                      hint: tr('لومړی ساعت له کوم وخته پیلېږي'),
                      child: OutlinedButton.icon(
                        onPressed: widget.canEdit ? _pickStart : null,
                        icon: const Icon(Icons.access_time_rounded, size: 17),
                        label: Text(locale.num(_dayStart)),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(132, 42),
                        ),
                      ),
                    ),
                    _Field(
                      label: tr('د ورځې ساعتونه'),
                      hint: tr('څو درسي ساعته په یوه ورځ کې'),
                      child: _Stepper(
                        value: _periods,
                        min: 1,
                        max: 12,
                        enabled: widget.canEdit,
                        onChanged: (v) {
                          setState(() => _periods = v);
                          _touch();
                        },
                      ),
                    ),
                    _Field(
                      label: tr('د ساعتونو اوږدوالی'),
                      hint: _uniform
                          ? tr('ټول ساعتونه یو شان دي')
                          : tr('هر ساعت خپله اندازه لري'),
                      child: SegmentedChoice<bool>(
                        value: _uniform,
                        color: AppColors.modTimetable,
                        options: [
                          (value: true, label: tr('ټول یو شان'), icon: null),
                          (value: false, label: tr('هر یو خپل'), icon: null),
                        ],
                        onChanged: widget.canEdit
                            ? (v) {
                                setState(() {
                                  // له «خپل» ته تګ اوسنۍ ګډه اندازه
                                  // د پیل ټکي په توګه اخلي — نه صفر،
                                  // چې کارن يې له سره ولیکي.
                                  if (!v && _perPeriod.length != _periods) {
                                    _perPeriod = _padded;
                                  }
                                  _uniform = v;
                                });
                                _touch();
                              }
                            : (_) {},
                      ),
                    ),
                    if (_uniform)
                      _Field(
                        label: tr('د یوه ساعت دقیقې'),
                        child: _Stepper(
                          value: _minutes,
                          min: 20,
                          max: 90,
                          step: 5,
                          enabled: widget.canEdit,
                          onChanged: (v) {
                            setState(() => _minutes = v);
                            _touch();
                          },
                        ),
                      )
                    else
                      _PerPeriodEditor(
                        lengths: _padded,
                        enabled: widget.canEdit,
                        onChanged: (i, v) {
                          setState(() {
                            final next = _padded;
                            next[i] = v;
                            _perPeriod = next;
                          });
                          _touch();
                        },
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ═══════════════════════════════════════════════
            //  د ښودنې بڼه — ډول او رنګ
            // ═══════════════════════════════════════════════
            FadeSlideIn.staggered(
              index: 1,
              child: Panel(
                title: tr('د جدول بڼه'),
                icon: Icons.palette_rounded,
                color: AppColors.modTimetable,
                subtitle: tr('دا دواړه سمدستي ساتل کېږي.'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Field(
                      label: tr('د مهالویش ډول'),
                      hint: _mode == 'daily'
                          ? tr('یو جدول، ټولې درجې — هره ورځ هماغه.')
                          : tr('هره ورځ خپل جدول لري.'),
                      child: SegmentedChoice<String>(
                        value: _mode,
                        color: AppColors.modTimetable,
                        options: [
                          (
                            value: 'weekly',
                            label: tr('اونیز (مکتب)'),
                            icon: Icons.calendar_view_week_rounded,
                          ),
                          (
                            value: 'daily',
                            label: tr('درجې (مدرسه)'),
                            icon: Icons.table_rows_rounded,
                          ),
                        ],
                        onChanged: widget.canEdit
                            ? (v) {
                                setState(() => _mode = v);
                                _saveView();
                              }
                            : (_) {},
                      ),
                    ),
                    const Divider(height: 26),
                    Text(
                      tr('رنګ څه ښیي'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      // **دا هغه پوښتنې ته ځواب دی چې کارن يې وکړه:**
                      // «د رنګونو اهمیت څه دی؟». پخوا هېڅ نه و — یو
                      // hash و. اوس رنګ یوه پوښتنه ځوابوي، او دا کرښه
                      // وايي کومه.
                      tr(
                        'د خانو رنګ پخپله معنا لري. لاندې يې وټاکئ چې کومه پوښتنه ځواب کړي.',
                      ),
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                    const SizedBox(height: 10),
                    for (final o in colorModeOptions)
                      _ColorModeRow(
                        label: o.label,
                        hint: o.hint,
                        selected: _colorBy == colorModeKey(o.value),
                        legend: _legendFor(o.value),
                        onTap: !widget.canEdit
                            ? null
                            : () {
                                setState(
                                  () => _colorBy = colorModeKey(o.value),
                                );
                                _saveView();
                              },
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            FadeSlideIn.staggered(
              index: 2,
              child: Panel(
                title: tr('تفریح'),
                icon: Icons.free_breakfast_rounded,
                color: AppColors.warning,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Field(
                      label: tr('له څو ساعتونو وروسته'),
                      hint: tr('د هرو دومره ساعتونو وروسته یوه تفریح'),
                      child: _Stepper(
                        value: _breakAfter,
                        min: 1,
                        max: 8,
                        enabled: widget.canEdit,
                        onChanged: (v) {
                          setState(() => _breakAfter = v);
                          _touch();
                        },
                      ),
                    ),
                    _Field(
                      label: tr('د تفریح دقیقې'),
                      child: _Stepper(
                        value: _breakMinutes,
                        min: 5,
                        max: 60,
                        step: 5,
                        enabled: widget.canEdit,
                        onChanged: (v) {
                          setState(() => _breakMinutes = v);
                          _touch();
                        },
                      ),
                    ),
                    _Field(
                      label: tr('په ورځ کې تفریحې'),
                      hint: tr(
                        'له دې شمېرې زیاتې نه ورکول کېږي، که څه هم ځای يې راشي',
                      ),
                      child: _Stepper(
                        value: _breaksPerDay,
                        min: 0,
                        max: 4,
                        enabled: widget.canEdit,
                        onChanged: (v) {
                          setState(() => _breaksPerDay = v);
                          _touch();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // **مخکتنه** — د ساتلو دمخه ښکاري چې څه به جوړ شي.
            FadeSlideIn.staggered(
              index: 3,
              child: Panel(
                title: tr('مخکتنه'),
                icon: Icons.visibility_rounded,
                subtitle: tr('ورځ {0} پیلېږي او {1} پای ته رسېږي.', [
                  locale.num(_dayStart),
                  locale.num(_dayEnd),
                ]),
                child: _Preview(
                  dayStart: _dayStart,
                  periods: _periods,
                  minutes: _minutes,
                  breakAfter: _breakAfter,
                  breakMinutes: _breakMinutes,
                  breaksPerDay: _breaksPerDay,
                  perPeriod: _lengths,
                ),
              ),
            ),
          ],
        ),

        // **ساتل پخپله کېږي — کارن يې نه غواړي.**
        //
        // مخکې دلته یوه «ساته» تڼۍ وه. خو یو تنظیم چې کارن يې بدل
        // کړ او بیا يې پرېښود، په ډیټابیس کې نه و — او د پاڼې له
        // پرېښودو وروسته يې خبر هم نه و. اوس هر بدلون د اوه‌سلمې
        // ثانیې په ځنډ سره پخپله ساتل کېږي؛ دا کرښه یوازې حال
        // وايي.
        //
        // **یوه استثنا پاتې ده:** که یو بدلون درسونه ړنګ کړي (لکه
        // د ساعتونو کمول)، پوښتنه بیا هم کېږي. یو خاموش زیان له
        // یوې پوښتنې بدتر دی.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedSlide(
            duration: AppMotion.normal,
            curve: AppMotion.emphasized,
            offset: (_dirty || _saving) ? Offset.zero : const Offset(0, 1.4),
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: Row(
                children: [
                  if (_saving)
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(
                      Icons.cloud_upload_rounded,
                      size: 18,
                      color: AppColors.warning,
                    ),
                  const SizedBox(width: 10),
                  Text(
                    _saving ? tr('ساتل کېږي…') : tr('پخپله ساتل کېږي…'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: p.inkSoft,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _busy ? null : _load,
                    child: Text(tr('بدلونونه لغوه کړه')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════

class _Field extends StatelessWidget {
  final String label;
  final String? hint;
  final Widget child;

  const _Field({required this.label, required this.child, this.hint});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(height: 2),
                  Text(hint!, style: TextStyle(fontSize: 11.5, color: p.muted)),
                ],
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// یوه شمېره چې د − او + په تڼیو بدلېږي.
///
/// **ولې نه یوه لیکنې خانه؟** ځکه چې دا شمېرې کوچنۍ حدود لري او د
/// لیکنې خانه هر ډول متن مني — «۴۵ دقیقې»، «څلوېښت»، یا تشه. یوه
/// خانه چې غلط ارزښت ونه مني، له یوې خانې غوره ده چې غلط ارزښت
/// ومني او بیا يې رد کړي.
class _Stepper extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final int step;
  final bool enabled;
  final ValueChanged<int> onChanged;

  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final p = context.palette;

    Widget btn(IconData icon, int delta) {
      final next = value + delta;
      final ok = enabled && next >= min && next <= max;
      return IconButton(
        onPressed: ok ? () => onChanged(next) : null,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: 18, color: ok ? p.inkSoft : p.faint),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: p.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.remove_rounded, -step),
          SizedBox(
            width: 46,
            child: Text(
              locale.num(value),
              textAlign: TextAlign.center,
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ),
          ),
          btn(Icons.add_rounded, step),
        ],
      ),
    );
  }
}

/// **د هر ساعت خپله اندازه** — یو کتار پر هر درسي ساعت.
///
/// دا هغه وخت ښکاري چې کارن «هر یو خپل» غوره کړي. هر کتار یوه
/// شمېره لري چې یوازې همغه ساعت اوړوي؛ نور ساعتونه پر خپل حال
/// پاتې کېږي. دا ځکه اړینه ده چې ډېرې مدرسې لومړی ساعت اوږد
/// (مثلاً ۶۰ دقیقې د سبق لپاره) او پاتې لنډ (۴۵ دقیقې) لري.
class _PerPeriodEditor extends StatelessWidget {
  final List<int> lengths;
  final bool enabled;
  final void Function(int index, int minutes) onChanged;

  const _PerPeriodEditor({
    required this.lengths,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final p = context.palette;
    final total = lengths.fold<int>(0, (a, b) => a + b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        for (var i = 0; i < lengths.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: p.surfaceAlt.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: p.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.modTimetable.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    locale.num(i + 1),
                    style: AppTheme.tabular(
                      const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.modTimetable,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('{0}م ساعت', [locale.num(i + 1)]),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                Text(
                  tr('دقیقې'),
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
                const SizedBox(width: 8),
                _Stepper(
                  value: lengths[i],
                  min: 20,
                  max: 90,
                  step: 5,
                  enabled: enabled,
                  onChanged: (v) => onChanged(i, v),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            tr('د درسونو ټول وخت {0} دقیقې (پرته له تفریح).', [
              locale.num(total),
            ]),
            style: TextStyle(fontSize: 11.5, color: p.muted),
          ),
        ),
      ],
    );
  }
}

/// د ورځې د ساعتونو مخکتنه — د ساتلو دمخه.
class _Preview extends StatelessWidget {
  final String dayStart;
  final int periods;
  final int minutes;
  final int breakAfter;
  final int breakMinutes;
  final int breaksPerDay;
  final List<int>? perPeriod;

  const _Preview({
    required this.dayStart,
    required this.periods,
    required this.minutes,
    required this.breakAfter,
    required this.breakMinutes,
    required this.breaksPerDay,
    this.perPeriod,
  });

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final p = context.palette;

    final parts = dayStart.split(':');
    var m =
        (int.tryParse(parts.first) ?? 7) * 60 +
        (parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0);

    String fmt(int v) =>
        '${((v ~/ 60) % 24).toString().padLeft(2, '0')}:'
        '${(v % 60).toString().padLeft(2, '0')}';

    final items = <({String name, String from, String to, bool isBreak})>[];
    var breaksUsed = 0;
    for (var i = 1; i <= periods; i++) {
      final len = TimetableRepository.minutesFor(
        index: i - 1,
        uniform: minutes,
        perPeriod: perPeriod,
      );
      items.add((
        name: tr('{0} ساعت', [locale.num(i)]),
        from: fmt(m),
        to: fmt(m + len),
        isBreak: false,
      ));
      m += len;
      if (breakAfter > 0 &&
          i % breakAfter == 0 &&
          i != periods &&
          breaksUsed < breaksPerDay) {
        breaksUsed++;
        items.add((
          name: tr('تفریح'),
          from: fmt(m),
          to: fmt(m + breakMinutes),
          isBreak: true,
        ));
        m += breakMinutes;
      }
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final it in items)
          Container(
            width: 118,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: it.isBreak
                  ? AppColors.warning.withValues(alpha: 0.09)
                  : p.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(
                color: it.isBreak
                    ? AppColors.warning.withValues(alpha: 0.35)
                    : p.line,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  it.name,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: it.isBreak ? AppColors.warning : p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${locale.num(it.from)} – ${locale.num(it.to)}',
                  style: AppTheme.tabular(
                    TextStyle(fontSize: 11, color: p.muted),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// د رنګ‌بڼې یوه ټاکنه — نوم، تشریح او (که وي) کیلي.
class _ColorModeRow extends StatefulWidget {
  final String label;
  final String hint;
  final bool selected;
  final List<({Color color, String label})> legend;
  final VoidCallback? onTap;

  const _ColorModeRow({
    required this.label,
    required this.hint,
    required this.selected,
    required this.legend,
    this.onTap,
  });

  @override
  State<_ColorModeRow> createState() => _ColorModeRowState();
}

class _ColorModeRowState extends State<_ColorModeRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const c = AppColors.modTimetable;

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
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? c.withValues(alpha: 0.09)
                : (_hover ? p.surfaceAlt : Colors.transparent),
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(
              color: widget.selected ? c.withValues(alpha: 0.45) : p.line,
              width: widget.selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 17,
                color: widget.selected ? c : p.faint,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.hint,
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              for (final l in widget.legend)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: l.color.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        l.label,
                        style: TextStyle(fontSize: 11, color: p.muted),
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
