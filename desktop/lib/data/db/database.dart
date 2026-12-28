import '../../core/data/afghanistan.dart';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../core/utils/text_search.dart';
import 'tables/academic_tables.dart';
import 'tables/comm_tables.dart';
import 'tables/core_tables.dart';
import 'tables/finance_tables.dart';
import 'tables/life_tables.dart';
import 'tables/link_tables.dart';

part 'database.g.dart';

/// **د یوه بخش نوم په SQL کې** — «لسم — الف»، یا که درجه اجزا نه
/// لري یوازې «درجه اولی».
///
/// پخوا هرې پوښتنې `g.name || ' — ' || sec.name` لیکل، نو د مدرسې هره
/// بې‌اجزا درجه د یوې بې‌ځایه کرښې سره ښکارېده: «درجه اولی — ».
/// (په پوښتنه کې باید د درجې لنډ نوم `g` او د بخش `sec` وي.)
const sectionLabelSql =
    "(g.name || CASE WHEN TRIM(sec.name) = '' THEN '' "
    "ELSE ' — ' || sec.name END)";

/// هماغه لیبل په Dart کې: «لسم — الف»، بې‌اجزا درجه یوازې «درجه تاسعه».
String sectionLabel(String? grade, String? section) => [
  grade,
  section,
].whereType<String>().where((x) => x.trim().isNotEmpty).join(' — ');

/// **د شاګرد د ورځې رسمي حاضري** = `session_id = 0`.
///
/// ښوونځی په یوه ورځ کې څو ناستې لرلای شي (سهار، ماسپښین تکرار، حفظ)،
/// او هره یې خپله کرښه لیکي. هره پوښتنه چې **ورځې** شمېري — راپور،
/// پیغام، اعلان، د والدینو اپ — باید یوازې رسمي حاضري وګوري؛ که نه،
/// یو غیرحاضر شاګرد دوه ځله شمېرل کېږي.
const officialDay = 'session_id = 0';

/// **د استاد او کارمند د ورځې حاضري** — یو کس، یوه ورځ، یوه کرښه.
///
/// د دوی ناسته ډېر ځله بېله وي («د استادانو حاضري»)، نو یوازې صفر کتل
/// بس نه دي: که رسمي کرښه وي هغه، که نه د ورځې لومړۍ ناسته.
const staffDaySql =
    '(SELECT x.* FROM staff_attendances x WHERE x.session_id = '
    '(SELECT MIN(y.session_id) FROM staff_attendances y '
    'WHERE y.person_kind = x.person_kind AND y.person_id = x.person_id '
    'AND y.date = x.date))';

/// **یوازې د روان کال بخشونه.**
///
/// هر درسي کال خپل بخشونه لري: د پروسږکال «درجه اولی» او د سږکال «درجه
/// اولی» دوه بېلې کرښې دي. هره پوښتنه چې بخشونه لیکي او دا شرط هېر
/// کړي، له ارتقا وروسته هره درجه دوه ځله ښیي.
String currentYearSql(String sec) =>
    '$sec.academic_year_id = COALESCE((SELECT id FROM academic_years '
    'WHERE is_current = 1 ORDER BY id DESC LIMIT 1), $sec.academic_year_id)';

/// **د یوه بخش شاګردان — روان کال که تېر.**
///
/// په روان کال کې «شاګرد» هغه دی چې نوم‌لیکنه يې فعاله ده. خو کله چې
/// کال وتړل شي، ټولې نوم‌لیکنې تړل کېږي — او که یوازې `is_active`
/// وګورو، د تېر کال هره کارنامه به تشه وي. نو په تړلي کال کې هغه
/// کسان هم راځي چې کال يې **تر پایه** ویلی دی.
String rosterSql(String e) =>
    "($e.is_active = 1 OR ($e.outcome IN ('promoted','repeated','graduated') "
    'AND EXISTS (SELECT 1 FROM academic_years ay '
    'WHERE ay.id = $e.academic_year_id AND ay.is_current = 0 '
    // د کال په منځ کې وتلی کس د کال د پای په لیست کې نه راځي.
    'AND COALESCE($e.left_on, ay.ends_on) >= '
    'MIN(COALESCE(ay.closed_at, ay.ends_on), ay.ends_on))))';

/// د یوې ازموینې شاګردان — یوازې د **هماغه کال** بخشونه. ټولګي له کاله
/// کال ته پاتې کېږي، نو پرته له دې به د تېر کال ازموینه د سږني ټولګي
/// شاګردان ښودل.
String examRosterSql(String e, String examId) =>
    '${rosterSql(e)} AND $e.academic_year_id = '
    '(SELECT academic_year_id FROM exams WHERE id = $examId)';

@DriftDatabase(
  tables: [
    Schools,
    AppUsers,
    AcademicYears,
    Grades,
    Sections,
    Subjects,
    Students,
    Guardians,
    StudentGuardians,
    Teachers,
    StaffMembers,
    Enrollments,
    Attendances,
    StaffAttendances,
    CardTemplates,
    Holidays,
    LeaveRequests,
    AuditLogs,
    // ── څلورم پړاو: اړیکه ─────────────────────────────────
    Devices,
    MessageTemplates,
    Messages,
    AppNotifications,
    // ── پنځم/شپږم پړاو: مهالویش او ازموینې ────────────────
    TimeSlots,
    TimetableEntries,
    AttendanceSessions,
    Exams,
    ExamSubjects,
    Marks,
    // ── اتم/نهم پړاو: پیسې ────────────────────────────────
    FeeTypes,
    FeeInvoices,
    FeePayments,
    PayrollRuns,
    PayrollItems,
    // ── نسخه ۱۲: د ادارې پاتې ژوند ────────────────────────
    HifzProfiles,
    HifzRecords,
    StudentLogs,
    CashCategories,
    CashEntries,
    LibraryBooks,
    LibraryLoans,
    HostelRooms,
    HostelStays,
    Certificates,
    QuestionPapers,
    Substitutions,
    InventoryItems,
    InventoryMoves,
    CalendarEvents,
    // ── نسخه ۱۷: د تلیفونونو تړلي پاکټونه ─────────────────
    LinkBoxes,
    LinkParts,
    LinkInvites,
    LinkCommands,
    LinkState,
    LinkDirty,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// د ټاکل شوي مسیر څخه ډیټابیس پرانیزي.
  ///
  /// دلته یو مهم تنظیم دی: **WAL**. له هغې پرته، کله چې د حاضرۍ
  /// پاڼه لیکي، رپوټ نه شي لوستلی. له WAL سره دواړه یو ځای کار کوي.
  factory AppDatabase.atPath(String dbPath) {
    return AppDatabase(
      NativeDatabase(
        File(dbPath),
        setup: (raw) {
          raw.execute('PRAGMA journal_mode = WAL;');
          raw.execute('PRAGMA foreign_keys = ON;');
          // هر ثبت سمدلاسه پر ډیسک. `NORMAL` لږ ګړندی دی، خو برېښنا چې
          // ولاړه شي وروستي ثبتونه بیایي — او دلته برېښنا ډېره ځي.
          raw.execute('PRAGMA synchronous = FULL;');
          // ۶۴MB کیش — د زرګونو کرښو د جدولونو لپاره.
          raw.execute('PRAGMA cache_size = -64000;');
          raw.execute('PRAGMA busy_timeout = 5000;');
          _searchFunction(raw);
        },
      ),
    );
  }

  /// د یادښت دننه ډیټابیس — یوازې د ازموینو لپاره.
  factory AppDatabase.memory() => AppDatabase(
    NativeDatabase.memory(
      setup: (raw) {
        raw.execute('PRAGMA foreign_keys = ON;');
        _searchFunction(raw);
      },
    ),
  );

  /// `hit(متن, لټون)` — وګوره [textHit].
  static void _searchFunction(Database raw) => raw.createFunction(
    functionName: 'hit',
    argumentCount: const AllowedArgumentCount(2),
    deterministic: true,
    function: (a) => textHit('${a[0] ?? ''}', '${a[1] ?? ''}') ? 1 : 0,
  );

  @override
  int get schemaVersion => version;

  /// د سکیما نسخه — د بیک‌اپ د کتنې لپاره هم، پرته له پرانیستلو.
  static const version = 17;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      // ── ۱ → ۲: د اړیکې جدولونه ──────────────────────────
      // دا ښوونځی ښايي نیم کال کار کړی وي؛ د شاګردانو او حاضرۍ
      // ډیټا باید سالمه پاتې شي. نو یوازې نوي جدولونه زیاتوو —
      // زاړه نه لمسوو.
      if (from < 2) {
        await m.createTable(devices);
        await m.createTable(messageTemplates);
        await m.createTable(messages);
        await m.createTable(appNotifications);
      }

      // ── ۲ → ۳: مهالویش، ازموینې، نمرې ───────────────────
      if (from < 3) {
        await m.createTable(timeSlots);
        await m.createTable(timetableEntries);
        await m.createTable(exams);
        await m.createTable(examSubjects);
        await m.createTable(marks);
      }

      // ── ۳ → ۴: فیس او معاشونه ───────────────────────────
      if (from < 4) {
        await m.createTable(feeTypes);
        await m.createTable(feeInvoices);
        await m.createTable(feePayments);
        await m.createTable(payrollRuns);
        await m.createTable(payrollItems);
      }

      // ── ۴ → ۵: مدرسه، سکونت، او د حاضرۍ ناستې ────────────
      //
      // دلته ستنې زیاتېږي، نه جدولونه بدلېږي — نو موجوده ډیټا
      // بشپړه پاتې کېږي. هره نوې ستنه یا `nullable` ده یا تلواله
      // ارزښت لري.
      if (from < 5) {
        await m.createTable(attendanceSessions);

        await m.addColumn(schools, schools.timetableMode);
        await m.addColumn(schools, schools.defaultCapacity);
        await m.addColumn(schools, schools.classesView);

        await m.addColumn(subjects, subjects.book);
        await m.addColumn(subjects, subjects.difficulty);

        await m.addColumn(students, students.province);
        await m.addColumn(students, students.district);
        await m.addColumn(students, students.village);
        await m.addColumn(students, students.residency);
        await m.addColumn(students, students.fingerprintId);

        // **دا یوازې یوه نوې ستنه نه ده.** د حاضرۍ یوځلي کلی له
        // `(شاګرد، نېټه)` څخه `(شاګرد، نېټه، ناسته)` ته بدلېږي، او
        // SQLite د `ALTER TABLE` له لارې قید نه بدلوي. نو جدول له
        // سره جوړېږي او زړه ډیټا پکې لېږدېږي — د زړو کرښو ناسته
        // صفر ګرځي، یعنې «د ورځې عمومي حاضري».
        await m.alterTable(
          // drift دا API «تجربوي» بولي، خو د یوځلي کلي د بدلولو
          // بله لار نشته — او همدا هغه لار ده چې د drift خپل
          // سند يې وړاندیز کوي.
          // ignore: experimental_member_use
          TableMigration(
            attendances,
            newColumns: [attendances.sessionId],
            columnTransformer: {attendances.sessionId: const Constant(0)},
          ),
        );
      }

      // ── ۵ → ۶: د کارمندانو حاضري، د کارت نمونې، د مهالویش
      //           جوړښت، او د ازموینې وزن ───────────────────
      if (from < 6) {
        await m.createTable(staffAttendances);
        await m.createTable(cardTemplates);

        await m.addColumn(schools, schools.periodsPerDay);
        await m.addColumn(schools, schools.periodMinutes);
        await m.addColumn(schools, schools.breakAfterPeriods);
        await m.addColumn(schools, schools.breakMinutes);
        await m.addColumn(schools, schools.breaksPerDay);

        await m.addColumn(teachers, teachers.fingerprintId);
        await m.addColumn(teachers, teachers.cardVersion);

        await m.addColumn(staffMembers, staffMembers.qrSecret);
        await m.addColumn(staffMembers, staffMembers.fingerprintId);
        await m.addColumn(staffMembers, staffMembers.cardVersion);
        await m.addColumn(staffMembers, staffMembers.photoPath);

        await m.addColumn(exams, exams.weightPercent);
      }

      // ── ۶ → ۷: د کارت د باطلېدو نېټه ────────────────────
      // کارت د یوه درسي کال لپاره دی. زاړه ریکارډونه `null`
      // پاتې کېږي — یعنې «لا نه دی چاپ شوی»، نه «تر ابده روان».
      if (from < 7) {
        await m.addColumn(students, students.cardExpiresOn);
        await m.addColumn(teachers, teachers.cardExpiresOn);
        await m.addColumn(staffMembers, staffMembers.cardExpiresOn);
      }

      // ── ۷ → ۸: د هر ساعت خپله اوږدوالی ──────────────────
      // تش پاتې کېږي، یعنې «ټول یو شان» — نو زاړه ښوونځي هېڅ
      // بدلون نه ویني.
      if (from < 8) {
        await m.addColumn(schools, schools.periodMinutesCsv);
      }

      // ── ۸ → ۹: کتاب خپل استاد او خپلې پاڼې لري ───────────
      if (from < 9) {
        await m.addColumn(subjects, subjects.teacherId);
        await m.addColumn(subjects, subjects.pages);
      }

      // ── ۹ → ۱۰: د ښوونځي رخصتۍ ────────────────────────────
      if (from < 10) {
        await m.createTable(holidays);
      }

      // ── ۱۰ → ۱۱: د مهالویش د رنګ تنظیم ───────────────────
      if (from < 11) {
        await m.addColumn(schools, schools.timetableColorBy);
      }

      // ── ۱۱ → ۱۲: د ادارې پاتې ژوند ───────────────────────
      // یوازې نوي جدولونه او درې `nullable` ستنې — هېڅ زوړ ریکارډ نه
      // لمسېږي.
      if (from < 12) {
        for (final t in <TableInfo<Table, dynamic>>[
          hifzProfiles,
          hifzRecords,
          studentLogs,
          cashCategories,
          cashEntries,
          libraryBooks,
          libraryLoans,
          hostelRooms,
          hostelStays,
          certificates,
          questionPapers,
          substitutions,
          inventoryItems,
          inventoryMoves,
          calendarEvents,
        ]) {
          await m.createTable(t);
        }
        await m.addColumn(schools, schools.disabledModules);
        await m.addColumn(academicYears, academicYears.closedAt);
        await m.addColumn(enrollments, enrollments.outcome);
      }

      // ── ۱۲ → ۱۳: د ازموینو طرحه (۴۰ + ۶۰) ─────────────────
      // پخوا «۱۰۰» یعنې «وزن نه دی ټاکل شوی». اوس وزن = د کال په ۱۰۰
      // کې د ازموینې نمرې؛ میاشتنۍ او کوچنۍ نه پکې شمېرل کېږي. لیکل
      // شوې نمرې نه بدلېږي — یوازې هغه وزن چې کارن نه و ټاکلی.
      if (from < 13) {
        await m.addColumn(schools, schools.examSchemeJson);
        await customStatement(
          "UPDATE exams SET weight_percent = CASE exam_type "
          "WHEN 'midterm' THEN 40 WHEN 'final' THEN 60 ELSE 0 END "
          'WHERE weight_percent = 100',
        );
      }

      // ── ۱۳ → ۱۴: یو زیانمن index ───────────────────────────
      // `(session_id, date)` د نږدې ټولو کرښو لپاره یو ارزښت لري (صفر)،
      // خو SQLite بیا هم د `(student_id, date)` پر ځای ټاکه — نو د هر
      // شاګرد لپاره يې د ټول ښوونځي کال لټاوه: د ارتقا جدول د ۸۵۰
      // شاګردانو سره ۳۲ ثانیې نیولې.
      if (from < 14) {
        await customStatement('DROP INDEX IF EXISTS ix_att_session');
      }

      // ── ۱۴ → ۱۵: د تلوالو نومونو ژبه ───────────────────────
      if (from < 15) {
        await m.addColumn(schools, schools.namesLocale);
        // د ولسوالیو پخوانۍ ناسمې املاوې — که نه، د فلټر په لیست کې یوه
        // ولسوالي دوه ځله راځي.
        for (final MapEntry(key: old, value: name)
            in renamedDistricts.entries) {
          await customStatement(
            'UPDATE students SET district = ? WHERE district = ?',
            [name, old],
          );
        }
      }

      // ── ۱۵ → ۱۶: د ژغورنې کوډ ──────────────────────────────
      if (from < 16) {
        await m.addColumn(schools, schools.recoveryHash);
        await m.addColumn(schools, schools.recoverySalt);
        await m.addColumn(schools, schools.recoverySetAt);
      }

      // ── ۱۶ → ۱۷: د تلیفونونو نوې اړیکه ─────────────────────
      if (from < 17) {
        for (final t in <TableInfo<Table, dynamic>>[
          linkBoxes,
          linkParts,
          linkInvites,
          linkCommands,
          linkState,
          linkDirty,
        ]) {
          await m.createTable(t);
        }
        if (from >= 2) {
          await m.addColumn(devices, devices.boxId);
          await m.addColumn(devices, devices.inviteId);
          await m.addColumn(devices, devices.linkV);
          // د زاړه اپ تلیفونونه (بې پوست‌بکسه) نور کار نه کوي.
          await customStatement(
            'UPDATE devices SET revoked_at = paired_at '
            'WHERE box_id IS NULL AND revoked_at IS NULL',
          );
          await customStatement('DROP TABLE IF EXISTS pairing_codes');
        }
      }
      await _createIndexes();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );

  /// **دا هغه برخه ده چې د سرعت پرېکړه کوي** — نه ژبه.
  ///
  /// د ۸۵۰ شاګردانو په یوه کال کې ~۱۷۰,۰۰۰ د حاضرۍ کرښې جوړېږي.
  /// له دې index څخه پرته، «د احمد د میاشتې حاضري» ټول جدول لټوي.
  /// له index سره، ځواب په څو ملي‌ثانیو کې راځي.
  Future<void> _createIndexes() async {
    const stmts = [
      // حاضري — تر ټولو دروند جدول.
      'CREATE INDEX IF NOT EXISTS ix_att_student_date '
          'ON attendances (student_id, date DESC)',
      'CREATE INDEX IF NOT EXISTS ix_att_date_status '
          'ON attendances (date, status)',
      'CREATE INDEX IF NOT EXISTS ix_att_section_date '
          'ON attendances (section_id, date)',
      // هغه غیرحاضران چې لا خبر نه دي شوي — د خبرتیا لپاره.
      'CREATE INDEX IF NOT EXISTS ix_att_pending_notify '
          'ON attendances (date, parent_notified) '
          'WHERE status = \'absent\'',

      // شاګردان — لټون او لیستونه.
      'CREATE INDEX IF NOT EXISTS ix_students_admission '
          'ON students (admission_no)',
      'CREATE INDEX IF NOT EXISTS ix_students_status '
          'ON students (status) WHERE deleted_at IS NULL',
      'CREATE INDEX IF NOT EXISTS ix_students_name '
          'ON students (first_name, last_name)',

      // ثبت — «د دې بخش شاګردان» تر ټولو ډېر پوښتل کېږي.
      'CREATE INDEX IF NOT EXISTS ix_enroll_section '
          'ON enrollments (section_id, is_active)',
      'CREATE INDEX IF NOT EXISTS ix_enroll_student '
          'ON enrollments (student_id, academic_year_id)',

      // اجازت نامې — د حاضرۍ ماشین دا په هره سکین کې پوښتي،
      // نو باید ډېر ګړندی وي.
      'CREATE INDEX IF NOT EXISTS ix_leave_student_range '
          'ON leave_requests (student_id, from_date, to_date, status)',
      'CREATE INDEX IF NOT EXISTS ix_leave_status '
          'ON leave_requests (status, from_date)',

      // سرپرستان.
      'CREATE INDEX IF NOT EXISTS ix_sg_student '
          'ON student_guardians (student_id)',

      // د کارمندانو حاضري — د شاګردانو په څېر، خو خپل جدول.
      'CREATE INDEX IF NOT EXISTS ix_satt_person_date '
          'ON staff_attendances (person_kind, person_id, date DESC)',
      'CREATE INDEX IF NOT EXISTS ix_satt_date '
          'ON staff_attendances (date, session_id)',

      // د کارت نمونې — هر لیدونکي لپاره فعاله یوه.
      'CREATE INDEX IF NOT EXISTS ix_card_audience '
          'ON card_templates (audience, is_active) WHERE deleted_at IS NULL',

      // تفتیش.
      'CREATE INDEX IF NOT EXISTS ix_audit_at ON audit_logs (at DESC)',
      'CREATE INDEX IF NOT EXISTS ix_audit_entity '
          'ON audit_logs (entity, entity_id)',

      // ── اړیکه ─────────────────────────────────────────────
      // هر API غوښتنه له توکن سره راځي — دا لټون باید فوري وي.
      'CREATE INDEX IF NOT EXISTS ix_devices_token '
          'ON devices (token_hash) WHERE revoked_at IS NULL',
      'CREATE INDEX IF NOT EXISTS ix_devices_guardian '
          'ON devices (guardian_id)',
      'CREATE INDEX IF NOT EXISTS ix_link_parts_v ON link_parts (v)',
      'CREATE UNIQUE INDEX IF NOT EXISTS ux_box_guardian '
          'ON link_boxes (guardian_id) WHERE guardian_id IS NOT NULL',
      'CREATE UNIQUE INDEX IF NOT EXISTS ux_box_user '
          'ON link_boxes (user_id) WHERE user_id IS NOT NULL',
      'CREATE INDEX IF NOT EXISTS ix_link_invites_box '
          'ON link_invites (box_id, expires_at)',

      // د پیغامونو لیست او د بیا-هڅې قطار.
      'CREATE INDEX IF NOT EXISTS ix_msg_created '
          'ON messages (created_at DESC)',
      'CREATE INDEX IF NOT EXISTS ix_msg_status '
          'ON messages (status, created_at)',
      'CREATE INDEX IF NOT EXISTS ix_msg_guardian '
          'ON messages (guardian_id, created_at DESC)',
      'CREATE INDEX IF NOT EXISTS ix_msg_student_date '
          'ON messages (student_id, related_date)',

      // د مدیر د اپ صندوق.
      'CREATE INDEX IF NOT EXISTS ix_notif_inbox '
          'ON app_notifications (audience, created_at DESC)',

      // ── مهالویش ───────────────────────────────────────────
      // د بخش د ورځې لیست — د مهالویش پاڼه يې هر کلیک کې پوښتي.
      'CREATE INDEX IF NOT EXISTS ix_tt_section '
          'ON timetable_entries (section_id, day_of_week, slot_id)',
      // **د ټکر کتنه پر دې ولاړه ده.** «دا استاد په دې ورځ، په دې
      // ساعت کې بل ځای بوخت دی؟» — پرته له دې به هر ذخیره کول د
      // ټول جدول لټون کاوه.
      'CREATE INDEX IF NOT EXISTS ix_tt_teacher '
          'ON timetable_entries (teacher_id, day_of_week, slot_id)',

      // ── ازموینې ───────────────────────────────────────────
      'CREATE INDEX IF NOT EXISTS ix_exam_year '
          'ON exams (academic_year_id, term)',
      'CREATE INDEX IF NOT EXISTS ix_exsub_exam '
          'ON exam_subjects (exam_id, grade_id, sort_order)',
      // د نتیجې محاسبه د شاګرد په کچه راټولوي.
      'CREATE INDEX IF NOT EXISTS ix_marks_student '
          'ON marks (student_id, exam_subject_id)',
      'CREATE INDEX IF NOT EXISTS ix_marks_subject '
          'ON marks (exam_subject_id)',

      // ── فیس ───────────────────────────────────────────────
      // «د دې شاګرد پاتې پور څومره دی؟» — د ریسیپشن تر ټولو عامه
      // پوښتنه، نو باید فوري وي.
      'CREATE INDEX IF NOT EXISTS ix_inv_student '
          'ON fee_invoices (student_id, period)',
      // «څوک يې نه دی ورکړی؟» — د میاشتې د پای رپوټ.
      'CREATE INDEX IF NOT EXISTS ix_inv_status '
          'ON fee_invoices (period, status)',
      'CREATE INDEX IF NOT EXISTS ix_pay_invoice '
          'ON fee_payments (invoice_id)',
      'CREATE INDEX IF NOT EXISTS ix_pay_date '
          'ON fee_payments (paid_on DESC)',

      // ── معاشونه ───────────────────────────────────────────
      'CREATE INDEX IF NOT EXISTS ix_payroll_items '
          'ON payroll_items (run_id)',

      // ── سکونت او ناستې ────────────────────────────────────
      // د ولایت له مخې فلټر — د شاګردانو پاڼه يې کاروي.
      'CREATE INDEX IF NOT EXISTS ix_students_province '
          'ON students (province, district)',
      'CREATE INDEX IF NOT EXISTS ix_students_residency '
          'ON students (residency) WHERE deleted_at IS NULL',

      // ── نسخه ۱۲ ───────────────────────────────────────────
      // د شاګرد پروفایل له هر جدول څخه «د دې شاګرد» پوښتنه کوي.
      'CREATE INDEX IF NOT EXISTS ix_hifz_student '
          'ON hifz_records (student_id, date DESC)',
      'CREATE INDEX IF NOT EXISTS ix_hifz_date ON hifz_records (date, kind)',
      'CREATE INDEX IF NOT EXISTS ix_slog_student '
          'ON student_logs (student_id, date DESC) WHERE deleted_at IS NULL',
      'CREATE INDEX IF NOT EXISTS ix_slog_date '
          'ON student_logs (date DESC) WHERE deleted_at IS NULL',
      'CREATE INDEX IF NOT EXISTS ix_cash_date '
          'ON cash_entries (date DESC) WHERE deleted_at IS NULL',
      'CREATE INDEX IF NOT EXISTS ix_payroll_paid '
          'ON payroll_items (paid_at) WHERE paid_at IS NOT NULL',
      'CREATE INDEX IF NOT EXISTS ix_loan_open '
          'ON library_loans (due_on) WHERE returned_on IS NULL',
      'CREATE INDEX IF NOT EXISTS ix_loan_borrower '
          'ON library_loans (borrower_kind, borrower_id)',
      'CREATE INDEX IF NOT EXISTS ix_loan_book ON library_loans (book_id)',
      'CREATE INDEX IF NOT EXISTS ix_stay_room '
          'ON hostel_stays (room_id) WHERE to_date IS NULL',
      'CREATE INDEX IF NOT EXISTS ix_stay_student '
          'ON hostel_stays (student_id)',
      'CREATE INDEX IF NOT EXISTS ix_cert_student '
          'ON certificates (student_id)',
      'CREATE INDEX IF NOT EXISTS ix_paper_exam '
          'ON question_papers (exam_id, grade_id)',
      'CREATE INDEX IF NOT EXISTS ix_sub_date ON substitutions (date)',
      'CREATE INDEX IF NOT EXISTS ix_moves_item '
          'ON inventory_moves (item_id, date DESC)',
      'CREATE INDEX IF NOT EXISTS ix_events_date '
          'ON calendar_events (date) WHERE deleted_at IS NULL',

      // **د همغږۍ ساتونکی:** یو شاګرد په یوه وخت کې یوازې یوه فعاله
      // نوم‌لیکنه لري، او یوازې یوه خلاصه د لیلیې موده.
      'CREATE UNIQUE INDEX IF NOT EXISTS ux_stay_open '
          'ON hostel_stays (student_id) WHERE to_date IS NULL',
    ];
    for (final s in [...stmts, ...linkTriggers]) {
      await customStatement(s);
    }
  }

  /// د ډیټابیس روغتیا کتنه — د مسیر بدلولو مخکې او وروسته کارېږي.
  Future<bool> integrityOk() async {
    final rows = await customSelect('PRAGMA integrity_check').get();
    if (rows.isEmpty) return false;
    return rows.first.data.values.first.toString().toLowerCase() == 'ok';
  }

  /// د WAL فایل اصلي ډیټابیس ته ننباسي — مخکې له بیک‌اپ یا کاپي.
  Future<void> checkpoint() async {
    await customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
  }
}

/// د ډیټابیس د فایل جوړول/کتل — پرته له دې چې drift پرانیزي.
///
/// د ویزارډ لپاره پکار دی: مخکې له دې چې کارن «جوړ کړه» ووهي،
/// باید وګورو چې دا فایل لا موجود دی که نه.
/// هغه څه چې یو موجود ډیټابیس پخپله زموږ ته وايي.
class DatabasePeek {
  final String? schoolName;
  final String? schoolKind;
  final String? address;
  final String? phone;
  final String? dayStart;
  final String? dayEnd;
  final int? lateAfterMinutes;

  /// څو فعال کاروونکي پکې شته. **له صفره ډېر یعنې: نوی مدیر مه
  /// جوړوه** — کارن خپل پخوانی حساب لري.
  final int userCount;
  final String? adminUsername;
  final int studentCount;

  /// د سکیما نسخه — که له دې پروګرامه نوې وي، پرانیستل يې خوندي نه دي.
  final int version;

  const DatabasePeek({
    this.version = 0,
    this.schoolName,
    this.schoolKind,
    this.address,
    this.phone,
    this.dayStart,
    this.dayEnd,
    this.lateAfterMinutes,
    this.userCount = 0,
    this.adminUsername,
    this.studentCount = 0,
  });

  bool get hasSchool => (schoolName ?? '').trim().isNotEmpty;
  bool get hasUsers => userCount > 0;
}

class DatabaseFile {
  static const fileName = 'school.db';

  /// **د یوه موجود ډیټابیس لنډه کتنه — پرته له پرانیستلو.**
  ///
  /// **دا ولې پکار ده؟** ځکه چې یو موجود ډیټابیس **پخپله پوهېږي**
  /// چې د کوم ښوونځي دی. که ویزارډ بیا هم نوم، نوعیت او د مدیر
  /// حساب وغوښت، کارن ته يې دوه ستونزې ورکولې:
  ///
  ///   ۱. هغه به يې بیا لیکلو ته اړ و — او که يې یو توری بدل
  ///      لیکه، پروګرام به يې «مدرسه» ښوونځی ګڼلی و.
  ///   ۲. د مدیر حساب به يې دوه ځله جوړېده، یا بدتر: کارن به يې
  ///      یو نوی پټ‌نوم ټاکه او فکر يې کاوه چې زوړ به يې بدل کړي —
  ///      خو زوړ به لا هم کار کاوه.
  ///
  /// نو دلته یوازې **لولو**، هېڅ نه لیکو، او ویزارډ ته وایو چې څه
  /// پکې شته.
  static DatabasePeek? peek(String path) {
    if (!isValidSqlite(path)) return null;
    try {
      final db = _look(path);
      try {
        String? text(ResultSet r, String col) {
          if (r.isEmpty) return null;
          return r.first[col]?.toString();
        }

        var school = <String, Object?>{};
        try {
          final r = db.select('SELECT * FROM schools LIMIT 1');
          if (r.isNotEmpty) school = Map.of(r.first);
        } catch (_) {
          // زوړ یا بل ډول ډیټابیس — تش پرېږده.
        }

        var users = 0;
        String? firstAdmin;
        try {
          final r = db.select(
            'SELECT COUNT(*) AS c FROM app_users WHERE is_active = 1',
          );
          users = int.tryParse(text(r, 'c') ?? '0') ?? 0;
          final a = db.select(
            "SELECT username FROM app_users WHERE role = 'admin' "
            'ORDER BY id LIMIT 1',
          );
          firstAdmin = text(a, 'username');
        } catch (_) {}

        var students = 0;
        try {
          final r = db.select(
            'SELECT COUNT(*) AS c FROM students WHERE deleted_at IS NULL',
          );
          students = int.tryParse(text(r, 'c') ?? '0') ?? 0;
        } catch (_) {}

        return DatabasePeek(
          version: db.userVersion,
          schoolName: school['name'] as String?,
          schoolKind: school['kind'] as String?,
          address: school['address'] as String?,
          phone: school['phone'] as String?,
          dayStart: school['day_start'] as String?,
          dayEnd: school['day_end'] as String?,
          lateAfterMinutes: (school['late_after_minutes'] as int?),
          userCount: users,
          adminUsername: firstAdmin,
          studentCount: students,
        );
      } finally {
        db.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  /// یوازې د لوستلو لپاره. SQLite د WAL فایل په کتلو کې هم تر څنګ `-wal` او
  /// `-shm` جوړوي؛ که هېڅ نا‌لېږدول شوی بدلون نه وي، `immutable` يې مخه
  /// نیسي — د مدیر د USB پوښۍ پاکه پاتې کېږي.
  static Database _look(String path) => File('$path-wal').existsSync()
      ? sqlite3.open(path, mode: OpenMode.readOnly)
      : sqlite3.open(
          '${Uri.file(p.absolute(path))}?immutable=1',
          uri: true,
          mode: OpenMode.readOnly,
        );

  /// ازمويي چې دا فایل ریښتیا یو SQLite ډیټابیس دی —
  /// چې کارن تېروتنې سره کوم بل فایل ونه ټاکي.
  static bool isValidSqlite(String path) {
    final f = File(path);
    if (!f.existsSync()) return false;
    try {
      final db = _look(path);
      try {
        final r = db.select('PRAGMA integrity_check');
        return r.isNotEmpty &&
            r.first.values.first.toString().toLowerCase() == 'ok';
      } finally {
        db.dispose();
      }
    } catch (_) {
      return false;
    }
  }
}
