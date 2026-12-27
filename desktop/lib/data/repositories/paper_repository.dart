import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import '../../core/l10n/tr.dart';

/// **د پوښتنې څلور ډولونه.** کارن لومړی ډول ټاکي، بیا یوازې د هماغه
/// ډول انتخابونه ویني.
enum QuestionType {
  essay('essay', 'تشریحي', 'شاګرد يې په خپلو کلمو کې ځواب لیکي'),
  choice('choice', 'څلور ځوابه', 'څو ځوابونه، یو يې سم دی'),
  blank('blank', 'خانه خالي', 'په جمله کې یوه کلمه ورکه ده'),
  truefalse('truefalse', 'صحیح / غلط', 'جمله سمه ده که غلطه؟');

  final String key;
  final String _label;
  String get label => tr(_label);
  final String _hint;
  String get hint => tr(_hint);
  const QuestionType(this.key, this._label, this._hint);

  /// زاړه ډولونه (`short`، `translate`) هم لیکل شوی ځواب غواړي ←
  /// تشریحي؛ کرښې يې ورسره پاتې کېږي.
  static QuestionType of(String? k) =>
      values.where((v) => v.key == k).firstOrNull ?? QuestionType.essay;
}

/// د صحیح/غلط پوښتنې د نښې ځای.
enum MarkStyle {
  bracket('bracket', 'قوس'),
  box('box', 'خانه'),
  tick('tick', 'صحیح ☐  غلط ☐');

  final String key;
  final String _label;
  String get label => tr(_label);
  const MarkStyle(this.key, this._label);

  static MarkStyle of(Object? k) =>
      values.where((v) => v.key == k).firstOrNull ?? MarkStyle.tick;
}

class PaperQuestion {
  final QuestionType type;
  final String text;
  final int marks;

  /// د څلور ځوابه پوښتنې ځوابونه.
  final List<String> options;

  /// **تشریحي:** څو کرښې پر همدې پاڼه. `0` = ځواب په ځوابیه ورقه کې.
  final int lines;

  /// **صحیح/غلط:** قوس، خانه، که دوه خانې.
  final MarkStyle style;

  /// **څلور ځوابه:** په یوه کرښه کې څو ځوابونه؛ `0` = پخپله.
  final int columns;

  /// سم ځواب — یوازې د استاد د کیلي لپاره. څلور ځوابه: د ځواب شمېره
  /// (له ۰)؛ صحیح/غلط: ۱ = صحیح، ۰ = غلط.
  final int? answer;

  /// **خانه خالي:** کومې کلمې (د جملې په ترتیب، له ۰) پټې دي.
  final List<int> blanks;

  /// د خالي ځای اوږدوالی، په تورو؛ `0` = د کلمې په اندازه.
  final int gap;

  const PaperQuestion({
    this.type = QuestionType.essay,
    this.text = '',
    this.marks = 10,
    this.options = const [],
    this.lines = 0,
    this.style = MarkStyle.bracket,
    this.columns = 0,
    this.answer,
    this.blanks = const [],
    this.gap = 0,
  });

  static final _word = RegExp(r'\S+');
  static final _gap = RegExp(r'_{2,}|…{2,}|\.{4,}');

  /// د جملې کلمې، په ترتیب.
  List<String> get words => [for (final m in _word.allMatches(text)) m[0]!];

  /// **هغه متن چې پر پاڼه چاپېږي** — پټې کلمې په کرښه بدلې:
  /// «الحمد ________ رب العالمین». د کلمې شاوخوا نښې (، . «») پاتې وي.
  String get printed {
    if (type != QuestionType.blank || blanks.isEmpty) return text;
    var i = -1;
    return text.replaceAllMapped(_word, (m) {
      i++;
      final w = m[0]!;
      if (!blanks.contains(i) || _gap.hasMatch(w)) return w;
      final core = coreOf(w);
      if (core.isEmpty) return w;
      final n = gap > 0 ? gap : (core.length * 2).clamp(8, 26);
      return w.replaceFirst(core, '_' * n);
    });
  }

  /// کلمه پرته له شاوخوا نښو: «لله،» ← «لله».
  static String coreOf(String w) => w
      .replaceAll(RegExp(r'^[«»"“”(\[،,.؛;:!؟?۔]+'), '')
      .replaceAll(RegExp(r'[«»"“”)\],،.؛;:!؟?۔]+$'), '');

  /// په جمله کې خالي ځای شته — ټاکل شوې کلمه، یا په لاس لیکل شوی «____».
  bool get hasGap => blanks.isNotEmpty || _gap.hasMatch(text);

  /// کارن جمله سمه کړه — پټې کلمې پر خپل ځای پاتې کېږي، که څه هم مخکې
  /// یا وروسته نوې کلمه زیاته شوې وي.
  static List<int> moveBlanks(String from, String to, List<int> blanks) {
    if (blanks.isEmpty || from == to) return blanks;
    final a = [for (final m in _word.allMatches(from)) m[0]!];
    final b = [for (final m in _word.allMatches(to)) m[0]!];
    var head = 0;
    while (head < a.length && head < b.length && a[head] == b[head]) {
      head++;
    }
    var tail = 0;
    while (tail < a.length - head &&
        tail < b.length - head &&
        a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
      tail++;
    }
    return [
      for (final i in blanks)
        if (i < head)
          i
        else if (i >= a.length - tail)
          i + b.length - a.length
        // د همدې کلمې یو توری سم شو — لا هم پټه ده.
        else if (a.length == b.length)
          i,
    ];
  }

  /// د کیلي ځواب — تش که استاد نه وي ټاکلی.
  String get answerText => switch (type) {
    QuestionType.essay => '',
    QuestionType.choice =>
      answer != null && answer! < options.length ? options[answer!] : '',
    QuestionType.truefalse =>
      answer == null
          ? ''
          : answer == 1
          ? tr('صحیح')
          : tr('غلط'),
    QuestionType.blank => [
      for (final (i, w) in words.indexed)
        if (blanks.contains(i)) coreOf(w),
    ].join(tr('، ')),
  };

  /// څه پاتې دي؟ `null` = پوښتنه د چاپ وړ ده.
  String? get problem {
    if (text.trim().isEmpty) return tr('متن يې لا نه دی لیکل شوی');
    if (type == QuestionType.choice &&
        options.where((o) => o.trim().isNotEmpty).length < 2) {
      return tr('لږ تر لږه دوه ځوابونه ولیکئ');
    }
    if (type == QuestionType.blank && !hasGap) {
      return tr('هغه کلمه وټاکئ چې باید خالي وي');
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    't': type.key,
    'q': text,
    'm': marks,
    if (options.isNotEmpty) 'o': options,
    if (type == QuestionType.essay) 'l': lines,
    if (type == QuestionType.truefalse) 's': style.key,
    if (columns > 0) 'c': columns,
    'a': ?answer,
    if (blanks.isNotEmpty) 'b': blanks,
    if (gap > 0) 'g': gap,
  };

  static PaperQuestion fromJson(Map<String, Object?> j) => PaperQuestion(
    type: QuestionType.of(j['t'] as String?),
    text: j['q'] as String? ?? '',
    marks: (j['m'] as num?)?.toInt() ?? 0,
    options: [for (final o in (j['o'] as List? ?? const [])) '$o'],
    lines: (j['l'] as num?)?.toInt() ?? 0,
    // زړې پاڼې دوه خانې چاپولې («سم ☐ غلط ☐») — هماغسې پاتې کېږي.
    style: MarkStyle.of(j['s']),
    columns: (j['c'] as num?)?.toInt() ?? 0,
    answer: (j['a'] as num?)?.toInt(),
    blanks: [for (final b in (j['b'] as List? ?? const [])) (b as num).toInt()],
    gap: (j['g'] as num?)?.toInt() ?? 0,
  );

  static List<PaperQuestion> decode(String json) =>
      PaperDoc.parse(json).questions;
}

/// د پاڼې د چاپ بڼه — د پوښتنو سره یوځای ساتل کېږي.
class PaperOptions {
  /// ورته پوښتنې تر یوه سرلیک لاندې: «لومړۍ برخه — صحیح / غلط».
  final bool sections;

  /// د لیک کچه، په پواینټ.
  final double size;

  /// د هر شاګرد لپاره د ځوابیه ورقې څو پاڼې.
  final int sheets;

  /// ځوابیه ورقه نقطه‌يي کرښې لري، که بشپړه سپینه ده.
  final bool dotted;

  const PaperOptions({
    this.sections = true,
    this.size = 12,
    this.sheets = 1,
    this.dotted = true,
  });

  PaperOptions copyWith({
    bool? sections,
    double? size,
    int? sheets,
    bool? dotted,
  }) => PaperOptions(
    sections: sections ?? this.sections,
    size: size ?? this.size,
    sheets: sheets ?? this.sheets,
    dotted: dotted ?? this.dotted,
  );
}

/// د `questions_json` بشپړه منځپانګه. زوړ شکل یو ساده لیست و؛ نوی يې
/// د چاپ بڼه هم ساتي. دواړه لوستل کېږي.
class PaperDoc {
  final List<PaperQuestion> questions;
  final PaperOptions options;
  const PaperDoc(this.questions, [this.options = const PaperOptions()]);

  /// تشریحي پوښتنې چې پر پاڼه کرښې نه لري ← ځوابیه ورقه پکار ده.
  bool get needsSheet =>
      questions.any((q) => q.type == QuestionType.essay && q.lines == 0);

  String encode() => jsonEncode({
    'v': 2,
    'q': [for (final q in questions) q.toJson()],
    'sec': options.sections,
    'size': options.size,
    'n': options.sheets,
    'dot': options.dotted,
  });

  static PaperDoc parse(String json) {
    try {
      final j = jsonDecode(json);
      final (list, o) = j is Map<String, Object?>
          ? (j['q'] as List? ?? const [], j)
          : (j as List, const <String, Object?>{});
      return PaperDoc(
        [
          for (final q in list)
            PaperQuestion.fromJson(q as Map<String, Object?>),
        ],
        PaperOptions(
          sections: o['sec'] as bool? ?? j is Map,
          size: ((o['size'] as num?)?.toDouble() ?? 12).clamp(9, 18),
          sheets: ((o['n'] as num?)?.toInt() ?? 1).clamp(1, 20),
          dotted: o['dot'] as bool? ?? true,
        ),
      );
    } on Object {
      // خراب JSON یوه تشه پاڼه ده، نه یوه ماته پرده.
      return const PaperDoc([]);
    }
  }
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
  PaperDoc get doc => PaperDoc.parse(paper.questionsJson);
  List<PaperQuestion> get questions => doc.questions;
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
  ${query.trim().isEmpty ? '' : "AND hit(p.title || ' ' || COALESCE(sub.name,'') || ' ' || COALESCE(sub.book,''), ?)"}
ORDER BY p.updated_at DESC, p.id DESC
''',
          variables: [
            if (gradeId != null) Variable<int>(gradeId),
            if (examId != null) Variable<int>(examId),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {db.questionPapers, db.grades, db.subjects, db.exams},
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
    PaperOptions options = const PaperOptions(),
    String status = 'draft',
    required Actor by,
  }) async {
    final row = QuestionPapersCompanion(
      title: Value(title.trim().isEmpty ? tr('بې‌نومه پاڼه') : title.trim()),
      examId: Value(examId),
      gradeId: Value(gradeId),
      subjectId: Value(subjectId),
      minutes: Value(minutes),
      fullMark: Value(fullMark),
      instructions: Value(
        (instructions ?? '').trim().isEmpty ? null : instructions!.trim(),
      ),
      questionsJson: Value(PaperDoc(questions, options).encode()),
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

  /// یوازې د چاپ بڼه — پوښتنې او «وروستی بدلون» نه لمسېږي.
  Future<void> saveOptions(int id, PaperOptions options) async {
    final p = await (db.select(
      db.questionPapers,
    )..where((x) => x.id.equals(id))).getSingleOrNull();
    if (p == null) return;
    final doc = PaperDoc.parse(p.questionsJson);
    await (db.update(db.questionPapers)..where((x) => x.id.equals(id))).write(
      QuestionPapersCompanion(
        questionsJson: Value(PaperDoc(doc.questions, options).encode()),
      ),
    );
  }

  /// د دې ټولګي/کتاب بشپړه نمره په دې ازموینه کې (۴۰، ۶۰…).
  Future<int?> fullMarkOf({
    required int examId,
    int? gradeId,
    int? subjectId,
  }) async {
    final rows =
        await (db.select(db.examSubjects)
              ..where((e) => e.examId.equals(examId))
              ..where(
                (e) => gradeId == null
                    ? const Constant(true)
                    : e.gradeId.equals(gradeId),
              ))
            .get();
    return (rows.where((e) => e.subjectId == subjectId).firstOrNull ??
            rows.firstOrNull)
        ?.fullMark;
  }

  /// د تېر کال پاڼه د نوې د پیل په توګه.
  Future<int> duplicate(int id, {required Actor by}) async {
    final p = await (db.select(
      db.questionPapers,
    )..where((x) => x.id.equals(id))).getSingle();
    return save(
      title: tr('{0} (کاپي)', [p.title]),
      gradeId: p.gradeId,
      subjectId: p.subjectId,
      minutes: p.minutes,
      fullMark: p.fullMark,
      instructions: p.instructions,
      questions: PaperDoc.parse(p.questionsJson).questions,
      options: PaperDoc.parse(p.questionsJson).options,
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
