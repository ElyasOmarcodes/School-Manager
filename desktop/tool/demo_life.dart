// ═══════════════════════════════════════════════════════════
//  د نویو برخو نمونه ډیټا — حفظ، یادښتونه، صندوق، کتابتون، لیلیه،
//  اسناد، د سوالونو پاڼې، ګدام، پېښې، او یو تېر درسي کال.
//
//  دواړه يې کاروي: `make_demo_db.dart` (بشپړ ډیمو) او
//  `test/pages_test.dart` (د پاڼو عکسونه) — نو هغه څه چې ازمویل
//  کېږي، هماغه دي چې کارن يې په ډیمو کې ویني.
// ═══════════════════════════════════════════════════════════

import 'dart:math';

import 'package:drift/drift.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/actor.dart';
import 'package:school_manager/data/repositories/attendance_repository.dart'
    show dateOnly;
import 'package:school_manager/data/repositories/cash_repository.dart';
import 'package:school_manager/data/repositories/certificate_repository.dart';
import 'package:school_manager/data/repositories/event_repository.dart';
import 'package:school_manager/data/repositories/hifz_repository.dart';
import 'package:school_manager/data/repositories/hostel_repository.dart';
import 'package:school_manager/data/repositories/inventory_repository.dart';
import 'package:school_manager/data/repositories/library_repository.dart';
import 'package:school_manager/data/repositories/log_repository.dart';
import 'package:school_manager/data/repositories/paper_repository.dart';
import 'package:school_manager/data/repositories/substitution_repository.dart';

const _head = Actor(1, 'مولوي عبدالرحمن نوري');
const _clerk = Actor(4, 'حاجي محمد یونس');

const jalali = AppCalendar(
  system: CalendarSystem.jalali,
  locale: AppLocale.ps,
);

/// د یوې نېټې د شمسي کال پیل او پای.
({int year, DateTime from, DateTime to}) solarYear(DateTime d) {
  final y = jalali.parts(d).year;
  return (
    year: y,
    from: jalali.toGregorian(y, 1, 1),
    to: jalali.toGregorian(y, 12, jalali.daysInMonth(y, 12)),
  );
}

DateTime _ago(DateTime today, int days) =>
    DateTime(today.year, today.month, today.day - days);

/// درسي ورځې (پنجشنبه/جمعه رخصت) — له زړې تر نوې.
List<DateTime> schoolDaysBack(DateTime today, int back) => [
  for (var i = back; i >= 0; i--)
    if (_ago(today, i).weekday != DateTime.thursday &&
        _ago(today, i).weekday != DateTime.friday)
      _ago(today, i),
];

Future<void> seedLife(
  AppDatabase db, {
  required DateTime today,
  required List<int> teachers,
  required List<int> staff,
  int seed = 11,
}) async {
  final r = Random(seed);
  final active = await db
      .customSelect(
        'SELECT s.id AS id, s.residency AS res, s.gender AS g, '
        'e.section_id AS sec FROM students s JOIN enrollments e '
        'ON e.student_id = s.id AND e.is_active = 1 '
        "WHERE s.deleted_at IS NULL AND s.status = 'active' ORDER BY s.id",
      )
      .get();
  final ids = [for (final x in active) x.read<int>('id')];
  final boarders = [
    for (final x in active)
      if (x.data['res'] == 'boarding' && x.data['g'] == 'male')
        x.read<int>('id'),
  ];

  await _lastYear(db, today, ids, r);
  await _hifz(db, today, ids, teachers, r);
  await _logs(db, today, ids, r);
  await _cash(db, today, r);
  await _library(db, today, ids, teachers, staff, r);
  await _hostel(db, today, boarders, teachers);
  await _certificates(db, today, ids);
  await _papers(db);
  await _inventory(db, today);
  await _events(db, today);
  await _substitutes(db, today);
}

/// **تېر کال** — تړلی، له پایلو سره، چې «د کلونو تاریخچه» ډکه وي.
Future<void> _lastYear(
  AppDatabase db,
  DateTime today,
  List<int> ids,
  Random r,
) async {
  final now = solarYear(today);
  final old = solarYear(now.from.subtract(const Duration(days: 40)));
  final yearId = await db
      .into(db.academicYears)
      .insert(
        AcademicYearsCompanion.insert(
          label: '${old.year}',
          startsOn: old.from,
          endsOn: old.to,
          closedAt: Value(old.to),
        ),
      );
  final academic = AcademicRepository(db);
  final sections = await academic.sections();
  final byGrade = {for (final s in sections) s.gradeId: s};
  final grades = await academic.grades();
  final oldSection = <int, int>{};
  for (final g in grades) {
    if (byGrade[g.id] == null) continue;
    oldSection[g.id] = await db
        .into(db.sections)
        .insert(
          SectionsCompanion.insert(
            gradeId: g.id,
            academicYearId: yearId,
            name: '',
            capacity: const Value(35),
          ),
        );
  }
  final gradeOfSection = {for (final s in sections) s.sectionId: s.gradeId};
  final rows = await (db.select(
    db.enrollments,
  )..where((e) => e.isActive.equals(true))).get();
  for (final e in rows) {
    if (e.studentId % 3 == 0) continue; // سږکال نوي راغلي
    final g = gradeOfSection[e.sectionId];
    final at = grades.indexWhere((x) => x.id == g);
    if (at < 0) continue;
    final failed = r.nextInt(14) == 0;
    final before = failed ? at : at - 1;
    if (before < 0) continue;
    final sec = oldSection[grades[before].id];
    if (sec == null) continue;
    await db
        .into(db.enrollments)
        .insert(
          EnrollmentsCompanion.insert(
            studentId: e.studentId,
            sectionId: sec,
            academicYearId: yearId,
            rollNo: Value(e.rollNo),
            enrolledOn: Value(old.from),
            leftOn: Value(old.to),
            isActive: const Value(false),
            outcome: Value(failed ? 'repeated' : 'promoted'),
          ),
        );
  }
}

Future<void> _hifz(
  AppDatabase db,
  DateTime today,
  List<int> ids,
  List<int> teachers,
  Random r,
) async {
  final repo = HifzRepository(db);
  final group = ids.take(24).toList();
  await repo.enroll(group.take(14).toList(), teacherId: teachers[8], by: _head);
  await repo.enroll(
    group.skip(14).toList(),
    teacherId: teachers[2],
    targetPages: 0.5,
    by: _head,
  );
  final days = schoolDaysBack(today, 24);
  for (var i = 0; i < group.length; i++) {
    final id = group[i];
    // هر شاګرد بل ځای ته رسېدلی — له پیله تر ختمه.
    final done = switch (i) { 0 => 30, 1 => 27, _ => (i * 5) % 19 };
    for (var p = 1; p <= done; p++) {
      await repo.togglePara(id, p, at: _ago(today, 400 - p * 9));
    }
    if (done == 30) continue;
    final para = done + 1;
    var page = 1.0;
    final step = i < 14 ? 1.0 : 0.5;
    for (final d in days) {
      final isToday = d == dateOnly(today);
      if (isToday && i % 4 == 3) continue; // لا نه دی ثبت شوی
      if (!isToday && r.nextInt(12) == 0) continue;
      final bad = i % 9 == 5;
      final grade = bad
          ? (r.nextBool() ? HifzGrade.weak : HifzGrade.fair)
          : (r.nextInt(3) == 0 ? HifzGrade.excellent : HifzGrade.good);
      final from = page > 19 ? 1.0 : page;
      await repo.save(
        studentId: id,
        date: d,
        kind: HifzKind.sabaq,
        para: para,
        fromPage: from,
        toPage: from + step,
        grade: grade,
        mistakes: bad ? 3 + r.nextInt(4) : r.nextInt(3),
        by: const Actor(3, 'قاري احمد شاه'),
      );
      page = from + step;
      await repo.save(
        studentId: id,
        date: d,
        kind: HifzKind.sabqi,
        para: para,
        grade: grade,
        mistakes: r.nextInt(3),
        by: const Actor(3, 'قاري احمد شاه'),
      );
      if (done > 0 && !(isToday && i % 3 == 0)) {
        await repo.save(
          studentId: id,
          date: d,
          kind: HifzKind.manzil,
          para: 1 + r.nextInt(done),
          grade: bad ? HifzGrade.fair : HifzGrade.good,
          mistakes: r.nextInt(4),
          by: const Actor(3, 'قاري احمد شاه'),
        );
      }
    }
  }
}

Future<void> _logs(AppDatabase db, DateTime today, List<int> ids, Random r) async {
  final repo = LogRepository(db);
  const rows = <(LogKind, String, String, int, String?)>[
    (LogKind.praise, 'ښه اخلاق', 'د خپل مریض ملګري درسونه يې ورته لیکلي وو.', 1, null),
    (LogKind.praise, 'سیالي ګټل', 'د قرات په سیالۍ کې لومړی مقام.', 1, 'د ستاینې سند ورکړل شو'),
    (LogKind.violation, 'جنګ جګړه', 'په تفریح کې له یوه هم‌ټولګي سره شخړه.', 2, 'پلار ته خبر ورکړل شو'),
    (LogKind.violation, 'د مبایل کارول', 'د درس پر مهال يې مبایل کاراوه.', 1, null),
    (LogKind.violation, 'د وسایلو خرابول', 'د ټولګي کړکۍ يې ماته کړه.', 3, null),
    (LogKind.medical, 'حساسیت', 'له مچۍ له چیچلو سره سخت حساسیت لري — سمدستي نرس ته خبر ورکړئ.', 3, null),
    (LogKind.medical, 'د سترګو ستونزه', 'لیرې نه ویني — په لومړي قطار کې دې کېني.', 1, null),
    (LogKind.academic, 'مرستې ته اړتیا', 'په صرف کې کمزوری دی؛ د ماسپښین تکرار ته دې راشي.', 1, null),
    (LogKind.academic, 'ښه پرمختګ', 'په حساب کې يې نمرې له ۴۵ نه ۸۰ ته رسېدلې.', 1, null),
    (LogKind.note, 'د والدینو سره خبره', 'پلار يې راغلی و؛ د فیس لپاره يې یوه میاشت وخت وغوښت.', 1, null),
  ];
  for (var i = 0; i < 34; i++) {
    final (kind, cat, detail, level, action) = rows[i % rows.length];
    final id = await repo.add(
      studentId: ids[(i * 7) % ids.length],
      kind: kind,
      category: cat,
      detail: detail,
      level: level,
      action: action,
      date: _ago(today, r.nextInt(60)),
      by: i.isEven ? _head : const Actor(3, 'قاري احمد شاه'),
    );
    if (kind == LogKind.violation && i % 3 != 0) {
      await repo.setResolved(id, true);
    }
  }
}

Future<void> _cash(AppDatabase db, DateTime today, Random r) async {
  final repo = CashRepository(db);
  await repo.seedCategories();
  final cats = {for (final c in await repo.categories()) c.name: c.id};
  const income = <(String, String, int, String, String?)>[
    ('مرسته / خیرات', 'حاجي نورمحمد', 50000, 'general', 'د جومات د جوړولو لپاره'),
    ('مرسته / خیرات', 'حاجي عبدالواحد', 120000, 'zakat', null),
    ('مرسته / خیرات', 'یو خیرخواه', 15000, 'sadaqa', 'نوم يې ونه غوښت'),
    ('د کتابونو پلور', 'د بازار کتاب‌پلورنځی', 8200, 'general', null),
  ];
  const out = <(String, String, int, String?)>[
    ('د ودانۍ کرایه', 'حاجي ګل آغا', 25000, null),
    ('برېښنا او اوبه', 'برېښنا شرکت', 6400, 'د میټر نمبر ۴۴۸۱'),
    ('خواړه', 'د لیلیې پخلنځی', 38500, 'وریجې، غوړي او دال'),
    ('قرطاسیه', 'د اتفاق قرطاسیه', 4300, 'کتابچې او تباشیر'),
    ('ترمیم', 'استاد کریم نجار', 7200, 'د درېیمې درجې مېزونه'),
    ('ترانسپورټ', 'د پټرولو ټانک', 9000, null),
  ];
  for (var m = 3; m >= 0; m--) {
    final base = _ago(today, m * 30);
    for (final (i, x) in income.indexed) {
      if (m > 0 && i == 1) continue; // زکات یوازې یو ځل
      await repo.add(
        isIn: true,
        categoryId: cats[x.$1]!,
        amount: x.$3 - m * 500,
        date: _ago(base, 1 + i * 3),
        party: x.$2,
        fund: x.$4,
        note: x.$5,
        method: i == 1 ? 'bank' : 'cash',
        by: _clerk,
      );
    }
    for (final (i, x) in out.indexed) {
      await repo.add(
        isIn: false,
        categoryId: cats[x.$1]!,
        amount: x.$3 + r.nextInt(12) * 100,
        date: _ago(base, i * 4),
        party: x.$2,
        note: x.$4,
        by: _clerk,
      );
    }
  }
}

Future<void> _library(
  AppDatabase db,
  DateTime today,
  List<int> ids,
  List<int> teachers,
  List<int> staff,
  Random r,
) async {
  final repo = LibraryRepository(db);
  const books = <(String, String, String, String, int)>[
    ('هدایة النحو', 'سراج الدین عثمان', 'نحو', 'الف-۱', 12),
    ('کافیه', 'ابن حاجب', 'نحو', 'الف-۱', 8),
    ('صرف بهایي', 'بهاء الدین', 'صرف', 'الف-۲', 15),
    ('ریاض الصالحین', 'امام نووي', 'حدیث', 'ب-۱', 10),
    ('مشکاة المصابیح', 'خطیب تبریزي', 'حدیث', 'ب-۱', 6),
    ('صحیح البخاري (درې ټوکه)', 'امام بخاري', 'حدیث', 'ب-۲', 3),
    ('تفسیر جلالین', 'جلال الدین محلي او سیوطي', 'تفسیر', 'ج-۱', 7),
    ('کابلی تفسیر', 'شیخ الهند', 'تفسیر', 'ج-۱', 4),
    ('مختصر القدوري', 'امام قدوري', 'فقه', 'ج-۲', 14),
    ('کنز الدقائق', 'امام نسفي', 'فقه', 'ج-۲', 9),
    ('نور الایضاح', 'حسن شرنبلالي', 'فقه', 'ج-۲', 11),
    ('د رحمان بابا کلیات', 'رحمان بابا', 'ادب', 'د-۱', 3),
    ('د خوشال بابا دیوان', 'خوشال خټک', 'ادب', 'د-۱', 2),
    ('ګلستان', 'سعدي', 'ادب', 'د-۱', 6),
    ('د افغانستان تاریخ', 'م. غبار', 'تاریخ', 'د-۲', 2),
    ('د کمپیوټر پیژندنه', 'ا. وحیدي', 'ساینس', 'د-۳', 5),
  ];
  final bookIds = <int>[];
  for (final (i, b) in books.indexed) {
    bookIds.add(
      await repo.saveBook(
        title: b.$1,
        author: b.$2,
        category: b.$3,
        code: 'K-${(i + 1).toString().padLeft(3, '0')}',
        shelf: b.$4,
        copies: b.$5,
        by: const Actor(5, 'نجیب الله صافي'),
      ),
    );
  }
  for (var i = 0; i < 26; i++) {
    final teacher = i % 9 == 8;
    final start = _ago(today, 3 + r.nextInt(40));
    final err = await repo.lend(
      bookId: bookIds[(i * 5) % bookIds.length],
      borrowerKind: teacher ? 'teacher' : 'student',
      borrowerId: teacher
          ? teachers[i % teachers.length]
          : ids[(i * 11 + 3) % ids.length],
      loanedOn: start,
      dueOn: DateTime(start.year, start.month, start.day + 14),
      by: const Actor(5, 'نجیب الله صافي'),
    );
    if (err != null) continue;
    if (i % 5 < 2) {
      final loan = (await repo.loans(today: today)).firstWhere(
        (l) => l.isOpen,
      );
      await repo.giveBack(
        loan.loan.id,
        at: _ago(today, 1),
        state: i == 5 ? 'damaged' : 'ok',
        by: const Actor(5, 'نجیب الله صافي'),
      );
    }
  }
}

Future<void> _hostel(
  AppDatabase db,
  DateTime today,
  List<int> boarders,
  List<int> teachers,
) async {
  final repo = HostelRepository(db);
  final rooms = <int>[];
  for (final (i, x) in const [
    ('۱ خونه', 'اصلي ودانۍ', 8),
    ('۲ خونه', 'اصلي ودانۍ', 8),
    ('۳ خونه', 'اصلي ودانۍ', 6),
    ('۴ خونه', 'نوې ودانۍ', 10),
    ('۵ خونه', 'نوې ودانۍ', 10),
    ('۶ خونه', 'نوې ودانۍ', 12),
  ].indexed) {
    rooms.add(
      await repo.saveRoom(
        name: x.$1,
        building: x.$2,
        capacity: x.$3,
        supervisorTeacherId: i < 4 ? teachers[i] : null,
        by: _head,
      ),
    );
  }
  // څو تنه قصداً بې‌ځایه پاتې کېږي — چې «ځای نه لري» ښکاره شي.
  for (final (i, id) in boarders.take(max(0, boarders.length - 4)).indexed) {
    final err = await repo.assign(
      studentId: id,
      roomId: rooms[i % 4],
      from: _ago(today, 90),
      by: _head,
    );
    if (err == null) continue;
    // لومړۍ خونه ډکه وه — پنځمه، بیا شپږمه.
    for (final room in [rooms[4], rooms[5]]) {
      final e = await repo.assign(
        studentId: id,
        roomId: room,
        from: _ago(today, 60),
        by: _head,
      );
      if (e == null) break;
    }
  }
}

Future<void> _certificates(AppDatabase db, DateTime today, List<int> ids) async {
  final repo = CertificateRepository(db);
  final school = await db.select(db.schools).getSingleOrNull();
  for (final (i, kind) in const [
    CertificateKind.enrolment,
    CertificateKind.character,
    CertificateKind.hifz,
    CertificateKind.enrolment,
    CertificateKind.transfer,
  ].indexed) {
    final f = await repo.facts(ids[i * 3]);
    if (f == null) continue;
    final c = await repo.issue(
      studentId: ids[i * 3],
      kind: kind,
      body: CertificateRepository.draftBody(
        kind,
        f,
        schoolName: school?.name ?? '',
      ),
      recipient: i == 0 ? 'د پوهنې ریاست' : null,
      at: _ago(today, 20 - i * 4),
      by: _head,
    );
    if (i == 3) await repo.voidCertificate(c.id, by: _head);
  }
}

Future<void> _papers(AppDatabase db) async {
  final repo = PaperRepository(db);
  final academic = AcademicRepository(db);
  final grades = await academic.grades();
  final exam = await (db.select(db.exams)..limit(1)).getSingleOrNull();
  final subjects = await academic.subjects();
  final g = grades[min(2, grades.length - 1)];
  final sub =
      subjects.where((s) => s.gradeId == g.id).firstOrNull ??
      subjects.firstOrNull;
  await repo.save(
    title: 'د نحوې لومړۍ ازموینه',
    examId: exam?.id,
    gradeId: g.id,
    subjectId: sub?.id,
    minutes: 90,
    instructions: 'ټولې پوښتنې حل کړئ. خط باید پاک او لوستونکی وي.',
    status: 'ready',
    by: const Actor(3, 'قاري احمد شاه'),
    fullMark: 40,
    questions: const [
      PaperQuestion(
        type: QuestionType.truefalse,
        text: 'فاعل تل مرفوع وي.',
        marks: 2,
        answer: 1,
      ),
      PaperQuestion(
        type: QuestionType.truefalse,
        text: 'مبتدا تل منصوب وي.',
        marks: 2,
        answer: 0,
      ),
      PaperQuestion(
        type: QuestionType.truefalse,
        text: 'هر اسم معرب وي.',
        marks: 2,
        answer: 0,
      ),
      PaperQuestion(
        type: QuestionType.blank,
        text: 'الحمد لله رب العالمین',
        marks: 2,
        blanks: [1],
      ),
      PaperQuestion(
        type: QuestionType.blank,
        text: 'کلمه درې ډوله ده: اسم، فعل او حرف.',
        marks: 4,
        blanks: [4, 7],
      ),
      PaperQuestion(
        type: QuestionType.choice,
        text: 'په لاندې کلمو کې کومه یوه فعل ده؟',
        marks: 2,
        options: ['زیدٌ', 'ضَرَبَ', 'في', 'المسجدُ'],
        answer: 1,
      ),
      PaperQuestion(
        type: QuestionType.choice,
        text: 'د «إِنَّ» عمل څه دی؟',
        marks: 2,
        options: [
          'مبتدا منصوبوي او خبر مرفوع پرېږدي',
          'مبتدا او خبر دواړه مرفوع کوي',
          'فعل مجزوموي',
          'هېڅ عمل نه لري',
        ],
        answer: 0,
      ),
      PaperQuestion(
        text: 'کلمه تعریف کړئ او درې واړه ډولونه يې له مثالونو سره ولیکئ.',
        marks: 8,
      ),
      PaperQuestion(
        text: 'د معرب او مبني توپیر په تفصیل سره بیان کړئ.',
        marks: 8,
      ),
      PaperQuestion(
        text: 'دا عبارت ترجمه او ترکیب کړئ:\nضَرَبَ زَیْدٌ عَمْرًا فِي الْمَسْجِدِ',
        marks: 8,
      ),
    ],
  );
  await repo.save(
    title: 'د فقهې میاشتنۍ پاڼه',
    gradeId: grades.first.id,
    subjectId: subjects.where((s) => s.gradeId == grades.first.id).firstOrNull?.id,
    minutes: 45,
    fullMark: 20,
    by: const Actor(3, 'قاري احمد شاه'),
    questions: const [
      PaperQuestion(text: 'د اوداسه فرضونه وشمېرئ.', marks: 8, lines: 4),
      PaperQuestion(text: 'اوداسه په کومو شیانو ماتېږي؟', marks: 7, lines: 4),
    ],
  );
}

Future<void> _inventory(AppDatabase db, DateTime today) async {
  final repo = InventoryRepository(db);
  const items = <(String, String, String, String, int, int)>[
    ('درسي مېز', 'فرنیچر', 'دانه', 'ټولګي', 10, 96),
    ('څوکۍ', 'فرنیچر', 'دانه', 'ټولګي', 20, 184),
    ('سپین تخته', 'فرنیچر', 'دانه', 'ټولګي', 2, 16),
    ('تباشیر', 'قرطاسیه', 'بسته', 'دفتر', 20, 60),
    ('A4 کاغذ', 'قرطاسیه', 'بنډل', 'دفتر', 10, 24),
    ('د لیلیې بړستن', 'لیلیه', 'دانه', 'د لیلیې ګدام', 10, 52),
    ('وریجې', 'پخلنځی', 'کیلو', 'پخلنځی', 100, 350),
    ('پرینټر', 'برېښنايي', 'دانه', 'دفتر', 0, 2),
  ];
  for (final (i, x) in items.indexed) {
    final id = await repo.save(
      name: x.$1,
      category: x.$2,
      unit: x.$3,
      location: x.$4,
      minQuantity: x.$5,
      openingQuantity: x.$6,
      by: _clerk,
    );
    if (i == 3 || i == 6) {
      await repo.move(
        itemId: id,
        quantity: i == 3 ? -46 : -275,
        reason: 'use',
        date: _ago(today, 3),
        person: i == 3 ? 'ټول استادان' : 'سیدال خان',
        by: _clerk,
      );
    }
    if (i == 1) {
      await repo.move(
        itemId: id,
        quantity: -6,
        reason: 'damage',
        date: _ago(today, 12),
        note: 'ماتې شوې',
        by: _clerk,
      );
    }
  }
}

Future<void> _events(AppDatabase db, DateTime today) async {
  final repo = EventRepository(db);
  for (final (days, title, kind, time, place) in const [
    (2, 'د والدینو او استادانو غونډه', 'meeting', '10:00', 'د مدرسې تالار'),
    (9, 'د قرات سیالي', 'activity', '09:00', 'جومات'),
    (15, 'د دستاربندۍ مراسم', 'ceremony', '13:30', 'لوی تالار'),
    (21, 'د فورمو د سپارلو وروستۍ ورځ', 'deadline', null, null),
    (-6, 'د استادانو میاشتنۍ غونډه', 'meeting', '14:00', 'دفتر'),
  ]) {
    await repo.save(
      title: title,
      date: _ago(today, -days),
      kind: kind,
      time: time,
      place: place,
      by: _head,
    );
  }
}

/// نن دوه استادان نشته — یو درس يې لا بې‌استاده پاتې دی.
Future<void> _substitutes(AppDatabase db, DateTime today) async {
  final repo = SubstitutionRepository(db);
  // هغه دوه استادان چې تر ټولو ډېر درسونه لري، نن نشته.
  final busy = await db
      .customSelect(
        'SELECT teacher_id AS t FROM timetable_entries '
        'WHERE teacher_id IS NOT NULL GROUP BY teacher_id '
        'ORDER BY COUNT(*) DESC, teacher_id LIMIT 2',
      )
      .get();
  for (final (i, b) in busy.indexed) {
    final id = b.read<int>('t');
    await (db.delete(db.staffAttendances)
          ..where((a) => a.personKind.equals('teacher'))
          ..where((a) => a.personId.equals(id))
          ..where((a) => a.date.equals(dateOnly(today))))
        .go();
    await db
        .into(db.staffAttendances)
        .insert(
          StaffAttendancesCompanion.insert(
            personKind: 'teacher',
            personId: id,
            date: dateOnly(today),
            status: i == 0 ? 'absent' : 'leave',
          ),
        );
  }
  final plan = await repo.dayPlan(today);
  if (plan.isEmpty) return;
  for (final l in plan.first.lessons.take(plan.first.lessons.length - 1)) {
    if (l.candidates.isEmpty) continue;
    await repo.assign(
      date: today,
      entryId: l.entryId,
      absentTeacherId: plan.first.id,
      substituteTeacherId: l.candidates.first.teacherId,
      by: _head,
    );
  }
}
