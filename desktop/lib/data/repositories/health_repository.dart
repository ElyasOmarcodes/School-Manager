
import 'package:drift/drift.dart';

import '../../core/utils/numerals.dart';
import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import 'card_repository.dart';

/// د روغتیا یوه موندنه.
class HealthIssue {
  final String key;
  final String title;

  /// یو عادي کارن باید پوه شي چې دا څه معنا لري او سمول يې څه کوي.
  final String detail;
  final int count;

  /// `error` = ډیټا ناسمه ده؛ `warn` = پاملرنه غواړي؛ `info` = خبر.
  final String severity;

  /// یوه تڼۍ يې سمولی شي؟
  final bool fixable;

  const HealthIssue({
    required this.key,
    required this.title,
    required this.detail,
    required this.count,
    this.severity = 'warn',
    this.fixable = true,
  });
}

class HealthReport {
  final bool fileOk;
  final List<HealthIssue> issues;
  final int tables;
  final int rows;
  final DateTime at;
  const HealthReport({
    required this.fileOk,
    required this.issues,
    required this.tables,
    required this.rows,
    required this.at,
  });
  bool get healthy => fileOk && issues.every((i) => i.severity == 'info');
}

/// **د ډیټابیس روغتیا — د ټولو برخو همغږي.**
///
/// هر جدول پخپله سم وي، خو **تړاوونه** يې ښايي مات شي: یو شاګرد چې
/// فارغ شوی خو نوم‌لیکنه يې لا فعاله ده؛ یوه بل چې «نه دی ورکړل شوی»
/// لیکلی خو پیسې يې راغلي. دا برخه دغسې ځایونه مومي او — کله چې سمون
/// يې بې‌خطره وي — په یوه تڼۍ يې سموي.
class HealthRepository {
  final AppDatabase db;
  HealthRepository(this.db);

  static const _checks =
      <(String key, String title, String detail, String severity, bool fix, String sql)>[
        (
          'multi_enrol',
          'شاګرد په دوو ټولګیو کې',
          'یو شاګرد باید په یوه وخت کې یوازې یو ټولګی ولري. سمون: وروستی '
              'ټولګی پاتې کېږي، زوړ تړل کېږي.',
          'error',
          true,
          'SELECT COUNT(*) AS c FROM (SELECT student_id FROM enrollments '
              'WHERE is_active = 1 GROUP BY student_id HAVING COUNT(*) > 1)',
        ),
        (
          'ghost_enrol',
          'تللی شاګرد لا په ټولګي کې',
          'دا شاګردان فارغ، لېږدېدلي یا ړنګ شوي، خو د ټولګي په شمېر کې لا '
              'راځي. سمون: نوم‌لیکنه يې تړل کېږي؛ تاریخچه پاتې کېږي.',
          'error',
          true,
          'SELECT COUNT(*) AS c FROM enrollments e JOIN students s '
              'ON s.id = e.student_id WHERE e.is_active = 1 AND '
              "(s.deleted_at IS NOT NULL OR s.status NOT IN ('active','suspended'))",
        ),
        (
          'old_year_enrol',
          'فعاله نوم‌لیکنه په تېر کال کې',
          'د تېر درسي کال نوم‌لیکنه باید تړلې وي. سمون: تړل کېږي.',
          'error',
          true,
          'SELECT COUNT(*) AS c FROM enrollments e JOIN academic_years y '
              'ON y.id = e.academic_year_id WHERE e.is_active = 1 AND y.is_current = 0',
        ),
        (
          'ghost_stay',
          'د لیلیې بستر د تللي شاګرد په نوم',
          'بستر نیول شوی ښکاري خو شاګرد نه شته. سمون: بستر خالي کېږي.',
          'error',
          true,
          'SELECT COUNT(*) AS c FROM hostel_stays h JOIN students s '
              'ON s.id = h.student_id WHERE h.to_date IS NULL AND '
              "(s.deleted_at IS NOT NULL OR s.status NOT IN ('active','suspended'))",
        ),
        (
          'invoice_status',
          'د فیس بل حالت له تادیو سره نه جوړېږي',
          'د بل حالت باید تل د تادیو له مجموعې راشي. سمون: له سره حسابېږي.',
          'error',
          true,
          '''
SELECT COUNT(*) AS c FROM (
  SELECT i.status AS st,
    CASE WHEN p.paid <= 0 THEN 'unpaid'
         WHEN p.paid >= i.amount - i.discount THEN 'paid'
         ELSE 'partial' END AS real_st
  FROM fee_invoices i JOIN (
    SELECT i2.id AS iid, COALESCE((SELECT SUM(amount) FROM fee_payments
      WHERE invoice_id = i2.id), 0) AS paid FROM fee_invoices i2
  ) p ON p.iid = i.id
  WHERE i.status <> 'waived') WHERE st <> real_st''',
        ),
        (
          'tt_old_year',
          'د زاړه کال درسونه په مهالویش کې',
          'دا درسونه د تېر کال د ټولګیو دي او ټکرونه غلط ښیي. سمون: لرې کېږي.',
          'error',
          true,
          'SELECT COUNT(*) AS c FROM timetable_entries t '
              'JOIN sections sec ON sec.id = t.section_id '
              'JOIN academic_years y ON y.id = sec.academic_year_id '
              'WHERE y.is_current = 0',
        ),
        (
          'tt_gone_teacher',
          'په مهالویش کې تللی استاد',
          'استاد ړنګ شوی یا يې دنده پرېښې، خو درسونه يې لا په نوم دي. سمون: '
              'خانه «بې‌استاده» کېږي چې نوی استاد ورته وټاکئ.',
          'warn',
          true,
          'SELECT COUNT(*) AS c FROM timetable_entries e JOIN teachers t '
              'ON t.id = e.teacher_id WHERE t.deleted_at IS NOT NULL '
              "OR t.status IN ('resigned','terminated')",
        ),
        (
          'no_qr',
          'کس بې‌له QR کلي',
          'پرته له کلي، کارت يې QR نه لري او سکینر يې نه پېژني. سمون: کلید '
              'ورته جوړېږي.',
          'warn',
          true,
          "SELECT (SELECT COUNT(*) FROM students WHERE COALESCE(qr_secret,'')='')"
              " + (SELECT COUNT(*) FROM teachers WHERE COALESCE(qr_secret,'')='')"
              " + (SELECT COUNT(*) FROM staff_members WHERE COALESCE(qr_secret,'')='') AS c",
        ),
        (
          'no_class',
          'فعال شاګرد بې‌ټولګي',
          'په هېڅ ټولګي کې نه دی، نو په حاضرۍ او نمرو کې نه راځي. د شاګرد '
              'پروفایل ته لاړ شئ او ټولګی ورته وټاکئ.',
          'warn',
          false,
          "SELECT COUNT(*) AS c FROM students s WHERE s.deleted_at IS NULL "
              "AND s.status = 'active' AND NOT EXISTS (SELECT 1 FROM enrollments e "
              'WHERE e.student_id = s.id AND e.is_active = 1)',
        ),
        (
          'over_capacity',
          'ټولګی تر ظرفیت ډک',
          'د دې ټولګیو شمېر تر ظرفیت زیات دی. ظرفیت لوړ کړئ یا جزونه زیات کړئ.',
          'info',
          false,
          'SELECT COUNT(*) AS c FROM sections sec JOIN academic_years y '
              'ON y.id = sec.academic_year_id AND y.is_current = 1 WHERE '
              '(SELECT COUNT(*) FROM enrollments e WHERE e.section_id = sec.id '
              'AND e.is_active = 1) > sec.capacity',
        ),
        (
          'eastern_digits',
          'تلیفونونه په ختیځو شمېرو',
          'پیغام لېږل او لټون لاتیني شمېرې غواړي؛ دا ثبتونه پکې نه موندل '
              'کېږي. سمون: یوازې د شمېرو بڼه بدلېږي — ښودنه هماغسې پاتې کېږي.',
          'warn',
          true,
          "SELECT (SELECT COUNT(*) FROM students WHERE phone GLOB '*[۰-۹٠-٩]*')"
              " + (SELECT COUNT(*) FROM guardians WHERE phone GLOB '*[۰-۹٠-٩]*')"
              " + (SELECT COUNT(*) FROM teachers WHERE phone GLOB '*[۰-۹٠-٩]*')"
              " + (SELECT COUNT(*) FROM staff_members WHERE phone GLOB '*[۰-۹٠-٩]*')"
              ' AS c',
        ),
        (
          'no_phone',
          'والدین بې‌له تلیفونه',
          'که شاګرد غیرحاضر شي، دې کورنیو ته پیغام نه شي تلی.',
          'info',
          false,
          "SELECT COUNT(*) AS c FROM students s WHERE s.deleted_at IS NULL "
              "AND s.status = 'active' AND COALESCE(s.phone,'') = '' AND NOT EXISTS ("
              'SELECT 1 FROM student_guardians sg JOIN guardians gu '
              "ON gu.id = sg.guardian_id WHERE sg.student_id = s.id "
              "AND COALESCE(gu.phone,'') <> '')",
        ),
      ];

  Future<HealthReport> check() async {
    final ok = await db.integrityOk();
    final issues = <HealthIssue>[];

    final fk = await db.customSelect('PRAGMA foreign_key_check').get();
    if (fk.isNotEmpty) {
      issues.add(
        HealthIssue(
          key: 'fk',
          title: 'مات تړاو',
          detail: 'یوه کرښه داسې ریکارډ ته اشاره کوي چې نشته: '
              '${fk.map((r) => r.data['table']).toSet().join('، ')}.',
          count: fk.length,
          severity: 'error',
          fixable: false,
        ),
      );
    }

    for (final (key, title, detail, severity, fix, sql) in _checks) {
      final row = await db.customSelect(sql).getSingle();
      final c = row.data['c'] as int? ?? 0;
      if (c == 0) continue;
      issues.add(
        HealthIssue(
          key: key,
          title: title,
          detail: detail,
          count: c,
          severity: severity,
          fixable: fix,
        ),
      );
    }

    var rows = 0;
    for (final t in db.allTables) {
      final r = await db
          .customSelect('SELECT COUNT(*) AS c FROM ${t.actualTableName}')
          .getSingle();
      rows += r.read<int>('c');
    }
    return HealthReport(
      fileOk: ok,
      issues: issues,
      tables: db.allTables.length,
      rows: rows,
      at: appNow(),
    );
  }

  /// یوه موندنه سموي. هر سمون د تفتیش په تاریخچه کې لیکل کېږي.
  Future<void> fix(String key, {required Actor by}) async {
    final now = dateOnly(appNow()).millisecondsSinceEpoch ~/ 1000;
    await db.transaction(() async {
      switch (key) {
        case 'multi_enrol':
          await db.customUpdate(
            'UPDATE enrollments SET is_active = 0, left_on = $now '
            'WHERE is_active = 1 AND id NOT IN (SELECT MAX(id) FROM enrollments '
            'WHERE is_active = 1 GROUP BY student_id)',
            updates: {db.enrollments},
          );
        case 'ghost_enrol':
          await db.customUpdate(
            "UPDATE enrollments SET is_active = 0, left_on = $now, "
            "outcome = COALESCE(outcome, CASE (SELECT status FROM students s "
            "WHERE s.id = student_id) WHEN 'graduated' THEN 'graduated' "
            "ELSE 'left' END) WHERE is_active = 1 AND student_id IN (SELECT id "
            "FROM students WHERE deleted_at IS NOT NULL OR status NOT IN "
            "('active','suspended'))",
            updates: {db.enrollments},
          );
        case 'old_year_enrol':
          await db.customUpdate(
            'UPDATE enrollments SET is_active = 0, left_on = $now WHERE '
            'is_active = 1 AND academic_year_id IN '
            '(SELECT id FROM academic_years WHERE is_current = 0)',
            updates: {db.enrollments},
          );
        case 'ghost_stay':
          await db.customUpdate(
            'UPDATE hostel_stays SET to_date = $now WHERE to_date IS NULL AND '
            'student_id IN (SELECT id FROM students WHERE deleted_at IS NOT '
            "NULL OR status NOT IN ('active','suspended'))",
            updates: {db.hostelStays},
          );
        case 'invoice_status':
          await db.customUpdate(
            "UPDATE fee_invoices SET status = CASE "
            "WHEN COALESCE((SELECT SUM(amount) FROM fee_payments p WHERE "
            "p.invoice_id = fee_invoices.id), 0) <= 0 THEN 'unpaid' "
            "WHEN COALESCE((SELECT SUM(amount) FROM fee_payments p WHERE "
            "p.invoice_id = fee_invoices.id), 0) >= amount - discount THEN 'paid' "
            "ELSE 'partial' END WHERE status <> 'waived'",
            updates: {db.feeInvoices},
          );
        case 'tt_old_year':
          await db.customUpdate(
            'DELETE FROM substitutions WHERE entry_id IN (SELECT t.id FROM '
            'timetable_entries t JOIN sections s ON s.id = t.section_id JOIN '
            'academic_years y ON y.id = s.academic_year_id WHERE y.is_current = 0)',
            updates: {db.substitutions},
          );
          await db.customUpdate(
            'DELETE FROM timetable_entries WHERE section_id IN (SELECT s.id '
            'FROM sections s JOIN academic_years y ON y.id = s.academic_year_id '
            'WHERE y.is_current = 0)',
            updates: {db.timetableEntries},
          );
        case 'tt_gone_teacher':
          await db.customUpdate(
            'UPDATE timetable_entries SET teacher_id = NULL WHERE teacher_id IN '
            '(SELECT id FROM teachers WHERE deleted_at IS NOT NULL OR status IN '
            "('resigned','terminated'))",
            updates: {db.timetableEntries},
          );
        case 'eastern_digits':
          for (final (table, info) in <(String, TableInfo)>[
            ('students', db.students),
            ('guardians', db.guardians),
            ('teachers', db.teachers),
            ('staff_members', db.staffMembers),
          ]) {
            final rows = await db
                .customSelect(
                  "SELECT id, phone FROM $table WHERE phone GLOB '*[۰-۹٠-٩]*'",
                )
                .get();
            for (final r in rows) {
              await db.customUpdate(
                'UPDATE $table SET phone = ? WHERE id = ?',
                variables: [
                  Variable<String>(Numerals.stored(r.read<String>('phone'))!),
                  Variable<int>(r.read<int>('id')),
                ],
                updates: {info},
              );
            }
          }
        case 'no_qr':
          await CardRepository(db).backfillQrSecrets();
        default:
          return;
      }
      await logAudit(
        db,
        action: 'repair',
        entity: 'database',
        by: by,
        changes: {'fix': key},
      );
    });
  }
}
