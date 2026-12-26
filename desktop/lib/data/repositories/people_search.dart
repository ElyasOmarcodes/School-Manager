import 'package:drift/drift.dart';

import '../../core/utils/numerals.dart';
import '../db/database.dart';
import 'actor.dart';

/// یو کس د لټون په پایله کې.
class PersonHit {
  /// `student` | `teacher` | `staff`
  final String kind;
  final int id;
  final String name;

  /// «ولد محمود · لسم — الف» یا «استاد · ریاضي».
  final String detail;
  final String code;
  final String? photoPath;

  const PersonHit({
    required this.kind,
    required this.id,
    required this.name,
    required this.detail,
    required this.code,
    this.photoPath,
  });
}

/// **یو لټون د ټولو خلکو لپاره** — نوم، د پلار نوم، نمبر، یا تلیفون.
///
/// د Ctrl+K لټون، د کتابتون امانت، د حفظ داخله، او د یادښت لیکل ټول
/// همدا کاروي — نو یو شاګرد په هر ځای کې په همغه لار موندل کېږي.
class PeopleSearch {
  final AppDatabase db;
  const PeopleSearch(this.db);

  Future<List<PersonHit>> find(
    String query, {
    Set<String> kinds = const {'student', 'teacher', 'staff'},
    int limit = 12,
    bool activeOnly = true,
  }) async {
    final q = Numerals.toLatin(query.trim());
    final like = likeOf(q);
    final out = <PersonHit>[];

    if (kinds.contains('student')) {
      final rows = await db
          .customSelect(
            '''
SELECT s.id, s.first_name || COALESCE(' ' || s.last_name, '') AS name,
       s.father_name AS father, s.admission_no AS code, s.photo_path AS photo,
       $sectionLabelSql AS label
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.id AND e.is_active = 1
LEFT JOIN sections sec ON sec.id = e.section_id
LEFT JOIN grades g ON g.id = sec.grade_id
WHERE s.deleted_at IS NULL ${activeOnly ? "AND s.status = 'active'" : ''}
  AND (s.first_name || ' ' || COALESCE(s.last_name, '') || ' ' ||
       s.father_name || ' ' || s.admission_no || ' ' ||
       COALESCE(s.phone, '')) LIKE ?
ORDER BY (CASE WHEN s.first_name LIKE ? THEN 0 ELSE 1 END), s.first_name
LIMIT $limit
''',
            variables: [
              Variable<String>(like),
              Variable<String>('${q.replaceAll('%', '')}%'),
            ],
            readsFrom: {db.students, db.enrollments, db.sections, db.grades},
          )
          .get();
      out.addAll([
        for (final r in rows)
          PersonHit(
            kind: 'student',
            id: r.read<int>('id'),
            name: r.read<String>('name'),
            detail: [
              'ولد ${r.read<String>('father')}',
              if (r.data['label'] != null) r.read<String>('label'),
            ].join(' · '),
            code: r.read<String>('code'),
            photoPath: r.data['photo'] as String?,
          ),
      ]);
    }

    for (final (kind, table, col, label) in const [
      ('teacher', 'teachers', 'specialization', 'استاد'),
      ('staff', 'staff_members', 'job_title', 'کارمند'),
    ]) {
      if (!kinds.contains(kind)) continue;
      final rows = await db
          .customSelect(
            '''
SELECT id, full_name AS name, employee_no AS code, $col AS job,
       photo_path AS photo
FROM $table
WHERE deleted_at IS NULL ${activeOnly ? "AND status = 'active'" : ''}
  AND (full_name || ' ' || employee_no || ' ' || COALESCE(phone, '') || ' ' ||
       COALESCE($col, '')) LIKE ?
ORDER BY full_name LIMIT $limit
''',
            variables: [Variable<String>(like)],
            readsFrom: {db.teachers, db.staffMembers},
          )
          .get();
      out.addAll([
        for (final r in rows)
          PersonHit(
            kind: kind,
            id: r.read<int>('id'),
            name: r.read<String>('name'),
            detail: [
              label,
              if ((r.data['job'] as String? ?? '').isNotEmpty)
                r.read<String>('job'),
            ].join(' · '),
            code: r.read<String>('code'),
            photoPath: r.data['photo'] as String?,
          ),
      ]);
    }
    return out;
  }
}
