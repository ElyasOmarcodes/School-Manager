import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/utils/calendars.dart';
import '../db/database.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

/// د جدول نوم ← هغه څه چې کارن يې پېژني.
Map<String, String> get auditEntities => {
  'students': tr('شاګرد'),
  'teachers': tr('استاد'),
  'staff_members': tr('کارمند'),
  'app_users': tr('د سیسټم کارن'),
  'attendance': tr('حاضري'),
  'attendance_lock': tr('د حاضرۍ پاڼه'),
  'marks': tr('نمرې'),
  'fee_invoices': tr('فیس'),
  'payroll_runs': tr('معاشات'),
  'cash_entries': tr('صندوق'),
  'leave_requests': tr('رخصتي'),
  'messages': tr('پیغام'),
  'student_logs': tr('سلوک'),
  'certificates': tr('سند'),
  'hifz_profiles': tr('حفظ'),
  'question_papers': tr('سوالیه پاڼه'),
  'library_books': tr('کتاب'),
  'library_loans': tr('د کتاب امانت'),
  'hostel_rooms': tr('د لیلیې خونه'),
  'hostel_stays': tr('د لیلیې بستر'),
  'inventory_items': tr('د ګدام توکی'),
  'calendar_events': tr('پېښه'),
  'academic_years': tr('درسي کال'),
  'devices': tr('موبایل'),
  'database': tr('ډیټابیس'),
};

Map<String, String> get auditActions => {
  'create': tr('زیات کړ'),
  'update': tr('بدل کړ'),
  'delete': tr('ړنګ کړ'),
  'login': tr('ننوت'),
  'logout': tr('ووت'),
  'rollover': tr('کال وتاړه'),
  'repair': tr('سم کړ'),
  'restore': tr('له بیک‌اپه بېرته راوړ'),
};

class AuditRow {
  final AuditLog log;

  /// د هغه کس نوم چې بدلون پرې شوی — که وپېژندل شي.
  final String? target;

  /// چا کړی — بشپړ نوم، نه «admin»؛ که حساب نشته، هماغه لیکلی نوم.
  final String? who;
  const AuditRow({required this.log, this.target, this.who});

  String get entityLabel => auditEntities[log.entity] ?? log.entity;
  String get actionLabel => auditActions[log.action] ?? log.action;

  /// «چا کړې؟» — د ننوتلو کرښه بل څه نه لري.
  bool get isSession => log.action == 'login' || log.action == 'logout';

  static Map<String, String> get _keys => {
    'name': tr('نوم'),
    'title': tr('سرلیک'),
    'status': tr('حالت'),
    'amount': tr('اندازه'),
    'period': tr('موده'),
    'count': tr('شمېر'),
    'bulk': tr('شمېر'),
    'role': tr('رول'),
    'active': tr('فعال'),
    'room': tr('خونه'),
    'date': tr('نېټه'),
    'method': tr('طریقه'),
    'full_name': tr('نوم'),
  };
  static Map<String, String> get _values => {
    'manager': tr('مدیر'),
    'deputy': tr('مرستیال'),
    'reception': tr('ریسیپشن'),
    'parent': tr('والدین'),
    'guardian': tr('والدین'),
    'waived': tr('معاف'),
    'approved': tr('منل شوې'),
    'rejected': tr('رد شوې'),
    'active': tr('فعال'),
    'graduated': tr('فارغ'),
    'transferred': tr('لېږدېدلی'),
    'withdrawn': tr('وتلی'),
    'dropped': tr('وتلی'),
    'suspended': tr('ځنډول شوی'),
    'expelled': tr('اخراج'),
    'admin': tr('مدیر'),
    'principal': tr('سرښوونکی'),
    'teacher': tr('استاد'),
    'accountant': tr('حسابدار'),
    'receptionist': tr('د استقبال مسوول'),
    'librarian': tr('د کتابتون مسوول'),
    'cash': tr('نغدې'),
    'bank': tr('بانک'),
    'true': tr('هو'),
    'false': tr('نه'),
    'violation': tr('سرغړونه'),
    'praise': tr('ستاینه'),
  };

  /// هغه تفصیل چې یو عادي کارن يې لوستلی شي — نه خام JSON.
  String get detail {
    final j = log.changesJson;
    if (j == null) return '';
    try {
      final m = jsonDecode(j);
      if (m is! Map) return '';
      final out = <String>[];
      for (final e in m.entries) {
        final label = _keys[e.key];
        if (label == null || e.value == null || e.value is Map) continue;
        final raw = '${e.value}';
        final text = e.key == 'period'
            ? _period(raw)
            : e.key == 'date'
            ? _date(raw)
            : _values[raw] ?? raw;
        out.add('$label: $text');
      }
      return out.join(tr('، '));
    } on Object {
      return '';
    }
  }

  static String _period(String p) => p.replaceAll('-', '/');
  static String _date(String s) {
    final d = DateTime.tryParse(s);
    return d == null ? s : calendarDate(d);
  }
}

/// **د فعالیت تاریخچه** — یوازې لوستل. هېڅوک يې بدلولی نه شي.
class AuditRepository {
  final AppDatabase db;
  AuditRepository(this.db);

  Future<List<AuditRow>> list({
    int? userId,
    String? entity,
    String? action,
    DateTime? from,
    DateTime? to,
    String query = '',
    bool hideSessions = false,
    int limit = 100,
    int offset = 0,
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT * FROM (
SELECT a.*, COALESCE(u.full_name, a.user_name) AS who, CASE a.entity
  WHEN 'students' THEN (SELECT first_name || COALESCE(' ' || last_name,'') FROM students WHERE id = a.entity_id)
  WHEN 'hostel_stays' THEN (SELECT first_name || COALESCE(' ' || last_name,'') FROM students WHERE id = a.entity_id)
  WHEN 'hifz_profiles' THEN (SELECT first_name || COALESCE(' ' || last_name,'') FROM students WHERE id = a.entity_id)
  WHEN 'teachers' THEN (SELECT full_name FROM teachers WHERE id = a.entity_id)
  WHEN 'staff_members' THEN (SELECT full_name FROM staff_members WHERE id = a.entity_id)
  WHEN 'app_users' THEN (SELECT full_name FROM app_users WHERE id = a.entity_id)
  WHEN 'fee_invoices' THEN (SELECT s.first_name || COALESCE(' ' || s.last_name,'') FROM fee_invoices i JOIN students s ON s.id = i.student_id WHERE i.id = a.entity_id)
  WHEN 'student_logs' THEN (SELECT s.first_name || COALESCE(' ' || s.last_name,'') FROM student_logs i JOIN students s ON s.id = i.student_id WHERE i.id = a.entity_id)
  WHEN 'certificates' THEN (SELECT s.first_name || COALESCE(' ' || s.last_name,'') FROM certificates i JOIN students s ON s.id = i.student_id WHERE i.id = a.entity_id)
  WHEN 'library_books' THEN (SELECT title FROM library_books WHERE id = a.entity_id)
  WHEN 'library_loans' THEN (SELECT b.title FROM library_loans i JOIN library_books b ON b.id = i.book_id WHERE i.id = a.entity_id)
  WHEN 'hostel_rooms' THEN (SELECT name FROM hostel_rooms WHERE id = a.entity_id)
  WHEN 'inventory_items' THEN (SELECT name FROM inventory_items WHERE id = a.entity_id)
  WHEN 'academic_years' THEN (SELECT label FROM academic_years WHERE id = a.entity_id)
  WHEN 'marks' THEN NULL
  ELSE NULL END AS target
FROM audit_logs a LEFT JOIN app_users u ON u.id = a.user_id) x WHERE 1 = 1
  ${userId == null ? '' : 'AND x.user_id = ?'}
  ${entity == null ? '' : 'AND x.entity = ?'}
  ${action == null ? '' : 'AND x.action = ?'}
  ${from == null ? '' : 'AND x.at >= ?'}
  ${to == null ? '' : 'AND x.at < ?'}
  ${hideSessions ? "AND x.action NOT IN ('login','logout')" : ''}
  ${query.trim().isEmpty ? '' : "AND hit(COALESCE(x.target,'') || ' ' || COALESCE(x.who,''), ?)"}
ORDER BY x.at DESC, x.id DESC LIMIT $limit OFFSET $offset
''',
          variables: [
            if (userId != null) Variable<int>(userId),
            if (entity != null) Variable<String>(entity),
            if (action != null) Variable<String>(action),
            if (from != null) Variable<DateTime>(dateOnly(from)),
            if (to != null)
              Variable<DateTime>(DateTime(to.year, to.month, to.day + 1)),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {db.auditLogs},
        )
        .get();
    return [
      for (final r in rows)
        AuditRow(
          log: db.auditLogs.map(r.data),
          who: r.data['who'] as String?,
          target: r.data['target'] as String?,
        ),
    ];
  }

  /// هغه کارنان چې کوم فعالیت يې کړی.
  Future<List<({int id, String name})>> users() async {
    final rows = await db
        .customSelect(
          'SELECT DISTINCT u.id AS id, u.full_name AS name FROM audit_logs a '
          'JOIN app_users u ON u.id = a.user_id ORDER BY u.full_name',
          readsFrom: {db.auditLogs, db.appUsers},
        )
        .get();
    return [
      for (final r in rows)
        (id: r.read<int>('id'), name: r.read<String>('name')),
    ];
  }

  Future<List<String>> entities() async {
    final rows = await db
        .customSelect(
          'SELECT DISTINCT entity AS e FROM audit_logs',
          readsFrom: {db.auditLogs},
        )
        .get();
    return [for (final r in rows) r.read<String>('e')];
  }
}
