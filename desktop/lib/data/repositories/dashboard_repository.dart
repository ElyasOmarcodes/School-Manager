import 'package:drift/drift.dart';

import '../../core/utils/calendars.dart';
import '../db/database.dart';
import 'academic_repository.dart' show weekendSet;
import 'actor.dart';
import 'attendance_repository.dart';
import 'cash_repository.dart';
import 'event_repository.dart';
import 'health_repository.dart';
import 'hifz_repository.dart';
import 'holiday_repository.dart';
import 'inventory_repository.dart';
import 'library_repository.dart';
import 'log_repository.dart';
import 'substitution_repository.dart';
import '../../core/l10n/tr.dart';

/// د ډاشبورډ یو کار — څه، څو، او چېرته.
class DashTask {
  /// د رنګ او نښې کلی — پاڼه يې پېژني.
  final String key;
  final String title;
  final String detail;
  final int count;
  final String route;

  /// `high` | `normal` | `info`
  final String priority;
  const DashTask({
    required this.key,
    required this.title,
    required this.detail,
    required this.route,
    this.count = 0,
    this.priority = 'normal',
  });
}

/// د پیل یو ګام — د نوي ښوونځي لپاره.
class SetupStep {
  final String key;
  final String title;
  final String hint;
  final String route;
  final bool done;
  const SetupStep({
    required this.key,
    required this.title,
    required this.hint,
    required this.route,
    required this.done,
  });
}

/// راتلونکې ورځ — ازموینه، رخصتي، غونډه.
class UpcomingItem {
  final DateTime date;
  final DateTime? to;
  final String title;

  /// `holiday` | `exam` | `event`
  final String kind;
  final String? detail;
  const UpcomingItem({
    required this.date,
    required this.title,
    required this.kind,
    this.to,
    this.detail,
  });
}

class DayBar {
  final DateTime date;
  final double percent;

  /// `false` = حاضري نه ده اخیستل شوې (تش ستون، نه صفر٪).
  final bool taken;
  const DayBar(this.date, this.percent, this.taken);
}

class AbsentStudent {
  final int id;
  final String name;
  final String? className;
  final int monthly;
  const AbsentStudent(this.id, this.name, this.className, this.monthly);
}

/// د ډاشبورډ بشپړ انځور.
class DashboardData {
  final int students;
  final int teachers;
  final int staff;
  final DaySummary today;

  /// نن رخصتي ده؟ نوم يې.
  final String? holiday;
  final bool isWeekend;

  final int feesThisMonth;
  final int feesPayable;
  final int feesCollected;
  final int cashIn;
  final int cashOut;
  final int balance;

  final List<DayBar> week;
  final List<DashTask> tasks;
  final List<SetupStep> setup;
  final List<UpcomingItem> upcoming;
  final List<AbsentStudent> chronic;
  final ({int total, int recorded}) hifz;

  const DashboardData({
    this.students = 0,
    this.teachers = 0,
    this.staff = 0,
    this.today = const DaySummary(
      total: 0,
      present: 0,
      late: 0,
      absent: 0,
      onLeave: 0,
      locked: false,
    ),
    this.holiday,
    this.isWeekend = false,
    this.feesThisMonth = 0,
    this.feesPayable = 0,
    this.feesCollected = 0,
    this.cashIn = 0,
    this.cashOut = 0,
    this.balance = 0,
    this.week = const [],
    this.tasks = const [],
    this.setup = const [],
    this.upcoming = const [],
    this.chronic = const [],
    this.hifz = (total: 0, recorded: 0),
  });

  double get feePercent =>
      feesPayable == 0 ? 0 : (feesCollected / feesPayable * 100).clamp(0, 100);
  int get marked => today.present + today.late + today.absent + today.onLeave;
  int get here => today.present + today.late;
  double get presentPercent => marked == 0 ? 0 : here / marked * 100;
  bool get setupDone => setup.every((s) => s.done);
  int get setupLeft => setup.where((s) => !s.done).length;
}

/// **ډاشبورډ — یو ځل پوښتنه، ټوله اداره.**
///
/// پخوا د ډاشبورډ شمېرې د ننوتلو پر مهال یو ځل لوستل کېدې او «راټول
/// فیس» تل ۰٪ و. اوس هره شمېره له خپل ریښتیني جدوله راځي، او پاڼه د
/// هر بدلون سره يې بیا غواړي.
class DashboardRepository {
  final AppDatabase db;
  DashboardRepository(this.db);

  Future<DashboardData> load({
    required DateTime now,
    Set<String> disabled = const {},

    /// وروستی بیک‌اپ — د فایلونو له پوښۍ راځي، نه له ډیټابیسه.
    DateTime? lastBackup,
    List<HealthIssue> risks = const [],
  }) async {
    final today = dateOnly(now);
    final school = await db.select(db.schools).getSingleOrNull();
    final weekend = weekendSet(school?.weekendDays);
    final holidays = HolidayRepository(db);
    final att = AttendanceRepository(db);
    bool on(String m) => !disabled.contains(m);

    final c = await db
        .customSelect(
          '''
SELECT
 (SELECT COUNT(*) FROM students WHERE deleted_at IS NULL AND status='active') AS st,
 (SELECT COUNT(*) FROM teachers WHERE deleted_at IS NULL AND status='active') AS te,
 (SELECT COUNT(*) FROM staff_members WHERE deleted_at IS NULL AND status='active') AS sf,
 (SELECT COUNT(*) FROM sections sec JOIN academic_years y ON y.id=sec.academic_year_id AND y.is_current=1) AS secs,
 (SELECT COUNT(*) FROM subjects) AS subs,
 (SELECT COUNT(*) FROM timetable_entries) AS tt,
 (SELECT COUNT(*) FROM attendances) AS att_all,
 (SELECT COUNT(*) FROM leave_requests WHERE status='pending') AS leaves,
 (SELECT COUNT(*) FROM attendances WHERE date=? AND status='absent' AND parent_notified=0 AND session_id=0) AS unnotified,
 (SELECT COUNT(*) FROM exams WHERE deleted_at IS NULL AND is_published=0 AND ends_on<?) AS unpublished,
 (SELECT COUNT(*) FROM students WHERE deleted_at IS NULL AND status='active' AND card_expires_on IS NOT NULL AND card_expires_on < ?) AS cards,
 (SELECT COUNT(DISTINCT student_id) FROM fee_invoices WHERE status IN ('unpaid','partial') AND due_date < ?) AS debtors,
 (SELECT COALESCE(SUM(amount),0) FROM fee_payments) AS paid_all
''',
          variables: [
            Variable<DateTime>(today),
            Variable<DateTime>(today),
            Variable<DateTime>(today.add(const Duration(days: 14))),
            Variable<DateTime>(today),
          ],
          readsFrom: {
            db.students,
            db.teachers,
            db.staffMembers,
            db.sections,
            db.subjects,
            db.timetableEntries,
            db.attendances,
            db.leaveRequests,
            db.exams,
            db.feeInvoices,
            db.feePayments,
          },
        )
        .getSingle();
    int n(String k) => c.data[k] as int? ?? 0;

    // ── حاضري ───────────────────────────────────────────────
    final summary = await att.summary(today);
    final holiday = await holidays.on(today);
    final isWeekend = weekend.contains(today.weekday);
    final marked =
        summary.present + summary.late + summary.absent + summary.onLeave;

    // وروستۍ شپږ **درسي** ورځې — رخصت ورځې پرېښودل کېږي، که نه، د
    // چارټ دوه ستونونه به تل صفر وو.
    final week = <DayBar>[];
    final off = await holidays.daysBetween(
      today.subtract(const Duration(days: 20)),
      today,
    );
    for (var d = today, i = 0; week.length < 6 && i < 20; i++) {
      if (!weekend.contains(d.weekday) && !off.contains(d)) {
        final s = d == today ? summary : await att.summary(d);
        final m = s.present + s.late + s.absent + s.onLeave;
        week.add(DayBar(d, m == 0 ? 0 : (s.present + s.late) / m * 100, m > 0));
      }
      d = DateTime(d.year, d.month, d.day - 1);
    }

    // ── پیسې ────────────────────────────────────────────────
    final period = periodOf(today);
    final range = periodRange(period)!;
    final cash = await CashRepository(
      db,
    ).summary(from: range.from, to: range.to);
    final balance = await CashRepository(db).balance(asOf: today);
    final inv = await db
        .customSelect(
          '''
SELECT COALESCE(SUM(i.amount - i.discount), 0) AS due,
  COALESCE(SUM((SELECT COALESCE(SUM(p.amount),0) FROM fee_payments p
    WHERE p.invoice_id = i.id)), 0) AS got
FROM fee_invoices i WHERE i.status <> 'waived' AND i.period =
  COALESCE((SELECT period FROM fee_invoices WHERE period = ? LIMIT 1),
           (SELECT MAX(period) FROM fee_invoices))
''',
          variables: [Variable<String>(period)],
          readsFrom: {db.feeInvoices, db.feePayments},
        )
        .getSingle();

    // ── ډېر غیرحاضر ─────────────────────────────────────────
    final chronicRows = await db
        .customSelect(
          '''
SELECT s.id, s.first_name || COALESCE(' ' || s.last_name,'') AS name,
  COUNT(*) AS c,
  (SELECT $sectionLabelSql FROM enrollments e
     JOIN sections sec ON sec.id = e.section_id
     JOIN grades g ON g.id = sec.grade_id
     WHERE e.student_id = s.id AND e.is_active = 1 LIMIT 1) AS label
FROM attendances a JOIN students s ON s.id = a.student_id
WHERE a.status = 'absent' AND a.session_id = 0 AND a.date >= ? AND a.date <= ?
  AND s.deleted_at IS NULL AND s.status = 'active'
GROUP BY s.id HAVING c >= 3 ORDER BY c DESC, name LIMIT 50
''',
          variables: [
            Variable<DateTime>(range.from),
            Variable<DateTime>(today),
          ],
          readsFrom: {db.attendances, db.students, db.enrollments},
        )
        .get();
    final chronic = [
      for (final r in chronicRows)
        AbsentStudent(
          r.read<int>('id'),
          r.read<String>('name'),
          r.data['label'] as String?,
          r.read<int>('c'),
        ),
    ];

    final hifz = on('hifz')
        ? await HifzRepository(db).todaySummary(today)
        : (total: 0, recorded: 0);

    // ── کارونه ──────────────────────────────────────────────
    final tasks = <DashTask>[];
    final teachingDay = holiday == null && !isWeekend;
    if (teachingDay && n('st') > 0 && marked == 0) {
      tasks.add(
        DashTask(
          key: 'attendance',
          title: tr('د نن حاضري واخلئ'),
          detail: tr('لا هېڅ شاګرد نه دی نښه شوی.'),
          route: '/attendance',
          priority: 'high',
        ),
      );
    } else if (teachingDay && marked > 0 && marked < summary.total) {
      tasks.add(
        DashTask(
          key: 'attendance',
          title: tr('حاضري نیمګړې ده'),
          detail: tr('پاتې شاګردان لا نه دي نښه شوي.'),
          count: summary.total - marked,
          route: '/attendance',
          priority: 'high',
        ),
      );
    }
    final uncovered = teachingDay
        ? await SubstitutionRepository(db).uncoveredCount(today)
        : 0;
    if (uncovered > 0) {
      tasks.add(
        DashTask(
          key: 'substitute',
          title: tr('درسونه بې‌استاده دي'),
          detail: tr('استاد نن نشته — عوضي ورته وټاکئ.'),
          count: uncovered,
          route: '/timetable/substitutes',
          priority: 'high',
        ),
      );
    }
    if (n('leaves') > 0) {
      tasks.add(
        DashTask(
          key: 'leave',
          title: tr('اجازت نامې ستاسو پرېکړې ته په تمه دي'),
          detail: tr('ومنئ یا يې رد کړئ.'),
          count: n('leaves'),
          route: '/leave',
          priority: 'high',
        ),
      );
    }
    if (n('unnotified') > 0) {
      tasks.add(
        DashTask(
          key: 'notify',
          title: tr('د نن غیرحاضرانو کورنۍ خبرې نه دي'),
          detail: tr('په یوه تڼۍ ټولو ته پیغام ولېږئ.'),
          count: n('unnotified'),
          route: '/messages',
        ),
      );
    }
    if (on('behaviour')) {
      final open = await LogRepository(db).openCount();
      if (open > 0) {
        tasks.add(
          DashTask(
            key: 'behaviour',
            title: tr('سرغړونې تعقیب غواړي'),
            detail: tr('منځنۍ یا جدي پېښې چې لا نه دي تړل شوې.'),
            count: open,
            route: '/students/logs',
          ),
        );
      }
    }
    if (on('hifz') && teachingDay && hifz.total > hifz.recorded) {
      tasks.add(
        DashTask(
          key: 'hifz',
          title: tr('د نن سبق نه دی ثبت شوی'),
          detail: tr('د حفظ شاګردان چې سبق يې لا نه دی لیکل شوی.'),
          count: hifz.total - hifz.recorded,
          route: '/hifz',
        ),
      );
    }
    if (n('debtors') > 0) {
      tasks.add(
        DashTask(
          key: 'fees',
          title: tr('کورنۍ چې فیس يې ځنډېدلی'),
          detail: tr('د ورکړې نېټه يې تېره شوې.'),
          count: n('debtors'),
          route: '/fees/debtors',
        ),
      );
    }
    if (n('unpublished') > 0) {
      tasks.add(
        DashTask(
          key: 'exam',
          title: tr('پایلې لا نه دي خپرې شوې'),
          detail: tr('ازموینه پای ته رسېدلې — نمرې وګورئ او خپرې يې کړئ.'),
          count: n('unpublished'),
          route: '/exams',
        ),
      );
    }
    if (on('library')) {
      final s = await LibraryRepository(db).stats(today);
      if (s.late > 0) {
        tasks.add(
          DashTask(
            key: 'library',
            title: tr('کتابونه ځنډېدلي'),
            detail: tr('د بېرته راوړلو نېټه يې تېره شوې.'),
            count: s.late,
            route: '/library/loans',
          ),
        );
      }
    }
    if (on('inventory')) {
      final low = (await InventoryRepository(
        db,
      ).items()).where((i) => i.isLow).length;
      if (low > 0) {
        tasks.add(
          DashTask(
            key: 'inventory',
            title: tr('په ګدام کې کم شوي شیان'),
            detail: tr('تر ټاکل شوې کچې ښکته شوي.'),
            count: low,
            route: '/inventory',
          ),
        );
      }
    }
    if (n('cards') > 0) {
      tasks.add(
        DashTask(
          key: 'cards',
          title: tr('کارتونه پای ته رسېږي'),
          detail: tr('په دوو اونیو کې باطلېږي — بیا يې چاپ کړئ.'),
          count: n('cards'),
          route: '/id-cards',
          priority: 'info',
        ),
      );
    }
    // ── کمپیوټر پخپله: غلطه نېټه، ډک ډیسک، ډیټابیس پر USB… ────
    for (final r in risks) {
      tasks.add(
        DashTask(
          key: 'safety',
          title: r.title,
          detail: r.detail,
          count: 0,
          route: '/settings/database',
          priority: r.severity == 'error' ? 'high' : 'info',
        ),
      );
    }
    final backupAge = lastBackup == null
        ? null
        : today.difference(dateOnly(lastBackup)).inDays;
    if (n('st') > 0 && (backupAge == null || backupAge > 7)) {
      tasks.add(
        DashTask(
          key: 'backup',
          title: backupAge == null
              ? tr('هېڅ بیک‌اپ نشته')
              : tr('بیک‌اپ زوړ شوی'),
          detail: tr('که کمپیوټر خراب شي، ټوله ډیټا به ورکه شي.'),
          count: backupAge ?? 0,
          route: '/settings/database',
          priority: 'high',
        ),
      );
    }

    // ── راتلونکې ورځې ───────────────────────────────────────
    final until = today.add(const Duration(days: 30));
    final upcoming = <UpcomingItem>[
      for (final h in await holidays.between(today, until))
        () {
          var from = dateOnly(h.fromDate), to = dateOnly(h.toDate);
          if (h.isAnnual) {
            final len = to.difference(from).inDays;
            from = DateTime(today.year, from.month, from.day);
            if (from.add(Duration(days: len)).isBefore(today)) {
              from = DateTime(today.year + 1, from.month, from.day);
            }
            to = DateTime(from.year, from.month, from.day + len);
          }
          return UpcomingItem(
            date: from,
            to: to,
            title: h.name,
            kind: 'holiday',
          );
        }(),
      for (final e
          in await (db.select(db.exams)
                ..where((e) => e.deletedAt.isNull())
                ..where((e) => e.endsOn.isBiggerOrEqualValue(today))
                ..where((e) => e.startsOn.isSmallerOrEqualValue(until)))
              .get())
        UpcomingItem(
          date: dateOnly(e.startsOn),
          to: dateOnly(e.endsOn),
          title: e.name,
          kind: 'exam',
        ),
      for (final e in await EventRepository(db).between(today, until))
        UpcomingItem(
          date: dateOnly(e.date),
          title: e.title,
          kind: 'event',
          detail: [?e.time, ?e.place].join(' · '),
        ),
    ]..sort((a, b) => a.date.compareTo(b.date));

    // ── د پیل ګامونه ────────────────────────────────────────
    final setup = [
      SetupStep(
        key: 'school',
        title: tr('د ادارې پته او لوګو'),
        hint: tr('پر کارتونو، رپوټونو او اسنادو چاپېږي.'),
        route: '/settings/school',
        done:
            (school?.address ?? '').isNotEmpty &&
            (school?.phone ?? '').isNotEmpty,
      ),
      SetupStep(
        key: 'classes',
        title: tr('ټولګي وګورئ'),
        hint: tr('تیار ټولګي شته — خپل نومونه او ظرفیت يې سم کړئ.'),
        route: '/classes',
        done: n('secs') > 0,
      ),
      SetupStep(
        key: 'teachers',
        title: tr('استادان ثبت کړئ'),
        hint: tr('چې مهالویش او حاضري پرې جوړه شي.'),
        route: '/teachers',
        done: n('te') > 0,
      ),
      SetupStep(
        key: 'students',
        title: tr('شاګردان ثبت کړئ'),
        hint: tr('یو یو، یا ډله‌ییز (۲۰ کسه په یوه دقیقه کې).'),
        route: '/students/enroll',
        done: n('st') > 0,
      ),
      SetupStep(
        key: 'timetable',
        title: tr('مهالویش جوړ کړئ'),
        hint: tr('«ځیرک ترتیب» يې په یوه تڼۍ جوړوي.'),
        route: '/timetable',
        done: n('tt') > 0,
      ),
      SetupStep(
        key: 'attendance',
        title: tr('لومړۍ حاضري واخلئ'),
        hint: tr('له لیسته، یا د کارت په سکینولو.'),
        route: '/attendance',
        done: n('att_all') > 0,
      ),
      SetupStep(
        key: 'backup',
        title: tr('د بیک‌اپ ځای وټاکئ'),
        hint: tr('USB یا بل ډرایو — هره ورځ پخپله کاپي کېږي.'),
        route: '/settings/database',
        done: lastBackup != null,
      ),
    ];

    return DashboardData(
      students: n('st'),
      teachers: n('te'),
      staff: n('sf'),
      today: summary,
      holiday: holiday?.name,
      isWeekend: isWeekend,
      feesThisMonth: cash.incomeBy[tr('فیس')] ?? 0,
      feesPayable: inv.data['due'] as int? ?? 0,
      feesCollected: inv.data['got'] as int? ?? 0,
      cashIn: cash.income,
      cashOut: cash.expense,
      balance: balance,
      week: week.reversed.toList(),
      tasks: tasks,
      setup: setup,
      upcoming: upcoming,
      chronic: chronic,
      hifz: hifz,
    );
  }

  /// روغتیا یوازې د تېروتنو شمېر — ګړندۍ، د سایډبار نښې لپاره.
  Future<int> healthErrors() async => (await HealthRepository(
    db,
  ).check()).issues.where((i) => i.severity == 'error').length;

  /// هغه جدولونه چې ډاشبورډ پرې تکیه کوي — د ژوندي تازه کېدو لپاره.
  List<TableInfo> get watched => [
    db.students,
    db.attendances,
    db.staffAttendances,
    db.leaveRequests,
    db.feePayments,
    db.feeInvoices,
    db.cashEntries,
    db.payrollItems,
    db.exams,
    db.holidays,
    db.calendarEvents,
    db.studentLogs,
    db.hifzRecords,
    db.libraryLoans,
    db.inventoryMoves,
    db.substitutions,
    db.timetableEntries,
    db.schools,
    db.teachers,
  ];
}

/// `Actor.system` ته لنډه لار — ازموینې او ډیمو يې کاروي.
const systemActor = Actor.system;
