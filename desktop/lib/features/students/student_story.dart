import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/certificate_repository.dart';
import '../../data/repositories/exam_repository.dart';
import '../../data/repositories/fee_repository.dart';
import '../../data/repositories/hifz_repository.dart';
import '../../data/repositories/hostel_repository.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/log_repository.dart';
import '../../data/repositories/people_search.dart';
import '../../data/repositories/user_repository.dart';
import '../../data/repositories/year_repository.dart';
import '../auth/auth_service.dart';
import '../exams/report_card.dart';
import '../exams/exam_filters.dart' show outcomeColor, outcomeLabel;
import '../certificates/certificates_page.dart' show certificateLook;
import '../fees/fees_page.dart' show invoiceLook;
import '../hifz/hifz_page.dart' show hifzGradeColor, pageNo;
import '../logs/logs_page.dart' show LogDialog, levelColor, logLook;
import '../../core/l10n/tr.dart';

/// **د شاګرد ټوله کیسه په یوه ځای کې.**
///
/// پخوا مدیر د یوه پلار د پوښتنې لپاره پنځه پاڼې پرانیستلې: نمرې، فیس،
/// حفظ، کتابتون، سلوک. دلته پورته څلور شمېرې دي چې پوښتنه يې اکثره
/// همدلته ځوابوي — او پر هره شمېره کېکاږل يې تفصیل راوباسي.
///
/// هره برخه د کارن اجازه او د ادارې بندې برخې درناوی کوي: استاد فیس
/// نه ویني، او عادي ښوونځی حفظ نه.
class StudentStory extends StatefulWidget {
  final AppDatabase db;
  final int studentId;
  final String studentName;
  final String className;
  final Session session;
  final Set<String> disabled;

  /// لومړی ټب — د پېژندنې او حاضرۍ پاڼه.
  final Widget overview;

  const StudentStory({
    super.key,
    required this.db,
    required this.studentId,
    required this.studentName,
    required this.className,
    required this.session,
    required this.overview,
    this.disabled = const {},
  });

  @override
  State<StudentStory> createState() => _StudentStoryState();
}

typedef _Exam = ({Exam exam, StudentResult result});
typedef _Invoice = ({FeeInvoice invoice, String feeName, int paid});

class _StudentStoryState extends State<StudentStory>
    with LiveReload<StudentStory> {
  String _tab = 'overview';
  bool _ready = false;

  ({int present, int marked}) _attendance = (present: 0, marked: 0);
  List<_Exam> _exams = const [];
  List<_Invoice> _invoices = const [];
  HifzProfile? _hifz;
  HifzProgress _progress = const HifzProgress();
  List<HifzRecord> _records = const [];
  List<LogRow> _logs = const [];
  List<LoanRow> _loans = const [];
  List<({String room, int? bed, DateTime from, DateTime? to})> _stays =
      const [];
  List<CertificateRow> _certs = const [];
  List<({String year, String section, String? outcome, bool active})> _years =
      const [];

  bool _on(String module, [String? perm]) =>
      !widget.disabled.contains(module) &&
      widget.session.permissions.can(perm ?? module, Perm.view);

  bool get _showFees => _on('fees');
  bool get _showExams => _on('exams');
  bool get _showLogs => _on('behaviour');
  bool get _showHifz => _on('hifz') && _hifz != null;

  int get _debt => _invoices.fold(
    0,
    (a, r) => a + (r.invoice.status == 'waived' ? 0 : _left(r)),
  );

  static int _left(_Invoice r) =>
      (r.invoice.amount - r.invoice.discount - r.paid).clamp(0, 1 << 31);

  @override
  void initState() {
    super.initState();
    final db = widget.db;
    watchTables(db, [
      db.attendances,
      db.marks,
      db.feeInvoices,
      db.feePayments,
      db.hifzRecords,
      db.hifzProfiles,
      db.studentLogs,
      db.libraryLoans,
      db.hostelStays,
      db.certificates,
      db.enrollments,
    ], _load);
    _load();
  }

  Future<void> _load() async {
    final db = widget.db;
    final id = widget.studentId;
    final year = await YearRepository(db).current();
    final attendance = await _yearAttendance(year);
    final exams = _on('exams')
        ? await ExamRepository(db).publishedResultsFor(id, onlyPublished: false)
        : const <_Exam>[];
    final invoices = _on('fees')
        ? await FeeRepository(db).ofStudent(id)
        : const <_Invoice>[];
    final hifzRepo = HifzRepository(db);
    final hifz = _on('hifz') ? await hifzRepo.profile(id) : null;
    final progress = hifz == null
        ? const HifzProgress()
        : await hifzRepo.progress(id);
    final records = hifz == null
        ? const <HifzRecord>[]
        : await hifzRepo.history(id, limit: 30);
    final logs = _on('behaviour')
        ? await LogRepository(db).list(studentId: id)
        : const <LogRow>[];
    final loans = _on('library')
        ? await LibraryRepository(
            db,
          ).loans(borrowerKind: 'student', borrowerId: id, openOnly: false)
        : const <LoanRow>[];
    final stays = _on('hostel')
        ? await HostelRepository(db).history(id)
        : const <({String room, int? bed, DateTime from, DateTime? to})>[];
    final certs = _on('certificates')
        ? await CertificateRepository(db).list(studentId: id)
        : const <CertificateRow>[];
    final years = await YearRepository(db).history(id);
    if (!mounted) return;
    setState(() {
      _attendance = attendance;
      _exams = exams;
      _invoices = invoices;
      _hifz = hifz;
      _progress = progress;
      _records = records;
      _logs = logs;
      _loans = loans;
      _stays = stays;
      _certs = certs;
      _years = years;
      _ready = true;
    });
  }

  /// د روان درسي کال حاضري — د ټولو پاڼو په شان، یوازې اصلي ناسته.
  Future<({int present, int marked})> _yearAttendance(AcademicYear? y) async {
    if (y == null) return (present: 0, marked: 0);
    int sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
    final row = await widget.db
        .customSelect(
          "SELECT COALESCE(SUM(status IN ('present','late')),0) AS p, "
          "COALESCE(SUM(status IN ('present','late','absent')),0) AS m "
          'FROM attendances WHERE student_id = ${widget.studentId} '
          'AND session_id = 0 AND date BETWEEN ${sec(y.startsOn)} '
          'AND ${sec(y.endsOn)}',
        )
        .getSingle();
    return (present: row.read<int>('p'), marked: row.read<int>('m'));
  }

  Future<void> _addLog() => showDialog<void>(
    context: context,
    builder: (_) => LogDialog(
      db: widget.db,
      session: widget.session,
      student: PersonHit(
        kind: 'student',
        id: widget.studentId,
        name: widget.studentName,
        detail: widget.className,
        code: '',
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final tabs = <({String value, String label, IconData? icon})>[
      (
        value: 'overview',
        label: tr('پېژندنه او حاضري'),
        icon: Icons.badge_rounded,
      ),
      if (_showExams)
        (value: 'exams', label: tr('ازموینې'), icon: Icons.assignment_rounded),
      if (_showFees)
        (value: 'fees', label: tr('فیس'), icon: Icons.payments_rounded),
      if (_showHifz)
        (value: 'hifz', label: tr('حفظ'), icon: Icons.auto_stories_rounded),
      if (_showLogs)
        (
          value: 'logs',
          label: tr('یادښتونه'),
          icon: Icons.thumbs_up_down_rounded,
        ),
      (value: 'more', label: tr('نور او تاریخچه'), icon: Icons.history_rounded),
    ];
    final current = tabs.any((t) => t.value == _tab) ? _tab : 'overview';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_ready) ...[_tiles(l), const SizedBox(height: 14)],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedChoice<String>(
              value: current,
              color: AppColors.modStudents,
              onChanged: (v) => setState(() => _tab = v),
              options: tabs,
            ),
          ),
        ),
        const SizedBox(height: 14),
        switch (current) {
          'exams' => _examsTab(l),
          'fees' => _feesTab(l),
          'hifz' => _hifzTab(l),
          'logs' => _logsTab(l),
          'more' => _moreTab(l),
          _ => widget.overview,
        },
      ],
    );
  }

  Widget _tiles(AppLocale l) {
    final a = _attendance;
    final pct = a.marked == 0 ? null : (a.present / a.marked * 100).round();
    final last = _exams.firstOrNull;
    void go(String t) => setState(() => _tab = t);
    final bad = _logs.where((r) => r.kind == LogKind.violation).length;
    final good = _logs.where((r) => r.kind == LogKind.praise).length;
    return StatRow(
      children: [
        StatTile(
          icon: Icons.how_to_reg_rounded,
          color: pct == null
              ? AppColors.modSettings
              : pct >= 85
              ? AppColors.success
              : pct >= 70
              ? AppColors.warning
              : AppColors.danger,
          value: pct == null ? '—' : tr('{0}٪', [l.num(pct)]),
          label: tr('سږنۍ حاضري'),
          note: a.marked == 0
              ? tr('لا نه ده اخیستل شوې')
              : tr('{0} له {1} ورځو', [l.num(a.present), l.num(a.marked)]),
          onTap: () => go('overview'),
        ),
        if (_showExams)
          StatTile(
            icon: Icons.assignment_rounded,
            color: last == null
                ? AppColors.modSettings
                : outcomeColor(last.result.outcome),
            value: last == null
                ? '—'
                : tr('{0}٪', [l.num(last.result.percent.round())]),
            label: tr('وروستۍ ازموینه'),
            note: last == null
                ? tr('لا نمرې نشته')
                : last.result.isComplete
                ? tr('{0} · {1}م له {2}', [
                    last.result.band.label,
                    l.num(last.result.rank),
                    l.num(last.result.outOf),
                  ])
                : tr('نمرې لا نیمګړې دي'),
            onTap: () => go('exams'),
          ),
        if (_showFees)
          StatTile(
            icon: Icons.payments_rounded,
            color: _debt > 0 ? AppColors.danger : AppColors.success,
            value: _debt == 0 ? tr('پاک') : money(l, _debt),
            label: tr('د فیس پور'),
            note: _invoices.isEmpty
                ? tr('لا بل نه لري')
                : tr('{0} بلونه', [l.num(_invoices.length)]),
            onTap: () => go('fees'),
          ),
        if (_showHifz)
          StatTile(
            icon: Icons.auto_stories_rounded,
            color: AppColors.modHifz,
            value: '${l.num(_progress.done.length)} / ${l.num(30)}',
            label: tr('یاد کړې پارې'),
            note: tr('دا میاشت {0} مخه', [
              l.num(pageNo(_progress.pagesThisMonth)),
            ]),
            onTap: () => go('hifz'),
          ),
        if (_showLogs)
          StatTile(
            icon: Icons.thumbs_up_down_rounded,
            color: _logs.any((r) => r.isOpen)
                ? AppColors.danger
                : AppColors.modSettings,
            value: l.num(_logs.length),
            label: tr('یادښتونه'),
            note: tr('{0} ستاینې · {1} سرغړونې', [l.num(good), l.num(bad)]),
            onTap: () => go('logs'),
          ),
      ],
    );
  }

  // ── ازموینې ─────────────────────────────────────────────

  Widget _examsTab(AppLocale l) {
    final p = context.palette;
    if (_exams.isEmpty) {
      return Panel(
        child: EmptyState(
          icon: Icons.assignment_outlined,
          text: tr('لا هېڅ نمره نه ده لیکل شوې'),
          hint: tr('کله چې د ازموینې نمرې ثبت شي، کارنامه يې دلته راځي.'),
        ),
      );
    }
    return Column(
      children: [
        for (final x in _exams)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Panel(
              title: x.exam.name,
              icon: Icons.assignment_rounded,
              color: AppColors.modExams,
              subtitle: context.cal.range(x.exam.startsOn, x.exam.endsOn),
              actions: [
                if (!x.exam.isPublished) ...[
                  Pill(color: AppColors.warning, text: tr('لا خپره نه ده')),
                  const SizedBox(width: 8),
                ],
                Pill(
                  color: outcomeColor(x.result.outcome),
                  text: x.result.outcome == ExamOutcome.failed
                      ? tr('په {0} کې پاتې', [l.num(x.result.failed.length)])
                      : outcomeLabel(x.result.outcome),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => printReportCards(
                    exams: ExamRepository(widget.db),
                    examIds: [x.exam.id],
                    studentIds: [widget.studentId],
                  ),
                  icon: const Icon(Icons.print_rounded, size: 16),
                  label: Text(tr('کارنامه')),
                ),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 26,
                    runSpacing: 8,
                    children: [
                      _fact(
                        tr('مجموعه'),
                        '${l.num(_mark(x.result.obtainedTotal))} / '
                        '${l.num(x.result.enteredFull)}',
                      ),
                      _fact(
                        tr('فیصدي'),
                        tr('{0}٪', [l.num(x.result.percent.round())]),
                      ),
                      _fact(tr('ارزونه'), x.result.band.label),
                      _fact(
                        tr('په ټولګي کې'),
                        tr('{0}م له {1}', [
                          l.num(x.result.rank),
                          l.num(x.result.outOf),
                        ]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final s in x.result.subjects) _subject(s, p, l),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static String _mark(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

  Widget _fact(String label, String value) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: p.muted)),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: p.ink,
          ),
        ),
      ],
    );
  }

  Widget _subject(SubjectResult s, AppPalette p, AppLocale l) {
    final c = s.isAbsent
        ? AppColors.modSettings
        : s.obtained == null
        ? AppColors.warning
        : s.passed
        ? AppColors.success
        : AppColors.danger;
    return Container(
      width: 216,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: s.subjectName,
                  child: Text(
                    s.subjectName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                s.isAbsent
                    ? tr('غیرحاضر')
                    : s.obtained == null
                    ? tr('نه ده لیکل شوې')
                    : '${l.num(_mark(s.obtained!))} / ${l.num(s.fullMark)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: c,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (s.percent / 100).clamp(0, 1),
              minHeight: 4,
              color: c,
              backgroundColor: p.line,
            ),
          ),
        ],
      ),
    );
  }

  // ── فیس ─────────────────────────────────────────────────

  Widget _feesTab(AppLocale l) => Panel(
    title: tr('بلونه او ورکړې'),
    icon: Icons.payments_rounded,
    color: AppColors.modFees,
    subtitle: _debt == 0
        ? tr('هېڅ پور نه لري')
        : tr('پاتې پور: {0}', [money(l, _debt)]),
    child: _invoices.isEmpty
        ? EmptyState(
            icon: Icons.receipt_long_outlined,
            text: tr('لا هېڅ بل نه لري'),
            hint: tr('د «فیس» په پاڼه کې د میاشتې بلونه جوړ کړئ.'),
          )
        : _rows([
            for (final r in _invoices)
              () {
                final left = _left(r);
                final (label, color) = invoiceLook(
                  r.invoice,
                  overdue: left > 0 && r.invoice.dueDate.isBefore(appNow()),
                );
                return _line(
                  title: r.feeName,
                  sub: [
                    if (r.invoice.period.isNotEmpty)
                      periodLabel(r.invoice.period, l),
                    tr('وروستۍ نېټه {0}', [
                      context.cal.short(r.invoice.dueDate),
                    ]),
                    if (r.invoice.discount > 0)
                      tr('تخفیف {0}', [money(l, r.invoice.discount)]),
                  ].join(' · '),
                  value: money(l, r.invoice.amount - r.invoice.discount),
                  valueSub: left == 0 || r.invoice.status == 'waived'
                      ? null
                      : tr('پاتې {0}', [money(l, left)]),
                  chip: (label, color),
                );
              }(),
          ]),
  );

  // ── حفظ ─────────────────────────────────────────────────

  Widget _hifzTab(AppLocale l) {
    final p = context.palette;
    return Column(
      children: [
        Panel(
          title: tr('پارې'),
          icon: Icons.auto_stories_rounded,
          color: AppColors.modHifz,
          subtitle: tr('{0} له {1} پارو یادې دي · اوسط درجه {2} له {3}', [
            l.num(_progress.done.length),
            l.num(30),
            l.num(_progress.averageScore.toStringAsFixed(1)),
            l.num(5),
          ]),
          child: Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (var i = 1; i <= 30; i++)
                () {
                  final done = _progress.done.contains(i);
                  return Container(
                    width: 40,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: done ? AppColors.modHifz : p.surfaceAlt,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: done ? AppColors.modHifz : p.line,
                      ),
                    ),
                    child: Text(
                      l.num(i),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: done ? Colors.white : p.muted,
                      ),
                    ),
                  );
                }(),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          title: tr('وروستي درسونه'),
          icon: Icons.history_rounded,
          color: AppColors.modHifz,
          child: _records.isEmpty
              ? EmptyState(
                  icon: Icons.menu_book_outlined,
                  text: tr('لا هېڅ سبق نه دی ثبت شوی'),
                )
              : _rows([
                  for (final r in _records)
                    () {
                      final g = HifzGrade.of(r.grade);
                      return _line(
                        title: tr('{0} — پاره {1}{2}', [
                          HifzKind.of(r.kind).label,
                          l.num(r.para),
                          r.fromPage == null
                              ? ''
                              : tr('، مخ {0}–{1}', [
                                  l.num(pageNo(r.fromPage!)),
                                  l.num(pageNo(r.toPage ?? r.fromPage!)),
                                ]),
                        ]),
                        sub: context.cal.long(r.date),
                        value: r.mistakes == 0
                            ? tr('بې غلطۍ')
                            : tr('{0} غلطۍ', [l.num(r.mistakes)]),
                        chip: (g.label, hifzGradeColor(g)),
                      );
                    }(),
                ]),
        ),
      ],
    );
  }

  // ── یادښتونه ────────────────────────────────────────────

  Widget _logsTab(AppLocale l) => Panel(
    title: tr('سلوک او یادښتونه'),
    icon: Icons.thumbs_up_down_rounded,
    color: AppColors.modStudents,
    actions: [
      if (widget.session.permissions.can('behaviour', Perm.create))
        FilledButton.icon(
          onPressed: _addLog,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: Text(tr('نوی یادښت')),
        ),
    ],
    child: _logs.isEmpty
        ? EmptyState(
            icon: Icons.sticky_note_2_outlined,
            text: tr('لا هېڅ یادښت نشته'),
            hint: tr('ستاینه، سرغړونه، طبي یا درسي یادښت ورته ولیکئ.'),
          )
        : _rows([
            for (final r in _logs)
              () {
                final (color, icon) = logLook(r.kind);
                return _line(
                  icon: icon,
                  iconColor: color,
                  title: r.log.category ?? r.kind.label,
                  sub: r.log.detail,
                  value: context.cal.short(r.log.date),
                  valueSub: r.kind == LogKind.violation
                      ? (r.isOpen ? tr('تعقیب غواړي') : null)
                      : null,
                  chip: r.kind == LogKind.violation
                      ? (logLevelLabel(r.log.level), levelColor(r.log.level))
                      : (r.kind.label, color),
                );
              }(),
          ]),
  );

  // ── نور ─────────────────────────────────────────────────

  Widget _moreTab(AppLocale l) {
    final cal = context.cal;
    final now = appNow();
    final panels = <Widget>[
      Panel(
        title: tr('درسي کلونه'),
        icon: Icons.upgrade_rounded,
        color: AppColors.modClasses,
        child: _years.isEmpty
            ? EmptyState(
                icon: Icons.school_outlined,
                text: tr('په هېڅ ټولګي کې نه دی'),
              )
            : _rows([
                for (final y in _years)
                  () {
                    final o = YearOutcome.of(y.outcome);
                    return _line(
                      title: y.section,
                      sub: tr('درسي کال {0}', [l.num(y.year)]),
                      chip: y.active
                          ? (tr('اوس پکې دی'), AppColors.success)
                          : switch (o) {
                              YearOutcome.promoted => (
                                o!.label,
                                AppColors.success,
                              ),
                              YearOutcome.repeated => (
                                o!.label,
                                AppColors.warning,
                              ),
                              YearOutcome.graduated => (
                                o!.label,
                                AppColors.primary,
                              ),
                              YearOutcome.left => (
                                o!.label,
                                AppColors.modSettings,
                              ),
                              null => (tr('بل ټولګي ته تللی'), AppColors.info),
                            },
                    );
                  }(),
              ]),
      ),
      if (_on('library'))
        Panel(
          title: tr('د کتابتون کتابونه'),
          icon: Icons.local_library_rounded,
          color: AppColors.modLibrary,
          child: _loans.isEmpty
              ? EmptyState(
                  icon: Icons.menu_book_outlined,
                  text: tr('هېڅ کتاب يې نه دی اخیستی'),
                )
              : _rows([
                  for (final r in _loans)
                    _line(
                      title: r.bookTitle,
                      sub: tr('ورکړل شوی {0}', [cal.short(r.loan.loanedOn)]),
                      chip: !r.isOpen
                          ? (tr('بېرته راغلی'), AppColors.success)
                          : r.isLate(now)
                          ? (
                              tr('{0} ناوخته', [l.days(r.daysLate(now))]),
                              AppColors.danger,
                            )
                          : (
                              tr('تر {0}', [cal.dayMonth(r.loan.dueOn)]),
                              AppColors.info,
                            ),
                    ),
                ]),
        ),
      if (_on('hostel'))
        Panel(
          title: tr('لیلیه'),
          icon: Icons.night_shelter_rounded,
          color: AppColors.modHostel,
          child: _stays.isEmpty
              ? EmptyState(
                  icon: Icons.bed_outlined,
                  text: tr('په لیلیه کې نه دی اوسېدلی'),
                )
              : _rows([
                  for (final s in _stays)
                    _line(
                      title: s.bed == null
                          ? s.room
                          : tr('{0} — بستر {1}', [s.room, l.num(s.bed!)]),
                      sub: s.to == null
                          ? tr('له {0} راهیسې', [cal.short(s.from)])
                          : cal.range(s.from, s.to!),
                      chip: s.to == null
                          ? (tr('اوس پکې دی'), AppColors.success)
                          : (tr('تللی'), AppColors.modSettings),
                    ),
                ]),
        ),
      if (_on('certificates'))
        Panel(
          title: tr('اسناد'),
          icon: Icons.workspace_premium_rounded,
          color: AppColors.modStudents,
          child: _certs.isEmpty
              ? EmptyState(
                  icon: Icons.workspace_premium_outlined,
                  text: tr('لا هېڅ سند نه دی ورکړل شوی'),
                )
              : _rows([
                  for (final c in _certs)
                    _line(
                      icon: certificateLook(c.kind).$2,
                      iconColor: certificateLook(c.kind).$1,
                      title: c.kind.label,
                      sub:
                          '${l.serial(c.cert.serialNo)} · '
                          '${cal.short(c.cert.issuedOn)}',
                      chip: c.isVoid
                          ? (tr('باطل'), AppColors.danger)
                          : (tr('ورکړل شوی'), AppColors.success),
                    ),
                ]),
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final two = box.maxWidth >= 860;
        final w = two ? (box.maxWidth - 14) / 2 : box.maxWidth;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [for (final x in panels) SizedBox(width: w, child: x)],
        );
      },
    );
  }

  // ── ګډې کرښې ────────────────────────────────────────────

  Widget _rows(List<Widget> rows) {
    final p = context.palette;
    return Column(
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: p.line),
          r,
        ],
      ],
    );
  }

  Widget _line({
    IconData? icon,
    Color? iconColor,
    required String title,
    required String sub,
    String? value,
    String? valueSub,
    (String, Color)? chip,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 12),
          ],
          Expanded(flex: 3, child: TwoLine(title, sub)),
          if (value != null) ...[
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                if (valueSub != null)
                  Text(
                    valueSub,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.danger,
                    ),
                  ),
              ],
            ),
          ],
          if (chip != null) ...[
            const SizedBox(width: 14),
            SizedBox(
              width: 116,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Pill(color: chip.$2, text: chip.$1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
