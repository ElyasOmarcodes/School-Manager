import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';

/// د پوښتنې ډول.
enum QuestionType {
  short('short', 'لنډ ځواب', 'یوه یا دوه کرښې ځواب'),
  essay('essay', 'تشریحي', 'اوږد لیکلی ځواب — څو کرښې ځای'),
  choice('choice', 'څلور ځوابیز', 'یو سم ځواب له څلورو'),
  truefalse('truefalse', 'سم / غلط', 'جمله سمه ده که غلطه'),
  blank('blank', 'تش ځای ډکول', 'په جمله کې تش ځای — «____»'),
  translate('translate', 'ژباړه / اعراب', 'یو عربي متن د ژباړې یا اعراب لپاره');

  final String key;
  final String label;
  final String hint;
  const QuestionType(this.key, this.label, this.hint);
  static QuestionType of(String? k) =>
      values.where((v) => v.key == k).firstOrNull ?? QuestionType.short;
}

class PaperQuestion {
  final QuestionType type;
  final String text;
  final int marks;

  /// د څلور ځوابیزې پوښتنې ځوابونه.
  final List<String> options;

  /// د ځواب لپاره څو تشې کرښې پر پاڼه پرېښودل کېږي.
  final int lines;

  const PaperQuestion({
    this.type = QuestionType.short,
    this.text = '',
    this.marks = 10,
    this.options = const [],
    this.lines = 2,
  });

  PaperQuestion copyWith({
    QuestionType? type,
    String? text,
    int? marks,
    List<String>? options,
    int? lines,
  }) => PaperQuestion(
    type: type ?? this.type,
    text: text ?? this.text,
    marks: marks ?? this.marks,
    options: options ?? this.options,
    lines: lines ?? this.lines,
  );

  Map<String, Object?> toJson() => {
    't': type.key,
    'q': text,
    'm': marks,
    if (options.isNotEmpty) 'o': options,
    'l': lines,
  };

  static PaperQuestion fromJson(Map<String, Object?> j) => PaperQuestion(
    type: QuestionType.of(j['t'] as String?),
    text: j['q'] as String? ?? '',
    marks: (j['m'] as num?)?.toInt() ?? 0,
    options: [for (final o in (j['o'] as List? ?? const [])) '$o'],
    lines: (j['l'] as num?)?.toInt() ?? 2,
  );

  static List<PaperQuestion> decode(String json) {
    try {
      return [
        for (final q in jsonDecode(json) as List)
          fromJson(q as Map<String, Object?>),
      ];
    } on Object {
      // خراب JSON یوه تشه پاڼه ده، نه یوه ماته پرده.
      return const [];
    }
  }

  static String encode(List<PaperQuestion> qs) =>
      jsonEncode([for (final q in qs) q.toJson()]);
}

class PaperRow {
  final QuestionPaper paper;
  final String? gradeName;
  final String? subjectName;
  final String? examName;
  const PaperRow({
    required this.paper,
    this.gradeName,
    this.subjectName,
    this.examName,
  });
  List<PaperQuestion> get questions => PaperQuestion.decode(paper.questionsJson);
  int get total => questions.fold(0, (a, q) => a + q.marks);

  /// د پوښتنو نمرې د پاڼې له بشپړې نمرې سره برابرې دي؟
  bool get balanced => total == paper.fullMark;
}

class PaperRepository {
  final AppDatabase db;
  PaperRepository(this.db);

  Future<List<PaperRow>> list({
    int? gradeId,
    int? examId,
    String query = '',
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT p.*, g.name AS gname, COALESCE(NULLIF(sub.book,''), sub.name) AS sname,
       x.name AS xname
FROM question_papers p
LEFT JOIN grades g ON g.id = p.grade_id
LEFT JOIN subjects sub ON sub.id = p.subject_id
LEFT JOIN exams x ON x.id = p.exam_id
WHERE p.deleted_at IS NULL
  ${gradeId == null ? '' : 'AND p.grade_id = ?'}
  ${examId == null ? '' : 'AND p.exam_id = ?'}
  ${query.trim().isEmpty ? '' : "AND (p.title || ' ' || COALESCE(sub.name,'') || ' ' || COALESCE(sub.book,'')) LIKE ?"}
ORDER BY p.updated_at DESC, p.id DESC
''',
          variables: [
            if (gradeId != null) Variable<int>(gradeId),
            if (examId != null) Variable<int>(examId),
            if (query.trim().isNotEmpty) Variable<String>(likeOf(query)),
          ],
          readsFrom: {
            db.questionPapers,
            db.grades,
            db.subjects,
            db.exams,
          },
        )
        .get();
    return [
      for (final r in rows)
        PaperRow(
          paper: db.questionPapers.map(r.data),
          gradeName: r.data['gname'] as String?,
          subjectName: r.data['sname'] as String?,
          examName: r.data['xname'] as String?,
        ),
    ];
  }

  Future<int> save({
    int? id,
    required String title,
    int? examId,
    int? gradeId,
    int? subjectId,
    int minutes = 60,
    int fullMark = 100,
    String? instructions,
    required List<PaperQuestion> questions,
    String status = 'draft',
    required Actor by,
  }) async {
    final row = QuestionPapersCompanion(
      title: Value(title.trim().isEmpty ? 'بې‌نومه پاڼه' : title.trim()),
      examId: Value(examId),
      gradeId: Value(gradeId),
      subjectId: Value(subjectId),
      minutes: Value(minutes),
      fullMark: Value(fullMark),
      instructions: Value(
        (instructions ?? '').trim().isEmpty ? null : instructions!.trim(),
      ),
      questionsJson: Value(PaperQuestion.encode(questions)),
      status: Value(status),
      updatedAt: Value(appNow()),
    );
    if (id != null) {
      await (db.update(
        db.questionPapers,
      )..where((p) => p.id.equals(id))).write(row);
      return id;
    }
    final newId = await db
        .into(db.questionPapers)
        .insert(
          row.copyWith(createdByUserId: Value(by.id == 0 ? null : by.id)),
        );
    await logAudit(
      db,
      action: 'create',
      entity: 'question_papers',
      entityId: newId,
      by: by,
      changes: {'title': title},
    );
    return newId;
  }

  /// د تېر کال پاڼه د نوې د پیل په توګه.
  Future<int> duplicate(int id, {required Actor by}) async {
    final p = await (db.select(
      db.questionPapers,
    )..where((x) => x.id.equals(id))).getSingle();
    return save(
      title: '${p.title} (کاپي)',
      gradeId: p.gradeId,
      subjectId: p.subjectId,
      minutes: p.minutes,
      fullMark: p.fullMark,
      instructions: p.instructions,
      questions: PaperQuestion.decode(p.questionsJson),
      by: by,
    );
  }

  Future<void> remove(int id, {required Actor by}) async {
    await (db.update(db.questionPapers)..where((p) => p.id.equals(id))).write(
      QuestionPapersCompanion(deletedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'question_papers',
      entityId: id,
      by: by,
    );
  }
}
