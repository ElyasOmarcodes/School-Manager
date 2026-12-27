import 'package:flutter/widgets.dart';

import 'tr.dart';

/// څلور ژبې: پښتو (اصلي)، دري، انګلیسي، عربي.
///
/// هر متن په کوډ کې پښتو لیکل کېږي او `tr` يې ژباړي (`tr.dart`)؛ ژباړې
/// په `catalog/` کې دي.
enum AppLocale {
  ps('ps', 'پښتو', TextDirection.rtl),
  fa('fa', 'دری', TextDirection.rtl),
  en('en', 'English', TextDirection.ltr),
  ar('ar', 'العربية', TextDirection.rtl);

  final String code;
  final String label;
  final TextDirection direction;
  const AppLocale(this.code, this.label, this.direction);

  static AppLocale fromCode(String c) =>
      AppLocale.values.firstWhere((l) => l.code == c, orElse: () => ps);
}

class S {
  final AppLocale locale;
  const S(this.locale);

  static S of(BuildContext context) => LocaleScope.of(context).strings;

  // ── عمومي ───────────────────────────────────────────────
  String get appName => tr('د ښوونځي مدیریت');
  String get next => trAs('ګام', 'بل');
  String get back => tr('شاته');
  String get finish => trAs('ګام', 'پای');
  String get save => tr('ثبت');
  String get cancel => tr('لغوه');
  String get browse => tr('وګوره…');
  String get search => tr('لټون');
  String get retry => tr('بیا هڅه');
  String get loading => tr('بارېږي…');

  // ── ویزارډ ──────────────────────────────────────────────
  String get welcome => tr('ښه راغلاست');
  String get welcomeSub => tr('د پیل لپاره څو ګامونه — بیا سیسټم چمتو دی.');
  String get chooseLanguage => tr('ژبه غوره کړئ');

  String get stepDatabase => tr('د ډیټابیس ځای');
  String get stepDatabaseSub => tr(
    'ټول معلومات په یوه فایل کې ساتل کېږي. هغه ډرایو وټاکئ چې تل شتون ولري.',
  );
  String get createNew => tr('نوی ډیټابیس جوړ کړه');
  String get openExisting => tr('موجود ډیټابیس پرانیزه');
  String get selectedFolder => tr('ټاکل شوې پوښۍ');
  String get freeSpace => tr('پاتې ځای');

  String get stepSchool => tr('د ښوونځي پېژندنه');
  String get schoolName => tr('نوم');
  String get schoolKind => tr('ډول');
  String get kindSchool => tr('ښوونځی');
  String get kindMadrasa => tr('مدرسه');
  String get kindBoth => tr('دواړه');
  String get address => tr('پته');
  String get phone => tr('تلیفون');
  String get calendar => tr('تقویم');
  String get calJalali => tr('هجري شمسي');
  String get calGregorian => tr('میلادي');
  String get dayStart => tr('د درس پیل');
  String get dayEnd => tr('د درس پای');
  String get lateAfter => tr('له څو دقیقو وروسته ناوخته');

  String get stepAdmin => tr('د مدیر حساب');
  String get fullName => tr('بشپړ نوم');
  String get username => tr('کارن نوم');
  String get password => tr('پاسورډ');
  String get passwordAgain => tr('پاسورډ بیا ولیکئ');

  String get setupDone => tr('چمتو دی');
  String get setupDoneSub => tr('سیسټم جوړ شو. اوس کولی شئ ننوځئ.');

  // ── ننوتل ───────────────────────────────────────────────
  String get signIn => tr('ننوتل');
  String get signOut => tr('وتل');
  String get wrongCredentials => tr('کارن نوم یا پاسورډ سم نه دی.');
  String get accountLocked =>
      tr('حساب د ډېرو ناسمو هڅو له امله بند دی. لږ وروسته بیا هڅه وکړئ.');

  // ── سایډبار ─────────────────────────────────────────────
  String get dashboard => tr('ډاشبورډ');
  String get grpAcademic => tr('اکاډمیک');
  String get grpAdmin => tr('اداري');
  String get grpFinance => tr('مالي');
  String get grpSystem => tr('سیسټم');

  String get students => tr('شاګردان');
  String get attendance => tr('حاضري');
  String get leaveRequests => tr('اجازت نامې');
  String get exams => tr('ازموینې');
  String get timetable => tr('مهالویش');
  String get classes => tr('ټولګي');
  String get teachers => tr('استادان');
  String get staff => tr('کارمندان');
  String get fees => tr('فیس');
  String get payroll => tr('معاشات');
  String get reports => tr('رپوټونه');
  String get messages => tr('پیغامونه');
  String get idCards => tr('آی‌ډي کارتونه');
  String get users => tr('کاروونکي');
  String get settings => tr('تنظیمات');

  // ── ډاشبورډ ─────────────────────────────────────────────
  String get totalStudents => tr('ټول شاګردان');
  String get presentToday => tr('نن حاضر');
  String get absentToday => tr('نن غیرحاضر');
  String get feesCollected => tr('راټول فیس');
  String get weeklyAttendance => tr('د اونۍ حاضري');
  String get needsAttention => tr('د پاملرنې لیست');
  String get quickActions => tr('ژر لاسرسی');
  String get takeAttendance => tr('حاضري ونیسه');
  String get addStudent => tr('شاګرد زیات کړه');
  String get notifyParents => tr('والدینو ته خبر ورکړه');

  // ── تېروتنې ─────────────────────────────────────────────
  String get pathCannotCreate => tr('دا پوښۍ جوړه نه شوه. بل ځای وټاکئ.');
  String get pathNotWritable =>
      tr('په دې پوښۍ کې د لیکلو اجازه نشته. بل ځای وټاکئ.');
  String get fieldRequired => tr('دا خانه اړینه ده.');
  String get passwordTooShort => tr('پاسورډ باید لږ تر لږه ۸ توري ولري.');
  String get passwordMismatch => tr('دواړه پاسورډونه یو شان نه دي.');

  // ── فرعي سایډبار او نوې پاڼې ────────────────────────────
  String get subjects => tr('مضامین');
  String get newEnrolment => tr('نوې نوم لیکنه');
  String get attendanceTaking => tr('حاضري اخیستل');
  String get newSession => tr('د نوې حاضري جوړول');
  String get sessionSettings => tr('د حاضریانو تنظیمات');
  String get newLeave => tr('د اجازت نامې جوړول');

  String get examScheme => tr('د نمرو طرحه');
  String get questionPapers => tr('د سوالیه پاڼې جوړول');
  String get timetableSettings => tr('د مهالویش تنظیمات');
  String get settingsGeneral => tr('عمومي');
  String get settingsSchool => tr('ښوونځی');
  String get settingsDatabase => tr('ډیټابیس');
  String get settingsNetwork => tr('اړیکه');

  // ── ازموینې ───────────────────────────────────────────
  String get marks => tr('نمرې');
  String get enterMarks => tr('د نمرو ثبت');
  String get results => tr('پایلې');
  String get passed => tr('کامیاب');
  String get failed => tr('ناکام');
  String get sortByMarks => tr('د نمرو له مخې');
  String get sortByName => tr('د نوم له مخې');
  String get export => tr('اکسپورټ');
  String get print => tr('چاپ');
  String get weight => tr('وزن');

  // ── ګډ ────────────────────────────────────────────────
  String get edit => tr('سمون');
  String get delete => tr('ړنګول');
  String get add => tr('زیاتول');
  String get close => tr('بندول');
  String get filters => tr('فلټرونه');
  String get advancedFilters => tr('پرمختللي فلټرونه');
  String get clearFilters => tr('پاک کړه');
  String get all => tr('ټول');
  String get individual => tr('فردي');
  String get bulk => tr('ډله‌ییز');
  String get profile => tr('پروفایل');
  String get grade => tr('درجه/ټولګی');
  String get section => tr('بخش');
  String get province => tr('ولایت');
  String get district => tr('ولسوالۍ');
  String get village => tr('کلی / ناحیه');
  String get residency => tr('استوګنه');
  String get dayScholar => tr('نهاري');
  String get boarder => tr('لیلیه');
  String get photo => tr('انځور');
  String get fromFile => tr('له فایل څخه');
  String get fromCamera => tr('له کیمرې څخه');
  String get fingerprint => tr('د ګوتې نښه');
  String get incompleteProfile => tr('نیمګړی پروفایل');
  String get completeProfile => tr('بشپړ پروفایل');
  String get book => tr('کتاب');
  String get difficulty => tr('سختوالی');
  String get diffEasy => tr('اسان');
  String get diffMedium => tr('متوسط');
  String get diffHard => tr('سخت');
  String get capacity => tr('ظرفیت');
  String get viewRows => tr('کتاري بڼه');
  String get viewGrid => tr('ګریډ بڼه');
  String get present => tr('حاضر');
  String get absent => tr('غیرحاضر');
  String get late => tr('ناوخته');
  String get onLeave => tr('رخصت');
  String get unmarked => tr('نه دی ثبت شوی');
  String get live => tr('ژوندی');
  String get nothingHere => tr('دلته لا هېڅ نشته.');

  String errorFor(String key) => switch (key) {
    'pathCannotCreate' => pathCannotCreate,
    'pathNotWritable' => pathNotWritable,
    _ => key,
  };
}

/// ژبه ټول ونې ته رسوي.
class LocaleScope extends InheritedWidget {
  final AppLocale locale;
  final void Function(AppLocale) setLocale;

  const LocaleScope({
    super.key,
    required this.locale,
    required this.setLocale,
    required super.child,
  });

  S get strings => S(locale);

  static LocaleScope of(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<LocaleScope>();
    assert(s != null, 'LocaleScope د ونې په سر کې نشته');
    return s!;
  }

  @override
  bool updateShouldNotify(LocaleScope old) => old.locale != locale;
}
