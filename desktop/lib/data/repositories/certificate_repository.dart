import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

/// د اسنادو ډولونه.
enum CertificateKind {
  enrolment(
    'enrolment',
    'د زده‌کړې تصدیق‌پاڼه',
    'ښیي چې شاګرد اوس په دې اداره کې زده‌کړه کوي — د دفترونو لپاره.',
  ),
  transfer(
    'transfer',
    'د تبدیلۍ سند (سه‌پارچه)',
    'کله چې شاګرد بل ښوونځي یا مدرسې ته ځي.',
  ),
  completion('completion', 'د فراغت سند', 'شاګرد خپل نصاب بشپړ کړی دی.'),
  character('character', 'د ښه سلوک سند', 'د شاګرد د اخلاقو او نظم په اړه.'),
  hifz('hifz', 'د حفظ سند', 'د قرآن کریم د حفظ د بشپړېدو یا یوې برخې سند.');

  final String key;
  final String _label;
  String get label => tr(_label);
  final String _hint;
  String get hint => tr(_hint);
  const CertificateKind(this.key, this._label, this._hint);

  static CertificateKind of(String k) =>
      values.where((v) => v.key == k).firstOrNull ?? CertificateKind.enrolment;
}

class CertificateRow {
  final Certificate cert;
  final String studentName;
  final String fatherName;
  final String? photoPath;
  const CertificateRow({
    required this.cert,
    required this.studentName,
    required this.fatherName,
    this.photoPath,
  });
  CertificateKind get kind => CertificateKind.of(cert.kind);
  bool get isVoid => cert.voidedAt != null;
}

/// هغه څه چې د سند متن يې غواړي — یو ځل له ډیټابیسه لوستل کېږي.
class CertificateFacts {
  final Student student;
  final String? className;
  final String? yearLabel;
  final int hifzParas;
  final double? lastPercent;
  final int violations;
  const CertificateFacts({
    required this.student,
    this.className,
    this.yearLabel,
    this.hifzParas = 0,
    this.lastPercent,
    this.violations = 0,
  });

  String get fullName => [
    student.firstName,
    if ((student.lastName ?? '').isNotEmpty) student.lastName!,
  ].join(' ');
}

/// **اسناد — د ادارې رسمي لیکونه، له دفتر سره.**
class CertificateRepository {
  final AppDatabase db;
  CertificateRepository(this.db);

  Future<CertificateFacts?> facts(int studentId) async {
    final student = await (db.select(
      db.students,
    )..where((s) => s.id.equals(studentId))).getSingleOrNull();
    if (student == null) return null;
    final row = await db
        .customSelect(
          '''
SELECT $sectionLabelSql AS label, y.label AS year
FROM enrollments e
JOIN sections sec ON sec.id = e.section_id
JOIN grades g ON g.id = sec.grade_id
JOIN academic_years y ON y.id = e.academic_year_id
WHERE e.student_id = ? ORDER BY e.is_active DESC, e.id DESC LIMIT 1
''',
          variables: [Variable<int>(studentId)],
          readsFrom: {db.enrollments, db.sections, db.grades, db.academicYears},
        )
        .getSingleOrNull();
    final extra = await db
        .customSelect(
          '''
SELECT (SELECT done_paras FROM hifz_profiles WHERE student_id = ?) AS paras,
  (SELECT COUNT(*) FROM student_logs WHERE student_id = ?
     AND kind = 'violation' AND level >= 2 AND deleted_at IS NULL) AS vio,
  (SELECT SUM(COALESCE(m.obtained,0)) * 100.0 / NULLIF(SUM(es.full_mark),0)
     FROM marks m JOIN exam_subjects es ON es.id = m.exam_subject_id
     WHERE m.student_id = ? AND es.exam_id = (
       SELECT es2.exam_id FROM marks m2
       JOIN exam_subjects es2 ON es2.id = m2.exam_subject_id
       JOIN exams x ON x.id = es2.exam_id AND x.deleted_at IS NULL
       WHERE m2.student_id = ? ORDER BY x.starts_on DESC LIMIT 1)) AS pct
''',
          variables: [for (var i = 0; i < 4; i++) Variable<int>(studentId)],
          readsFrom: {
            db.hifzProfiles,
            db.studentLogs,
            db.marks,
            db.examSubjects,
            db.exams,
          },
        )
        .getSingle();
    final paras = (extra.data['paras'] as String? ?? '')
        .split(',')
        .where((x) => x.trim().isNotEmpty)
        .length;
    return CertificateFacts(
      student: student,
      className: row?.data['label'] as String?,
      yearLabel: row?.data['year'] as String?,
      hifzParas: paras,
      lastPercent: (extra.data['pct'] as num?)?.toDouble(),
      violations: extra.read<int>('vio'),
    );
  }

  /// **د سند تیار متن** — کارن يې سمولی شي، خو هېڅکله له صفره نه پیلوي.
  static String draftBody(
    CertificateKind kind,
    CertificateFacts f, {
    required String schoolName,
  }) {
    const e = Numerals.toEastern;
    // د ادارې نوم اکثره پخپله «د …» دی — «د د دارالعلوم» ونه لیکو.
    final school = ownerForm(schoolName);
    final s = f.student;
    final who = s.gender == 'female' ? tr('اغلې') : tr('ښاغلی');
    final son = s.gender == 'female' ? tr('لور') : tr('زوی');
    final cls = f.className ?? '—';
    final admitted = e(calendarDate(s.admittedOn));
    final head = tr('{0} {1} د {2} {3}، د داخلې نمبر {4}، ', [
      who,
      f.fullName,
      s.fatherName,
      son,
      appLocale.serial(s.admissionNo),
    ]);
    return switch (kind) {
      CertificateKind.enrolment => tr(
        '{0}{1} په {2} کې په {3} درسي کال کې رسماً زده‌کړه کوي. نوموړی له {4} نېټې راهیسې زموږ د ادارې شاګرد دی.\n\nدا تصدیق‌پاڼه د نوموړي په غوښتنه ورکړل شوه.',
        [head, school, cls, e(f.yearLabel ?? ''), admitted],
      ),
      CertificateKind.transfer => tr(
        '{0}له {1} نېټې تر نن پورې {2} شاګرد و، او وروستۍ زده‌کړه يې په {3} کې وه.{4}\n\nنوموړی د خپلې خوښې سره بلې ادارې ته ځي، او زموږ ادارې ته هېڅ پور نه لري. هیله ده چې په نوې اداره کې ورسره لازمه مرسته وشي.',
        [
          head,
          admitted,
          school,
          cls,
          f.lastPercent == null
              ? ''
              : tr(' د وروستۍ ازموینې پایله يې {0}٪ ده.', [
                  e(f.lastPercent!.toStringAsFixed(0)),
                ]),
        ],
      ),
      CertificateKind.completion => tr(
        '{0}{1} د {2} نصاب په بریالیتوب سره بشپړ کړ او په {3} درسي کال کې فارغ شو.\n\nاداره ورته په راتلونکي ژوند کې د لا زیاتو بریاوو هیله کوي.',
        [head, school, cls, e(f.yearLabel ?? '')],
      ),
      CertificateKind.character => tr(
        '{0}د زده‌کړې په موده کې د {1} خاوند و، او د ادارې اصول يې مراعات کړي دي.\n\nاداره د نوموړي ښه سلوک تصدیقوي.',
        [
          head,
          f.violations == 0 ? tr('ښه اخلاقو، ادب او نظم') : tr('مناسب سلوک'),
        ],
      ),
      CertificateKind.hifz => tr(
        '{0}د الله ﷻ په فضل {1} د حفظ په برخه کې د قرآن کریم {2} په بریالیتوب سره یاد کړي دي.\n\nالله تعالی دې د قرآن کریم د خادمانو له ډلې يې وګرځوي.',
        [
          head,
          school,
          f.hifzParas >= 30
              ? tr('بشپړ حفظ (دېرش پارې)')
              : tr('{0} پارې', [e('${f.hifzParas}')]),
        ],
      ),
    };
  }

  /// «C-1405-0012» — کال د ټاکل شوي کلیز دی.
  Future<String> _nextSerial(DateTime at) async {
    final year = calendarDate(at).split(RegExp('[-/]')).first;
    final prefix = 'C-$year-';
    final row = await db
        .customSelect(
          'SELECT MAX(CAST(SUBSTR(serial_no, ?) AS INTEGER)) AS m '
          'FROM certificates WHERE serial_no LIKE ?',
          variables: [
            Variable<int>(prefix.length + 1),
            Variable<String>('$prefix%'),
          ],
          readsFrom: {db.certificates},
        )
        .getSingle();
    final next = (row.data['m'] as int? ?? 0) + 1;
    return '$prefix${next.toString().padLeft(4, '0')}';
  }

  Future<Certificate> issue({
    required int studentId,
    required CertificateKind kind,
    required String body,
    String? title,
    String? recipient,
    DateTime? at,
    required Actor by,
  }) => db.transaction(() async {
    final day = dateOnly(at ?? appNow());
    final id = await db
        .into(db.certificates)
        .insert(
          CertificatesCompanion.insert(
            studentId: studentId,
            kind: kind.key,
            serialNo: await _nextSerial(day),
            title: title ?? kind.label,
            body: body.trim(),
            recipient: Value(
              (recipient ?? '').trim().isEmpty ? null : recipient!.trim(),
            ),
            issuedOn: day,
            issuedByUserId: Value(by.id == 0 ? null : by.id),
            issuedByName: Value(by.name),
          ),
        );
    await logAudit(
      db,
      action: 'create',
      entity: 'certificates',
      entityId: id,
      by: by,
      changes: {'kind': kind.key, 'student': studentId},
    );
    return (db.select(
      db.certificates,
    )..where((c) => c.id.equals(id))).getSingle();
  });

  Future<void> voidCertificate(int id, {required Actor by}) async {
    await (db.update(db.certificates)..where((c) => c.id.equals(id))).write(
      CertificatesCompanion(voidedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'certificates',
      entityId: id,
      by: by,
    );
  }

  Future<List<CertificateRow>> list({
    CertificateKind? kind,
    int? studentId,
    String query = '',
    int limit = 300,
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT c.*, s.first_name || COALESCE(' ' || s.last_name,'') AS name,
       s.father_name AS father, s.photo_path AS photo
FROM certificates c JOIN students s ON s.id = c.student_id
WHERE 1 = 1
  ${kind == null ? '' : 'AND c.kind = ?'}
  ${studentId == null ? '' : 'AND c.student_id = ?'}
  ${query.trim().isEmpty ? '' : "AND hit(s.first_name || ' ' || COALESCE(s.last_name,'') || ' ' || s.father_name || ' ' || c.serial_no, ?)"}
ORDER BY c.id DESC LIMIT $limit
''',
          variables: [
            if (kind != null) Variable<String>(kind.key),
            if (studentId != null) Variable<int>(studentId),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {db.certificates, db.students},
        )
        .get();
    return [
      for (final r in rows)
        CertificateRow(
          cert: db.certificates.map(r.data),
          studentName: r.read<String>('name'),
          fatherName: r.read<String>('father'),
          photoPath: r.data['photo'] as String?,
        ),
    ];
  }
}
