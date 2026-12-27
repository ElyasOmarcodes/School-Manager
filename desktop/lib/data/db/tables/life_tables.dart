import 'package:drift/drift.dart';

import 'academic_tables.dart';
import 'core_tables.dart';
import '../../../core/l10n/tr.dart';

// ═══════════════════════════════════════════════════════════
//  نسخه ۱۲ — د ادارې پاتې ژوند
//
//  **ولې ټول یو ځای؟** ځکه چې دا برخې «اختیاري» دي: یو ښوونځی لیلیه
//  نه لري، بل حفظ نه لري. د مدیر د «د پروګرام برخې» تنظیم يې پټوي —
//  خو جدولونه تل شته، نو وروسته خلاصول ډیټا نه غواړي.
// ═══════════════════════════════════════════════════════════

// ── حفظ ────────────────────────────────────────────────────

/// د یوه شاګرد د حفظ دوسیه — څوک يې استاد دی، ورځنی هدف يې څو مخه دی.
class HifzProfiles extends Table {
  IntColumn get studentId => integer().references(Students, #id)();
  IntColumn get teacherId => integer().nullable().references(Teachers, #id)();
  DateTimeColumn get startedOn => dateTime().withDefault(currentDateAndTime)();

  /// د ورځې هدف — مخونه (نیم مخ هم کېدی شي).
  RealColumn get targetPages => real().withDefault(const Constant(1))();

  /// **هغه پارې چې بشپړې شوې** — «30,29,1». لاسي نښه، ځکه چې شاګرد
  /// ښايي نیم قرآن يې مخکې په بله مدرسه کې حفظ کړی وي.
  TextColumn get doneParas => text().withDefault(const Constant(''))();
  DateTimeColumn get completedOn => dateTime().nullable()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {studentId};
}

/// د حفظ یوه ورځ — سبق، سبقي، یا منزل.
///
/// **درې ډوله، یو جدول.** سبق نوی درس دی؛ سبقي د تېرو څو ورځو تکرار؛
/// منزل د ټولو زړو پارو دوره. پوښتنه تل یوه ده: «له کومه، تر کومه، څومره
/// غلطي، څه درجه» — نو جوړښت يې هم یو دی.
class HifzRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get studentId => integer().references(Students, #id)();
  IntColumn get teacherId => integer().nullable().references(Teachers, #id)();
  DateTimeColumn get date => dateTime()();

  /// `sabaq` | `sabqi` | `manzil`
  TextColumn get kind => text()();

  /// پاره (۱–۳۰) او مخونه د دې پارې دننه.
  IntColumn get para => integer()();
  RealColumn get fromPage => real().nullable()();
  RealColumn get toPage => real().nullable()();

  /// د سورت نوم او آیتونه — اختیاري، د هغو مدرسو لپاره چې آیت شمېري.
  TextColumn get surah => text().nullable()();
  IntColumn get fromAyah => integer().nullable()();
  IntColumn get toAyah => integer().nullable()();

  IntColumn get mistakes => integer().withDefault(const Constant(0))();

  /// `excellent` | `good` | `fair` | `weak` | `missed` (نه دی ویلی)
  TextColumn get grade => text().withDefault(const Constant('good'))();
  TextColumn get note => text().nullable()();

  IntColumn get recordedByUserId => integer().nullable()();
  DateTimeColumn get recordedAt => dateTime().withDefault(currentDateAndTime)();

  /// یو شاګرد په یوه ورځ یو سبق، یو سبقي، یو منزل.
  @override
  List<Set<Column>> get uniqueKeys => [
    {studentId, date, kind},
  ];
}

// ── سلوک او یادښتونه ───────────────────────────────────────

/// د شاګرد په اړه یو یادښت — ستاینه، سرغړونه، طبي، درسي، یا عام.
class StudentLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get studentId => integer().references(Students, #id)();
  DateTimeColumn get date => dateTime()();

  /// `praise` | `violation` | `medical` | `academic` | `note`
  TextColumn get kind => text()();

  /// «د جامو پاکوالی»، «جنګ»، «د کار نه راوړل»…
  TextColumn get category => text().nullable()();

  /// ۱ = وړه، ۲ = منځنۍ، ۳ = جدي — یوازې د سرغړونې لپاره.
  IntColumn get level => integer().withDefault(const Constant(1))();
  TextColumn get detail => text()();

  /// څه وشول — «والدین راوغوښتل شول».
  TextColumn get action => text().nullable()();

  /// **خلاصه که تړلې؟** یوه جدي سرغړونه تر هغې «خلاصه» ده چې څوک يې
  /// تعقیب کړي — نو د ډاشبورډ په کارونو کې پاتې کېږي.
  DateTimeColumn get resolvedAt => dateTime().nullable()();
  BoolColumn get parentNotified =>
      boolean().withDefault(const Constant(false))();

  IntColumn get createdByUserId => integer().nullable()();
  TextColumn get createdByName => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// ── صندوق ──────────────────────────────────────────────────

/// د عوایدو او لګښتونو ډولونه — «مرسته»، «برېښنا»، «د ودانۍ کرایه».
class CashCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// `in` | `out`
  TextColumn get direction => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

/// د صندوق یوه لاسي کرښه.
///
/// **فیس او معاش دلته نه لیکل کېږي.** هغوی خپل جدولونه لري او صندوق يې
/// د لوستلو پر مهال ورسره یو ځای کوي. که دلته هم کاپي کېدل، یوه پیسه به
/// دوه ځله شمېرل کېده — او د یوې تادیې سمون به دوه ځایه پکار و.
class CashEntries extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// `in` | `out`
  TextColumn get direction => text()();
  IntColumn get categoryId => integer().references(CashCategories, #id)();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();

  /// چا ورکړل / چا ته ورکړل شول.
  TextColumn get party => text().nullable()();
  TextColumn get partyPhone => text().nullable()();

  /// `cash` | `bank` | `mobile`
  TextColumn get method => text().withDefault(const Constant('cash'))();

  /// **د مرستې ډول** — `zakat` | `sadaqa` | `general`. زکات یوازې د
  /// مستحق شاګردانو لپاره دی، نو باید له نورو پیسو بېل وپېژندل شي.
  TextColumn get fund => text().nullable()();

  /// د سند نمبر — «V-000012»، پخپله جوړېږي.
  TextColumn get voucherNo => text()();
  TextColumn get note => text().nullable()();

  IntColumn get createdByUserId => integer().nullable()();
  TextColumn get createdByName => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {voucherNo},
  ];
}

// ── کتابتون ────────────────────────────────────────────────

class LibraryBooks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get author => text().nullable()();

  /// «فقه»، «تاریخ»، «درسي کتاب».
  TextColumn get category => text().nullable()();
  TextColumn get code => text().nullable()();
  TextColumn get shelf => text().nullable()();
  IntColumn get copies => integer().withDefault(const Constant(1))();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

/// یوه امانت — یوه نسخه د یوه کس لاس کې.
class LibraryLoans extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bookId => integer().references(LibraryBooks, #id)();

  /// `student` | `teacher` | `staff`
  TextColumn get borrowerKind => text()();
  IntColumn get borrowerId => integer()();

  DateTimeColumn get loanedOn => dateTime()();
  DateTimeColumn get dueOn => dateTime()();
  DateTimeColumn get returnedOn => dateTime().nullable()();

  /// بېرته په کوم حال راغی — `ok` | `damaged` | `lost`.
  TextColumn get returnState => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get createdByUserId => integer().nullable()();
}

// ── لیلیه ──────────────────────────────────────────────────

class HostelRooms extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get building => text().nullable()();
  IntColumn get capacity => integer().withDefault(const Constant(8))();

  /// د خونې مشر/ناظم.
  IntColumn get supervisorTeacherId =>
      integer().nullable().references(Teachers, #id)();
  TextColumn get note => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

/// د یوه شاګرد د اوسېدو موده — تاریخچه ساتي، نه یوازې «اوس».
class HostelStays extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get studentId => integer().references(Students, #id)();
  IntColumn get roomId => integer().references(HostelRooms, #id)();
  IntColumn get bedNo => integer().nullable()();
  DateTimeColumn get fromDate => dateTime()();
  DateTimeColumn get toDate => dateTime().nullable()();
  TextColumn get note => text().nullable()();
}

// ── اسناد ──────────────────────────────────────────────────

/// هر چاپ شوی سند — تصدیق‌پاڼه، سه‌پارچه، د سلوک سند.
///
/// **ولې ثبتېږي؟** ځکه چې یو سند چې له ښوونځي وځي، باید وپوښتل شي:
/// «دا نمبر ریښتیا ستاسو دی؟» پرته له دفتره، جعلي سند نه پېژندل کېږي.
class Certificates extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get studentId => integer().references(Students, #id)();

  /// `enrolment` | `transfer` | `character` | `completion` | `attendance`
  TextColumn get kind => text()();

  /// «C-1405-0012»
  TextColumn get serialNo => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  TextColumn get recipient => text().nullable()();
  DateTimeColumn get issuedOn => dateTime()();
  IntColumn get issuedByUserId => integer().nullable()();
  TextColumn get issuedByName => text().nullable()();

  /// باطل شوی سند پاتې کېږي — نمبر يې بیا نه کارېږي.
  DateTimeColumn get voidedAt => dateTime().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {serialNo},
  ];
}

// ── سوالیه پاڼې ────────────────────────────────────────────

class QuestionPapers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  IntColumn get examId => integer().nullable().references(
    Exams,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get gradeId => integer().nullable().references(
    Grades,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get subjectId => integer().nullable().references(
    Subjects,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get teacherId => integer().nullable().references(Teachers, #id)();
  IntColumn get minutes => integer().withDefault(const Constant(60))();
  IntColumn get fullMark => integer().withDefault(const Constant(100))();
  TextColumn get instructions => text().nullable()();

  /// پوښتنې — JSON لیست: ډول، متن، نمرې، ځوابونه.
  TextColumn get questionsJson => text().withDefault(const Constant('[]'))();

  /// `draft` | `ready`
  TextColumn get status => text().withDefault(const Constant('draft'))();
  IntColumn get createdByUserId => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// ── عوضي استاد ─────────────────────────────────────────────

/// په یوه ورځ، یو درس، بل استاد. مهالویش پخپله نه بدلېږي.
class Substitutions extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime()();

  /// درس ړنګ شي ← عوضي يې هم ځي (که نه، د مهالویش هر سمون به د دې
  /// تړاو له امله رد کېده).
  IntColumn get entryId => integer().references(
    TimetableEntries,
    #id,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get absentTeacherId => integer().references(Teachers, #id)();
  IntColumn get substituteTeacherId => integer().references(Teachers, #id)();
  TextColumn get note => text().nullable()();
  IntColumn get createdByUserId => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
    {date, entryId},
  ];
}

// ── ګدام ───────────────────────────────────────────────────

class InventoryItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// «فرنیچر»، «قرطاسیه»، «خواړه»، «برقي وسایل».
  TextColumn get category => text().nullable()();
  TextColumn get unit => text().withDefault(Constant(tr('دانه')))();
  TextColumn get location => text().nullable()();

  /// تر دې چې کم شي، ډاشبورډ خبر ورکوي.
  IntColumn get minQuantity => integer().withDefault(const Constant(0))();
  TextColumn get note => text().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

/// د ګدام خوځښت. **شمېر هېڅکله نه لیکل کېږي — له خوځښتونو راټولېږي.**
class InventoryMoves extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get itemId => integer().references(InventoryItems, #id)();

  /// مثبت = راغلي، منفي = وتلي.
  IntColumn get quantity => integer()();

  /// `purchase` | `donation` | `use` | `damage` | `count`
  TextColumn get reason => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get person => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get createdByUserId => integer().nullable()();
}

// ── پېښې ───────────────────────────────────────────────────

/// د ښوونځي پېښه — د والدینو غونډه، د سند ورکولو مراسم، سیالي.
///
/// **له رخصتۍ بېل** — پېښه حاضري نه بندوي.
class CalendarEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();

  /// `meeting` | `ceremony` | `activity` | `deadline` | `other`
  TextColumn get kind => text().withDefault(const Constant('meeting'))();
  DateTimeColumn get date => dateTime()();

  /// «HH:mm» — اختیاري.
  TextColumn get time => text().nullable()();
  TextColumn get place => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get createdByUserId => integer().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}
