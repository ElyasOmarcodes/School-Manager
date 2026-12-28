import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:school_link/school_link.dart' show Secret;

import 'core/config/app_config.dart';
import 'core/platform/app_window.dart';
import 'core/platform/background_mode.dart';
import 'core/platform/crash_log.dart';
import 'core/platform/system_bridge.dart';
import 'core/widgets/paper_press.dart';
import 'core/l10n/strings.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/calendars.dart';
import 'core/utils/clock.dart';
import 'data/db/backup.dart';
import 'data/db/database.dart';
import 'data/db/seed_names.dart';
import 'data/repositories/academic_repository.dart';
import 'data/repositories/attendance_repository.dart';
import 'data/repositories/attendance_session_repository.dart';
import 'data/repositories/card_repository.dart';
import 'data/repositories/cash_repository.dart';
import 'data/repositories/exam_repository.dart';
import 'data/repositories/fee_repository.dart';
import 'data/repositories/holiday_repository.dart';
import 'data/repositories/leave_repository.dart';
import 'data/repositories/message_repository.dart';
import 'data/repositories/notification_repository.dart';
import 'data/repositories/payroll_repository.dart';
import 'data/repositories/report_repository.dart';
import 'data/repositories/staff_attendance_repository.dart';
import 'data/repositories/staff_repository.dart';
import 'data/repositories/student_repository.dart';
import 'data/repositories/teacher_repository.dart';
import 'data/repositories/timetable_repository.dart';
import 'data/repositories/user_repository.dart';
import 'link/link_hub.dart';
import 'features/auth/auth_service.dart';
import 'features/auth/login_page.dart';
import 'features/setup/closing_page.dart';
import 'features/setup/places.dart';
import 'features/setup/recovery_page.dart';
import 'features/setup/setup_wizard.dart';
import 'features/shell/app_shell.dart';
import 'core/l10n/tr.dart';

/// د پروګرام حالتونه: ویزارډ ← ننوتل ← چوکاټ. `recovery` = ډیټابیس نشته یا
/// خراب دی؛ `closing` = وروستی بیک‌اپ اخیستل کېږي.
enum _Stage { loading, setup, recovery, login, ready, closing }

class SchoolManagerApp extends StatefulWidget {
  final ConfigStore store;
  final AppConfig initialConfig;

  /// `null` = کړکۍ نه اداره کوو (ازموینې).
  final AppWindow? window;
  final SystemBridge? system;

  /// د نوي ډیټابیس وړاندیز شوی ځای (`null` = له ویندوزه پوښتو).
  final Future<SetupPlaces?> Function()? places;

  /// له ویندوز سره پیل شوی — کړکۍ نه ښکاره کېږي، یوازې نښه.
  final bool startHidden;

  /// تېر ځل پروګرام سم نه و بند شوی (برېښنا تللې).
  final bool wasCut;

  const SchoolManagerApp({
    super.key,
    required this.store,
    required this.initialConfig,
    this.window,
    this.system,
    this.places,
    this.startHidden = false,
    this.wasCut = false,
  });

  @override
  State<SchoolManagerApp> createState() => _SchoolManagerAppState();
}

class _SchoolManagerAppState extends State<SchoolManagerApp> {
  late AppConfig _config = widget.initialConfig;
  late AppLocale _locale = AppLocale.fromCode(_config.locale);

  _Stage _stage = _Stage.loading;
  AppDatabase? _db;
  AuthService? _auth;
  Session? _session;
  String _schoolName = '';
  String? _logoPath;

  /// د کورونو له تلیفونونو سره اړیکه — په Wi‑Fi او په انټرنټ کې.
  ///
  /// **لومړی ځل يې مدیر چالانوي**، ځکه چې د شبکې پورټ نیسي او د ویندوز
  /// فایروال پوښتنه کوي — مدیر باید پوه شي ولې. وروسته پروګرام حالت یاد
  /// ساتي (`serverOn`) او پخپله يې چالانوي.
  LinkHub? _hub;

  /// ډیټابیس له بیک‌اپه راغلی — تلیفونونه باید هر څه له سره وګوري.
  bool _restored = false;

  /// کمپیوټر ښايي څو ورځې بند نه شي — نو نوې ورځ د ساعت له مخې نیسو.
  Timer? _backupTimer;
  Timer? _dayTimer;
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _navigator = GlobalKey<NavigatorState>();

  late final SystemBridge _system = widget.system ?? SystemBridge();
  BackgroundMode? _background;
  DatabaseTrouble _trouble = DatabaseTrouble.missing;

  /// په دې شمېر پاڼې له سره جوړېږي — کله چې نېټه واوړي.
  int _epoch = 0;
  DateTime _day = DateUtils.dateOnly(appNow());
  DateTime _lastInput = appNow();

  @override
  void initState() {
    super.initState();
    appLocale = _locale;
    _boot(first: true);
    _backupTimer = Timer.periodic(
      const Duration(hours: 1),
      (_) => unawaited(_dailyBackup()),
    );
    _dayTimer = Timer.periodic(const Duration(minutes: 1), (_) => _checkDay());
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    if (widget.window case final window?) {
      _background = BackgroundMode(
        window: window,
        system: _system,
        navigator: _navigator,
        config: () => _config,
        saveConfig: _saveConfig,
        backupNow: _backupFromTray,
        shutdown: _shutdown,
        onReturn: _onReturn,
        onResumed: () => unawaited(_onResumed()),
        onEnding: _onEnding,
      )..start(startHidden: widget.startHidden);
    }
  }

  void _onPointer(PointerEvent _) => _lastInput = appNow();

  bool _onKey(KeyEvent _) {
    _lastInput = appNow();
    return false;
  }

  Future<void> _saveConfig(AppConfig cfg) async {
    await widget.store.save(cfg);
    if (mounted) setState(() => _config = cfg);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _background?.dispose();
    _backupTimer?.cancel();
    _dayTimer?.cancel();
    _hub?.dispose();
    _db?.close();
    super.dispose();
  }

  ThemeMode get _themeMode => switch (_config.themeMode) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  /// پیل: که تنظیمات بشپړ وي او ډیټابیس روغ وي، ننوتلو ته ځو. که ډیټابیس
  /// نه وي (USB ایستل شوی) یا خراب وي، د ژغورلو پاڼې ته — هېڅکله بېرته
  /// «نوی ښوونځی» ته، ځکه مدیر به ګومان کاوه چې هر څه ورک شول.
  Future<void> _boot({bool first = false}) async {
    if (_config.instance == null) {
      await _saveConfig(_config.copyWith(instance: Secret.id()));
    }
    final path = _config.databasePath;
    if (!_config.setupComplete || path == null) {
      setState(() => _stage = _Stage.setup);
      return;
    }
    if (!DatabaseFile.isValidSqlite(path)) {
      setState(() {
        _trouble = File(path).existsSync()
            ? DatabaseTrouble.damaged
            : DatabaseTrouble.missing;
        _stage = _Stage.recovery;
      });
      return;
    }
    try {
      await _openDatabase(path);
    } on Object catch (e, st) {
      CrashLog.current?.write('open database: $e', st);
      final db = _db;
      _db = null;
      await db?.close();
      if (!mounted) return;
      setState(() {
        _trouble = DatabaseTrouble.damaged;
        _stage = _Stage.recovery;
      });
      return;
    }
    await _resumeHub();
    if (!mounted) return;
    setState(() => _stage = _Stage.login);
    unawaited(_dailyBackup());
    if (first && widget.wasCut) {
      _tell(
        tr(
          'تېر ځل پروګرام ناڅاپي بند شوی و (ښايي برېښنا تللې وه). ډیټابیس وکتل شو — روغ دی.',
        ),
        AppColors.success,
      );
    }
  }

  void _tell(String text, Color color) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _messenger.currentState?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 560,
          duration: const Duration(seconds: 7),
          backgroundColor: color,
          content: Text(text),
        ),
      ),
    );
  }

  /// د ژغورلو پاڼې هر کار: [fix] ستونزه راګرځوي، یا `null` که سم شو.
  Future<bool> _recover(Future<String?> Function() fix) async {
    final problem = await fix();
    if (!mounted) return false;
    if (problem != null) {
      if (problem.isNotEmpty) _tell(problem, AppColors.danger);
      return false;
    }
    setState(() => _stage = _Stage.loading);
    await _boot();
    if (_stage == _Stage.login) {
      _tell(tr('ډیټابیس بېرته روغ دی — ننوځئ.'), AppColors.success);
    }
    return true;
  }

  Future<String?> _recoverFromBackup(String backup) async {
    var target = _config.databasePath!;
    if (!Directory(p.dirname(target)).existsSync()) {
      // زوړ ډرایو نشته — د دې کمپیوټر خپلې پوښۍ ته.
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'School Manager'));
      await dir.create(recursive: true);
      target = p.join(dir.path, DatabaseFile.fileName);
    }
    final r = await DatabaseBackup.restore(
      backupPath: backup,
      databasePath: target,
    );
    if (r is RestoreFailed) return r.reason;
    _restored = true;
    await _saveConfig(_config.copyWith(databasePath: target));
    return null;
  }

  // ── بندول، شا ته کار، خوب ───────────────────────────────

  /// وروستی کار: د نن بیک‌اپ، بیا سرور او ډیټابیس سم تړل.
  Future<void> _shutdown() async {
    if (mounted) setState(() => _stage = _Stage.closing);
    // چې پاڼې پوښتنې پرېږدي؛ پټه کړکۍ نوی چوکاټ نه رسموي، نو نه یې انتظار.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    try {
      await _dailyBackup().timeout(const Duration(seconds: 30));
    } on TimeoutException {
      // USB ورو دی: بندېدل دې پرې نه درېږي؛ سبا به بیا هڅه کېږي.
    }
    final session = _session;
    if (session != null) await _auth?.signOut(session);
    _session = null;
    await _closeHub();
    final db = _db;
    _db = null;
    await db?.close();
    widget.store.endSync();
  }

  /// ویندوز بندېږي: څو ثانیې وخت لرو. هر ثبت لا دمخه پر ډیسک دی.
  void _onEnding() {
    widget.store.endSync();
    unawaited(_hub?.stop());
    unawaited(_db?.close());
  }

  /// کمپیوټر له خوبه پاڅېد: شبکه ښايي بله وي او سرور مړ.
  Future<void> _onResumed() async {
    unawaited(_hub?.wakeUp());
    _checkDay();
    unawaited(_dailyBackup());
  }

  /// لس دقیقې پټ پاتې شوی = ښايي بل څوک مخې ته ناست وي.
  static const _lockAfter = Duration(minutes: 10);

  void _onReturn(Duration away) {
    if (away >= _lockAfter && _stage == _Stage.ready) unawaited(_signOut());
    _checkDay();
  }

  /// پروګرام څو ورځې نه بندېږي؛ «نن» باید ورسره واوړي — خو نه د چا د
  /// کار په منځ کې.
  void _checkDay() {
    final now = appNow();
    final today = DateUtils.dateOnly(now);
    if (today == _day) return;
    final idle = now.difference(_lastInput) > _lockAfter;
    if (!idle && !(_background?.hidden ?? false)) return;
    setState(() {
      _day = today;
      _epoch++;
    });
    unawaited(_dailyBackup());
  }

  Future<String> _backupFromTray() async {
    final db = _db, path = _config.databasePath, dir = _config.backupPath;
    if (db == null || path == null) return tr('ډیټابیس لا نه دی پرانیستل شوی.');
    if (dir == null) return tr('لومړی د بیک‌اپ ځای وټاکئ.');
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: path,
      targetDir: dir,
    );
    if (r is BackupFailed) return tr('بیک‌اپ ونه شو: {0}', [r.reason]);
    await DatabaseBackup.prune(dir);
    return tr('بیک‌اپ واخیستل شو — ټول معلومات خوندي دي.');
  }

  /// که پورټ نیول شوی وي یا انټرنټ نه وي، پروګرام دې پرې نه دروي — حالت
  /// د «والدین او موبایل» په پاڼه کې ښکاري.
  Future<void> _resumeHub() async {
    final restored = _restored;
    if (!_config.serverOn) {
      // بنده ده، خو چې کله چالانه شي، باید پوه شي.
      if (restored) await _hub?.mailbox.restamp();
      _restored = false;
      return;
    }
    try {
      await _hub?.start(restored: restored);
      _restored = false;
    } on Object catch (e, st) {
      CrashLog.current?.write('phone link: $e', st);
    }
  }

  Future<void> _closeHub() async {
    final hub = _hub;
    _hub = null;
    await hub?.stop();
    hub?.dispose();
  }

  /// ورځنی بیک‌اپ. ناکامي پروګرام نه دروي: ډاشبورډ د زاړه بیک‌اپ
  /// خبرداری ورکوي.
  Future<void> _dailyBackup() async {
    final db = _db, path = _config.databasePath, dir = _config.backupPath;
    if (db == null || path == null || dir == null) return;
    try {
      final r = await DatabaseBackup.daily(
        db: db,
        databasePath: path,
        targetDir: dir,
      );
      if (r is BackupFailed) debugPrint('ورځنی بیک‌اپ: ${r.reason}');
    } on Object catch (e) {
      debugPrint('ورځنی بیک‌اپ: $e');
    }
  }

  /// **ډیټابیس بدلول، پداسې حال کې چې پروګرام روان دی** — یا له بیک‌اپه
  /// بېرته راوستل ([backup])، یا بل فایل پرانیستل ([open]).
  ///
  /// لومړی ټولې پاڼې لرې کېږي، بیا سرور او ډیټابیس تړل کېږي، بیا فایل
  /// بدلېږي. په پای کې کارن بیا ننوځي: کاروونکي هم د نوي فایل دي. که
  /// هر څه ناکام شي، زوړ ډیټابیس بېرته پرانیستل کېږي.
  Future<void> _swapDatabase({String? backup, String? open}) async {
    final old = _config.databasePath!;
    final by = _session;
    setState(() => _stage = _Stage.loading);
    // که کمپیوټر همدا شېبه بندېږي، ویندوز دې د فایل بدلېدو ته انتظار وکړي.
    await _system.busy(tr('ډیټابیس بدلېږي — یوه شېبه'));
    await WidgetsBinding.instance.endOfFrame;
    // هغه پوښتنې چې لا روانې دي، پای ته ورسېږي.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (by != null) await _auth?.signOut(by);
    _session = null;
    await _closeHub();
    final db = _db;
    _db = null;
    await db?.close();

    String? problem, safety;
    var target = old;
    if (backup != null) {
      final r = await DatabaseBackup.restore(
        backupPath: backup,
        databasePath: old,
      );
      if (r is RestoreFailed) problem = r.reason;
      if (r is RestoreOk) safety = r.safetyCopy;
    } else if (open != null) {
      problem = DatabaseBackup.problemOf(open);
      if (problem == null) target = open;
    }

    try {
      await _openDatabase(target);
    } on Object catch (e) {
      debugPrint('ډیټابیس پرانیستل نه شو: $e');
      problem = tr('فایل پرانیستل نه شو — ښايي خراب وي');
      await _db?.close();
      // بېرته راوستل شوی فایل د اوسني پر ځای ناست دی — زوړ بېرته ږدو.
      if (safety != null) {
        await DatabaseBackup.undoRestore(safetyCopy: safety, databasePath: old);
      }
      target = old;
      await _openDatabase(old);
    }
    if (target != old) {
      final cfg = _config.copyWith(databasePath: target);
      await widget.store.save(cfg);
      _config = cfg;
    }
    if (problem == null && backup != null) {
      await _db!
          .into(_db!.auditLogs)
          .insert(
            AuditLogsCompanion.insert(
              userName: Value(by?.fullName),
              action: 'restore',
              entity: 'database',
            ),
          );
    }
    await _system.busy(null);
    _restored = problem == null;
    await _resumeHub();
    if (!mounted) return;
    setState(() => _stage = _Stage.login);
    _messenger.currentState?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 560,
        duration: const Duration(seconds: 6),
        backgroundColor: problem == null ? AppColors.success : AppColors.danger,
        content: Text(
          problem != null
              ? tr('{0} — اوسنی ډیټابیس لاس نه دی خوړلی.', [problem])
              : backup != null
              ? tr('بیک‌اپ بېرته راوستل شو — اوس بیا ننوځئ.')
              : tr('ډیټابیس پرانیستل شو — د همدې ښوونځي په حساب ننوځئ.'),
        ),
      ),
    );
  }

  Future<void> _openDatabase(String path) async {
    // نوې نسخه جدولونه بدلوي — مخکې يې یوه کاپي.
    await DatabaseBackup.beforeUpgrade(path);
    final db = _db = AppDatabase.atPath(path);
    final school = await db.select(db.schools).getSingleOrNull();
    _auth = AuthService(db);
    _schoolName = school?.name ?? '';
    await DatabaseBackup.relinkPhotos(db, path);
    _logoPath = (await db.select(db.schools).getSingleOrNull())?.logoPath;
    await _prepare(db, path);
  }

  /// تلوالې کینډۍ او نومونه کېږدي، او اړیکه جوړوي (چالانول يې د `_boot`
  /// کار دی).
  Future<void> _prepare(AppDatabase db, String path) async {
    // لومړی د موجودو نومونو ژبه — که نه، تلواله به په دوو ژبو دوه ځله وي.
    await SeedNames.sync(db, _locale);
    await MessageRepository(db).ensureDefaultTemplates();
    // مضمونونه او درسي ساعتونه — د مهالویش او ازموینو مخکې شرط.
    await AcademicRepository(db).seedDefaultSubjects();
    await TimetableRepository(db).seedDefaultSlots();
    await FeeRepository(db).seedDefaultTypes();
    await CashRepository(db).seedCategories();
    // لږ تر لږه یوه د حاضرۍ ناسته — «د ورځې حاضري».
    await AttendanceSessionRepository(db).seedDefault();
    // د افغانستان عام رخصتۍ — یو وړاندیز، چې کلیز تش نه وي.
    await HolidayRepository(db).seedDefaults();
    // د کارتونو مسلکي تلوالې کینډۍ — زړې ساده کینډۍ لرې کوي.
    await CardRepository(db).ensureDefaultTemplates();
    // هر کس ته QR کلید — پرته له هغه کارت يې د سکینر وړ نه دی.
    await CardRepository(db).backfillQrSecrets();
    _hub = LinkHub(db: db, instance: _config.instance!, now: appNow)
      ..databaseFolder = p.dirname(path);
  }

  /// د ویزارډ پای — ډیټابیس جوړوي، ښوونځی ثبتوي، مدیر جوړوي. د ژغورنې کوډ
  /// راګرځوي؛ `null` = موجود ډیټابیس و، کاروونکي يې شته.
  Future<String?> _completeSetup(SetupResult r) async {
    await Directory(p.dirname(r.databasePath)).create(recursive: true);
    if (r.openedExisting) await DatabaseBackup.beforeUpgrade(r.databasePath);
    final db = AppDatabase.atPath(r.databasePath);
    // لومړی لوستل، چې migrations وځغلي او جدولونه جوړ شي.
    var school = await db.select(db.schools).getSingleOrNull();

    if (school == null) {
      await db
          .into(db.schools)
          .insert(
            SchoolsCompanion.insert(
              name: r.schoolName,
              namesLocale: Value(_locale.code),
              kind: Value(r.schoolKind),
              address: Value(r.address),
              phone: Value(r.phone),
              dayStart: Value(r.dayStart),
              dayEnd: Value(r.dayEnd),
              lateAfterMinutes: Value(r.lateAfterMinutes),
            ),
          );
      school = await db.select(db.schools).getSingleOrNull();
    }

    // تلواله ټولګي (۱–۱۲، هر یو دوه بخشونه) او روان کال جوړوو.
    // پرته له دې به نوی ښوونځی د داخلې پاڼه پرانیزي او هېڅ ټولګی
    // ونه ویني. له تنظیماتو څخه بدلېدی شي.
    //
    // **مدرسه بېل جوړښت اخلي.** د پوهنې وزارت نصاب صنفونه نه لري،
    // درجې لري — او د هرې درجې خپل کتابونه. که د مکتب دوولس ټولګي
    // ورته جوړ شوي وای، مدیر به يې ټول ړنګول او له سره لیکل.
    //
    // **درسي کال د ټاکل شوي کلیز کال دی** — «۱۴۰۵»، له ۱ حمل تر پای
    // د حوت. پخوا تل میلادي و، نو مدیر به «۲۰۲۶» لیدل او نه پوهېده چې
    // کوم کال دی.
    final now = DateTime.now();
    final cal = AppCalendar(
      system: calendarOf(r.calendar),
      locale: AppLocale.en,
    );
    final year = cal.parts(now).year;
    final madrasa = r.schoolKind == 'madrasa' || r.schoolKind == 'both';
    await SeedNames.sync(db, _locale);
    await AcademicRepository(db).seedDefaults(
      yearLabel: '$year',
      startsOn: cal.toGregorian(year, 1, 1),
      endsOn: cal.toGregorian(year + 1, 1, 1).subtract(const Duration(days: 1)),
      madrasa: madrasa,
    );

    final auth = AuthService(db);
    // که موجود ډیټابیس پرانیستل شوی وي، مدیر لا شته — دوه ځله يې نه جوړوو.
    final existing = await db.select(db.appUsers).get();
    String? code;
    if (existing.isEmpty) {
      await auth.createUser(
        username: r.adminUsername,
        fullName: r.adminFullName,
        password: r.adminPassword,
        role: 'admin',
      );
      code = await auth.newRecoveryCode(byName: r.adminFullName);
    }

    // ورځنی بیک‌اپ له لومړۍ ورځې. که پوښۍ جوړه نشي (USB ایستل شوی)،
    // ډاشبورډ يې خبرداری ورکوي.
    var backup = r.backupPath;
    try {
      if (backup != null) await Directory(backup).create(recursive: true);
    } on FileSystemException {
      backup = null;
    }

    final cfg = _config.copyWith(
      databasePath: r.databasePath,
      backupPath: backup,
      calendar: r.calendar,
      locale: _locale.code,
      setupComplete: true,
      lastUser: existing.isEmpty
          ? r.adminUsername
          : (existing.where((u) => u.role == 'admin').firstOrNull ??
                    existing.first)
                .username,
    );
    await widget.store.save(cfg);

    _schoolName = school?.name ?? r.schoolName;
    await DatabaseBackup.relinkPhotos(db, r.databasePath);
    _logoPath = (await db.select(db.schools).getSingleOrNull())?.logoPath;
    await _prepare(db, r.databasePath);

    if (mounted) {
      setState(() {
        _config = cfg;
        _db = db;
        _auth = auth;
      });
    }
    return code;
  }

  /// ژبه — سمدلاسه، بې له بیا پیلولو. تلواله نومونه (د فیس ډولونه،
  /// مضامین…) او د کارتونو متن هم ورسره بدلېږي، ځکه چې چاپ او موبایل
  /// يې نېغ له ډیټابیسه لولي.
  Future<void> _setLocale(AppLocale l) async {
    if (l == _locale) return;
    appLocale = l;
    if (_db case final db?) {
      await SeedNames.sync(db, l);
      await CardRepository(db).ensureDefaultTemplates();
    }
    if (!mounted) return;
    setState(() {
      _locale = l;
      _config = _config.copyWith(locale: l.code);
    });
    // ساتل وروسته: پر ورو ډیسک دې کلیک سمدلاسه ځواب ورکړي.
    await widget.store.save(_config);
    await _background?.refresh();
  }

  Future<void> _setTheme(ThemeMode m) async {
    final cfg = _config.copyWith(
      themeMode: switch (m) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      },
    );
    setState(() => _config = cfg);
    await widget.store.save(cfg);
  }

  void _onSignedIn(Session s) {
    final cfg = _config.copyWith(lastUser: s.username);
    setState(() {
      _config = cfg;
      _session = s;
      _stage = _Stage.ready;
    });
    unawaited(widget.store.save(cfg));
  }

  Future<void> _signOut() async {
    final s = _session;
    if (s != null) await _auth?.signOut(s);
    if (!mounted) return;
    setState(() {
      _session = null;
      _stage = _Stage.login;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LocaleScope(
      locale: _locale,
      setLocale: _setLocale,
      child: MaterialApp(
        title: 'School Manager',
        scaffoldMessengerKey: _messenger,
        navigatorKey: _navigator,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(Brightness.light),
        darkTheme: AppTheme.build(Brightness.dark),
        themeMode: _themeMode,
        // **نرمه پاڼه ټوله ونه رانغاړي** — دیالوګونه، منوګانې او
        // ټول اورلې يې هم پکې دي، ځکه چې `builder` د Navigator له
        // پاسه دی. که یوازې د پاڼې شاوخوا وای، یو دیالوګ به «سخت»
        // احساس شوی و.
        // **تقویم د ونې پر سر ولاړ دی** — نو هره پاڼه يې پرته له
        // دې چې ورکړل شي، پېژني. یو تنظیم چې باید هرځای پلې شي،
        // باید هرځای پخپله ولاړ وي — نه دا چې هره پاڼه يې بیا
        // بیا واخلي او یو ځای يې هېر شي.
        builder: (context, child) => CalendarScope(
          system: activeCalendarSystem = calendarOf(_config.calendar),
          child: Directionality(
            textDirection: _locale.direction,
            child: PaperSurface(child: child!),
          ),
        ),
        home: Builder(builder: (context) => _buildStage()),
      ),
    );
  }

  Widget _buildStage() => switch (_stage) {
    _Stage.loading => const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    ),
    _Stage.setup => SetupWizard(
      config: _config,
      places: widget.places ?? () => SetupPlaces.suggest(_system),
      onComplete: _completeSetup,
      onDone: () => setState(() => _stage = _Stage.login),
      themeMode: _themeMode,
      onThemeChanged: _setTheme,
    ),
    _Stage.closing => const ClosingPage(),
    _Stage.recovery => RecoveryPage(
      key: ValueKey(_trouble),
      databasePath: _config.databasePath!,
      backupPath: _config.backupPath,
      trouble: _trouble,
      onRetry: () => _recover(() async => null),
      onRepair: () => _recover(
        () async =>
            await DatabaseBackup.repair(_config.databasePath!) ? null : '',
      ),
      onRestore: (b) => _recover(() => _recoverFromBackup(b)),
      onOpen: (f) => _recover(() async {
        await _saveConfig(_config.copyWith(databasePath: f));
        return null;
      }),
      onStartOver: () => setState(() => _stage = _Stage.setup),
    ),
    _Stage.login => LoginPage(
      auth: _auth!,
      schoolName: _schoolName,
      logoPath: _logoPath,
      lastUser: _config.lastUser,
      onSignedIn: _onSignedIn,
      themeMode: _themeMode,
      onThemeChanged: _setTheme,
    ),
    _Stage.ready => AppShell(
      key: ValueKey(_epoch),
      system: _system,
      session: _session!,
      schoolName: _schoolName,
      studentRepo: StudentRepository(_db!),
      academicRepo: AcademicRepository(_db!),
      teacherRepo: TeacherRepository(_db!),
      attendanceRepo: AttendanceRepository(_db!),
      leaveRepo: LeaveRepository(_db!),
      messageRepo: MessageRepository(_db!),
      notificationRepo: NotificationRepository(_db!),
      timetableRepo: TimetableRepository(_db!),
      examRepo: ExamRepository(_db!),
      staffRepo: StaffRepository(_db!),
      feeRepo: FeeRepository(_db!),
      payrollRepo: PayrollRepository(_db!),
      userRepo: UserRepository(_db!),
      reportRepo: ReportRepository(_db!),
      sessionRepo: AttendanceSessionRepository(_db!),
      staffAttendanceRepo: StaffAttendanceRepository(_db!),
      onSchoolChanged: () async {
        final school = await _db!.select(_db!.schools).getSingleOrNull();
        if (!mounted) return;
        setState(() {
          _schoolName = school?.name ?? _schoolName;
          _logoPath = school?.logoPath;
        });
      },
      hub: _hub,
      db: _db,
      config: _config,
      onConfigChanged: (c) async {
        await widget.store.save(c);
        if (mounted) setState(() => _config = c);
      },
      onRestore: (path) => _swapDatabase(backup: path),
      onOpenDatabase: (path) => _swapDatabase(open: path),
      themeMode: _themeMode,
      onThemeChanged: _setTheme,
      onSignOut: _signOut,
    ),
  };
}
