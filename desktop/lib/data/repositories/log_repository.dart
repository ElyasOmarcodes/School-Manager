import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

/// د یادښت ډول.
enum LogKind {
  praise('praise', 'ستاینه'),
  violation('violation', 'سرغړونه'),
  medical('medical', 'طبي'),
  academic('academic', 'درسي'),
  note('note', 'عام یادښت');

  final String key;
  final String _label;
  String get label => tr(_label);
  const LogKind(this.key, this._label);
  static LogKind of(String k) =>
      values.where((v) => v.key == k).firstOrNull ?? LogKind.note;
}

/// **د هر ډول تیارې کټګورۍ** — چې کارکوونکی ټایپ ته اړ نه وي.
Map<LogKind, List<String>> get logCategories => {
  LogKind.praise: [
    tr('ښه اخلاق'),
    tr('منظمه حاضري'),
    tr('په درس کې ممتاز'),
    tr('له نورو سره مرسته'),
    tr('د ښوونځي خدمت'),
    tr('سیالي ګټل'),
  ],
  LogKind.violation: [
    tr('بې‌ځایه غیرحاضري'),
    tr('ناوخته راتګ'),
    tr('د کار نه راوړل'),
    tr('جنګ جګړه'),
    tr('سپکې خبرې'),
    tr('د جامو نه رعایت'),
    tr('د مبایل کارول'),
    tr('د وسایلو خرابول'),
  ],
  LogKind.medical: [
    tr('ناروغي'),
    tr('حساسیت'),
    tr('ټپ'),
    tr('دوا اخلي'),
    tr('د سترګو ستونزه'),
  ],
  LogKind.academic: [
    tr('په درس کې کمزوری'),
    tr('مرستې ته اړتیا'),
    tr('ښه پرمختګ'),
  ],
  LogKind.note: [tr('د والدینو سره خبره'), tr('کورنی حالت'), tr('نور')],
};

String logLevelLabel(int level) => switch (level) {
  3 => tr('جدي'),
  2 => tr('منځنۍ'),
  _ => tr('وړه'),
};

class LogRow {
  final StudentLog log;
  final String studentName;
  final String? className;
  final String? photoPath;
  const LogRow({
    required this.log,
    required this.studentName,
    this.className,
    this.photoPath,
  });

  LogKind get kind => LogKind.of(log.kind);

  /// یوه جدي یا منځنۍ سرغړونه چې لا نه ده تعقیب شوې.
  bool get isOpen =>
      kind == LogKind.violation && log.level >= 2 && log.resolvedAt == null;
}

class LogRepository {
  final AppDatabase db;
  LogRepository(this.db);

  Future<List<LogRow>> list({
    LogKind? kind,
    int? studentId,
    int? sectionId,
    String query = '',
    bool onlyOpen = false,
    DateTime? from,
    DateTime? to,
    int limit = 200,
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT l.*, s.first_name || COALESCE(' ' || s.last_name, '') AS name,
       s.photo_path AS photo, $sectionLabelSql AS label
FROM student_logs l
JOIN students s ON s.id = l.student_id
LEFT JOIN enrollments e ON e.student_id = s.id AND e.is_active = 1
LEFT JOIN sections sec ON sec.id = e.section_id
LEFT JOIN grades g ON g.id = sec.grade_id
WHERE l.deleted_at IS NULL
  ${kind == null ? '' : 'AND l.kind = ?'}
  ${studentId == null ? '' : 'AND l.student_id = ?'}
  ${sectionId == null ? '' : 'AND sec.id = ?'}
  ${from == null ? '' : 'AND l.date >= ?'}
  ${to == null ? '' : 'AND l.date <= ?'}
  ${onlyOpen ? "AND l.kind = 'violation' AND l.level >= 2 AND l.resolved_at IS NULL" : ''}
  ${query.trim().isEmpty ? '' : "AND hit(s.first_name || ' ' || COALESCE(s.last_name,'') || ' ' || l.detail || ' ' || COALESCE(l.category,''), ?)"}
ORDER BY l.date DESC, l.id DESC LIMIT $limit
''',
          variables: [
            if (kind != null) Variable<String>(kind.key),
            if (studentId != null) Variable<int>(studentId),
            if (sectionId != null) Variable<int>(sectionId),
            if (from != null) Variable<DateTime>(dateOnly(from)),
            if (to != null) Variable<DateTime>(dateOnly(to)),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {
            db.studentLogs,
            db.students,
            db.enrollments,
            db.sections,
            db.grades,
          },
        )
        .get();
    return [
      for (final r in rows)
        LogRow(
          log: db.studentLogs.map(r.data),
          studentName: r.read<String>('name'),
          className: r.data['label'] as String?,
          photoPath: r.data['photo'] as String?,
        ),
    ];
  }

  Future<int> add({
    required int studentId,
    required LogKind kind,
    required String detail,
    String? category,
    int level = 1,
    String? action,
    DateTime? date,
    required Actor by,
  }) async {
    final id = await db
        .into(db.studentLogs)
        .insert(
          StudentLogsCompanion.insert(
            studentId: studentId,
            date: dateOnly(date ?? appNow()),
            kind: kind.key,
            category: Value(_blank(category)),
            level: Value(kind == LogKind.violation ? level.clamp(1, 3) : 1),
            detail: detail.trim(),
            action: Value(_blank(action)),
            createdByUserId: Value(by.id == 0 ? null : by.id),
            createdByName: Value(by.name),
          ),
        );
    await logAudit(
      db,
      action: 'create',
      entity: 'student_logs',
      entityId: id,
      by: by,
      changes: {'kind': kind.key, 'student': studentId},
    );
    return id;
  }

  Future<void> update({
    required int id,
    required LogKind kind,
    required String detail,
    String? category,
    int level = 1,
    String? action,
    DateTime? date,
    required Actor by,
  }) async {
    await (db.update(db.studentLogs)..where((l) => l.id.equals(id))).write(
      StudentLogsCompanion(
        kind: Value(kind.key),
        category: Value(_blank(category)),
        level: Value(kind == LogKind.violation ? level.clamp(1, 3) : 1),
        detail: Value(detail.trim()),
        action: Value(_blank(action)),
        date: date == null ? const Value.absent() : Value(dateOnly(date)),
      ),
    );
    await logAudit(
      db,
      action: 'update',
      entity: 'student_logs',
      entityId: id,
      by: by,
    );
  }

  /// تعقیب شوه — له کارونو لرې کېږي. `false` يې بېرته پرانیزي.
  Future<void> setResolved(int id, bool resolved) =>
      (db.update(db.studentLogs)..where((l) => l.id.equals(id))).write(
        StudentLogsCompanion(resolvedAt: Value(resolved ? appNow() : null)),
      );

  Future<void> remove(int id, {required Actor by}) async {
    await (db.update(db.studentLogs)..where((l) => l.id.equals(id))).write(
      StudentLogsCompanion(deletedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'student_logs',
      entityId: id,
      by: by,
    );
  }

  /// د هر ډول شمېر — د سرلیک کارتونو لپاره.
  Future<Map<LogKind, int>> counts({DateTime? from, int? studentId}) async {
    final rows = await db
        .customSelect(
          'SELECT kind, COUNT(*) AS c FROM student_logs '
          'WHERE deleted_at IS NULL '
          '${from == null ? '' : 'AND date >= ? '}'
          '${studentId == null ? '' : 'AND student_id = ? '}'
          'GROUP BY kind',
          variables: [
            if (from != null) Variable<DateTime>(dateOnly(from)),
            if (studentId != null) Variable<int>(studentId),
          ],
          readsFrom: {db.studentLogs},
        )
        .get();
    return {
      for (final r in rows)
        LogKind.of(r.read<String>('kind')): r.read<int>('c'),
    };
  }

  Future<int> openCount() async {
    final row = await db
        .customSelect(
          "SELECT COUNT(*) AS c FROM student_logs l "
          "JOIN students s ON s.id = l.student_id AND s.deleted_at IS NULL "
          "WHERE l.deleted_at IS NULL AND l.kind = 'violation' "
          "AND l.level >= 2 AND l.resolved_at IS NULL",
          readsFrom: {db.studentLogs, db.students},
        )
        .getSingle();
    return row.read<int>('c');
  }

  static String? _blank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();
}
