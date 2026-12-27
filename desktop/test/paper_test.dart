import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/utils/pdf_kit.dart' show Letterhead;
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/paper_repository.dart';
import 'package:school_manager/features/exams/paper_pdf.dart';

/// **سوالیه پاڼه: منطق او چاپ.**
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const blank = PaperQuestion(
    type: QuestionType.blank,
    text: 'الحمد لله رب العالمین',
    blanks: [1],
  );

  group('خانه خالي', () {
    test('پټه کلمه کرښه شي، نور متن نه لمسېږي', () {
      expect(blank.printed, 'الحمد ________ رب العالمین');
      expect(blank.answerText, 'لله');
      expect(blank.problem, isNull);
    });

    test('شاوخوا نښې (، .) پاتې وي؛ واټنونه او کرښې هم', () {
      const q = PaperQuestion(
        type: QuestionType.blank,
        text: 'کلمه درې ډوله ده: اسم، فعل\nاو «حرف».',
        blanks: [4, 7],
      );
      expect(q.printed, 'کلمه درې ډوله ده: ________، فعل\nاو «________».');
      expect(q.answerText, 'اسم، حرف');
    });

    test('اوږدوالی د کارن په خوښه', () {
      const q = PaperQuestion(
        type: QuestionType.blank,
        text: 'الحمد لله',
        blanks: [1],
        gap: 16,
      );
      expect(q.printed, 'الحمد ${'_' * 16}');
    });

    test('زوړ «____» په لاس لیکل شوی لا هم کار کوي', () {
      const q = PaperQuestion(type: QuestionType.blank, text: 'دا ____ دی');
      expect(q.hasGap, isTrue);
      expect(q.printed, 'دا ____ دی');
      expect(q.problem, isNull);
    });

    test('د جملې سمون: پټه کلمه پر خپل ځای پاتې کېږي', () {
      List<int> move(String a, String b, List<int> x) =>
          PaperQuestion.moveBlanks(a, b, x);
      // مخکې کلمه زیاته شوه
      expect(move('الحمد لله رب', 'ټول الحمد لله رب', [1]), [2]);
      // وروسته زیاته شوه
      expect(move('الحمد لله رب', 'الحمد لله رب العالمین', [1]), [1]);
      // د پټې کلمې املا سمه شوه
      expect(move('الحمد للہ رب', 'الحمد لله رب', [1]), [1]);
      // پټه کلمه ړنګه شوه
      expect(move('الحمد لله رب', 'الحمد رب', [1]), isEmpty);
      // ټول متن پاک شو
      expect(move('الحمد لله رب', '', [0, 2]), isEmpty);
    });
  });

  group('څه پاتې دي', () {
    test('تش متن، یو ځواب، بې خالي ځایه جمله', () {
      expect(const PaperQuestion().problem, isNotNull);
      expect(
        const PaperQuestion(
          type: QuestionType.choice,
          text: 'x',
          options: ['الف', '', ' '],
        ).problem,
        contains('دوه ځوابونه'),
      );
      expect(
        const PaperQuestion(
          type: QuestionType.blank,
          text: 'بشپړه جمله',
        ).problem,
        contains('خالي'),
      );
      expect(const PaperQuestion(text: 'x').problem, isNull);
    });
  });

  group('ساتنه', () {
    test('هره ځانګړنه له JSON تېرېږي او بېرته سمه راځي', () {
      const doc = PaperDoc([
        PaperQuestion(text: 'لوی', marks: 8, lines: 17),
        PaperQuestion(
          type: QuestionType.choice,
          text: 'ټاکنه',
          options: ['۱', '۲', '۳'],
          answer: 2,
          columns: 2,
        ),
        blank,
        PaperQuestion(
          type: QuestionType.truefalse,
          text: 'سمه',
          style: MarkStyle.box,
          answer: 0,
        ),
      ], PaperOptions(sections: false, size: 14, sheets: 3, dotted: false));
      final back = PaperDoc.parse(doc.encode());
      expect(back.encode(), doc.encode());
      expect(back.questions[0].lines, 17);
      expect(back.questions[1].answerText, '۳');
      expect(back.questions[2].blanks, [1]);
      expect(back.questions[3].style, MarkStyle.box);
      expect(back.questions[3].answerText, 'غلط');
      expect(back.options.sheets, 3);
      expect(back.options.dotted, isFalse);
      expect(back.options.sections, isFalse);
    });

    test('د پخوانۍ نسخې پاڼه: لیست، «لنډ ځواب»، «ژباړه»، دوه خانې', () {
      final old = PaperDoc.parse(
        jsonEncode([
          {'t': 'short', 'q': 'لنډ', 'm': 5, 'l': 2},
          {'t': 'translate', 'q': 'ژباړه', 'm': 5, 'l': 3},
          {'t': 'truefalse', 'q': 'سم؟', 'm': 1, 'l': 2},
        ]),
      );
      expect(old.questions.map((q) => q.type), [
        QuestionType.essay,
        QuestionType.essay,
        QuestionType.truefalse,
      ]);
      expect(old.questions[1].lines, 3);
      expect(old.questions[2].style, MarkStyle.tick);
      expect(old.options.sections, isFalse, reason: 'زړه پاڼه بې سرلیکونو وه');
      expect(old.needsSheet, isFalse);
    });

    test('خراب JSON تشه پاڼه ده', () {
      for (final s in ['', '{', '[1,2]', '{"q":3}', 'null']) {
        expect(PaperDoc.parse(s).questions, isEmpty, reason: s);
      }
    });

    test('ناسم ارزښتونه په خپل حد کې راځي', () {
      final d = PaperDoc.parse('{"v":2,"q":[],"size":90,"n":0}');
      expect(d.options.size, 18);
      expect(d.options.sheets, 1);
    });
  });

  test('ورته پوښتنې یوه برخه؛ نمبرونه پرله‌پسې', () {
    const tf = PaperQuestion(type: QuestionType.truefalse, text: 'x');
    const es = PaperQuestion(text: 'x');
    final s = paperSections(const [tf, tf, blank, es, es, es, tf]);
    expect(s.map((x) => (x.type, x.first, x.questions.length)), [
      (QuestionType.truefalse, 0, 2),
      (QuestionType.blank, 2, 1),
      (QuestionType.essay, 3, 3),
      (QuestionType.truefalse, 6, 1),
    ]);
    expect(sectionHint(s[2]), contains('ځوابیه ورقه'));
    expect(sectionHint(s[0]), allOf(contains('ص'), contains('غ')));
  });

  test('لنډ ځوابونه یوه کرښه، اوږد هر یو خپله', () {
    int cols(List<String> o, [int c = 0]) => choiceColumns(
      PaperQuestion(type: QuestionType.choice, options: o, columns: c),
    );
    expect(cols(['۱', '۲', '۳', '۴']), 4);
    expect(cols(['منځنی اوږد ځواب دی', '۲']), 2);
    expect(cols(['ا' * 60, '۲']), 1);
    expect(cols(['ا' * 60, '۲'], 4), 4, reason: 'د کارن ټاکنه مخکې ده');
  });

  group('چاپ', () {
    int pages(Uint8List b) =>
        RegExp(r'/MediaBox').allMatches(latin1.decode(b)).length;

    Future<int> count(
      List<PaperQuestion> qs, {
      PaperOptions o = const PaperOptions(),
      bool questions = true,
      int sheets = 0,
      bool key = false,
    }) async => pages(
      await buildPaperJob(
        row: PaperRow(
          paper: QuestionPaper(
            id: 1,
            title: 'ازموینه',
            minutes: 60,
            fullMark: 100,
            questionsJson: PaperDoc(qs, o).encode(),
            status: 'draft',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
        head: const Letterhead(name: 'مدرسه'),
        questions: questions,
        sheets: sheets,
        key: key,
      ),
    );

    test('یوه وړه پاڼه یو مخ ده', () async {
      expect(await count(const [PaperQuestion(text: 'x'), blank]), 1);
    });

    test('پاڼه بې حده غځېږي — ۴۰۰ پوښتنې', () async {
      final n = await count([
        for (var i = 0; i < 400; i++)
          PaperQuestion(
            type: QuestionType.values[i % 4],
            text: 'د ازموینې پوښتنه چې لږ څه اوږده ده',
            options: const ['الف', 'ب', 'ج', 'د'],
          ),
      ]);
      expect(n, greaterThan(12));
    });

    test('۵۰۰ کرښې ځواب په څو پاڼو وېشل کېږي', () async {
      expect(
        await count(const [PaperQuestion(text: 'لوی', lines: 500)]),
        greaterThan(12),
      );
    });

    test('د پاڼې تر کچې اوږد متن سند نه ماتوي', () async {
      final t = List.filled(60, 'اوږد عبارت د ژباړې لپاره. ' * 8).join('\n');
      expect(await count([PaperQuestion(text: t)]), greaterThan(1));
      // یوه بې‌کرښې ټوټه
      expect(
        await count([PaperQuestion(text: 'اوږد عبارت د ژباړې لپاره. ' * 400)]),
        greaterThan(1),
      );
    });

    test('ځوابیه ورقې او کیلي: هماغومره پاڼې چې وغوښتل شوې', () async {
      const qs = [PaperQuestion(text: 'x')];
      expect(await count(qs, sheets: 3), 4);
      expect(await count(qs, questions: false, sheets: 20), 20);
      expect(await count(qs, questions: false, key: true), 1);
      expect(await count(qs, sheets: 1, key: true), 3);
    });
  });
}
