import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import 'core/config/app_config.dart';
import 'core/widgets/paper_press.dart';
import 'core/l10n/strings.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/calendars.dart';
import 'data/db/backup.dart';
import 'data/db/database.dart';
import 'data/db/seed_names.dart';
import 'data/repositories/academic_repository.dart';
import 'data/repositories/attendance_repository.dart';
import 'data/repositories/attendance_session_repository.dart';
import 'data/repositories/card_repository.dart';
import 'data/repositories/cash_repository.dart';
import 'data/repositories/device_repository.dart';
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
import 'server/api_router.dart';
import 'server/local_server.dart';
import 'features/auth/auth_service.dart';
import 'features/auth/login_page.dart';
import 'features/setup/setup_wizard.dart';
import 'features/shell/app_shell.dart';
import 'core/l10n/tr.dart';

/// د پروګرام درې حالته: ویزارډ ← ننوتل ← چوکاټ.
enum _Stage { loading, setup, login, ready }

class SchoolManagerApp extends StatefulWidget {
  final ConfigStore store;
  final AppConfig initialConfig;

  const SchoolManagerApp({
    super.key,
    required this.store,
    required this.initialConfig,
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

  /// د ښوونځي محلي سرور — د موبایل اپ لپاره.
  ///
  /// **لومړی ځل يې مدیر چالانوي**، ځکه چې سرور د شبکې پورټ نیسي او د
  /// ویندوز فایروال پوښتنه کوي — مدیر باید پوه شي ولې. وروسته
  /// پروګرام حالت یاد ساتي (`serverOn`) او پخپله يې چالانوي.
  LocalServer? _server;

  /// کمپیوټر ښايي څو ورځې بند نه شي — نو نوې ورځ د ساعت له مخې نیسو.
  Timer? _backupTimer;
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    appLocale = _locale;
    _boot();
    _backupTimer = Timer.periodic(
      const Duration(hours: 1),
      (_) => unawaited(_dailyBackup()),
    );
  }

  @override
  void dispose() {
    _backupTimer?.cancel();
    _server?.stop();
    _db?.close();
    super.dispose();
  }

  ThemeMode get _themeMode => switch (_config.themeMode) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  /// پیل: که تنظیمات بشپړ وي او ډیټابیس شتون ولري، ننوتلو ته ځو.
  /// که ډیټابیس نه وي (مثلاً USB ایستل شوی)، بېرته ویزارډ ته.
  Future<void> _boot() async {
    final path = _config.databasePath;

    if (!_config.setupComplete || path == null) {
      setState(() => _stage = _Stage.setup);
      return;
    }

    if (!DatabaseFile.isValidSqlite(path)) {
      // مسیر ورک دی — کارن باید بیا وټاکي، خو تنظیمات نه ورکېږي.
      setState(() => _stage = _Stage.setup);
      return;
    }

    await _openDatabase(path);
    await _resumeServer();
    if (!mounted) return;
    setState(() => _stage = _Stage.login);
    unawaited(_dailyBackup());
  }

  Future<void> _resumeServer() async {
    if (!_config.serverOn) return;
    // که پورټ نیول شوی وي، پروګرام دې پرې نه دروي — «اړیکه» پاڼه
    // حالت ښیي او تڼۍ هلته ده.
    try {
      await _server?.start();
    } on Object catch (e) {
      debugPrint('سرور ونه چالانېد: $e');
    }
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
    await WidgetsBinding.instance.endOfFrame;
    // هغه پوښتنې چې لا روانې دي، پای ته ورسېږي.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (by != null) await _auth?.signOut(by);
    _session = null;
    await _server?.stop();
    _server = null;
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
    await _resumeServer();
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
    final db = _db = AppDatabase.atPath(path);
    final school = await db.select(db.schools).getSingleOrNull();
    _auth = AuthService(db);
    _schoolName = school?.name ?? '';
    await DatabaseBackup.relinkPhotos(db, path);
    await _prepareServer(db);
  }

  /// سرور جوړوي (چالانول يې د `_boot` کار دی) او تلوالې کینډۍ کېږدي.
  Future<void> _prepareServer(AppDatabase db) async {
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
    _server = LocalServer(ApiDeps.of(db, schoolName: () => _schoolName));
  }

  /// د ویزارډ پای — ډیټابیس جوړوي، ښوونځی ثبتوي، مدیر جوړوي.
  Future<void> _completeSetup(SetupResult r) async {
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
    if (existing.isEmpty) {
      await auth.createUser(
        username: r.adminUsername,
        fullName: r.adminFullName,
        password: r.adminPassword,
        role: 'admin',
      );
    }

    final cfg = _config.copyWith(
      databasePath: r.databasePath,
      calendar: r.calendar,
      locale: _locale.code,
      setupComplete: true,
    );
    await widget.store.save(cfg);

    _schoolName = school?.name ?? r.schoolName;
    await DatabaseBackup.relinkPhotos(db, r.databasePath);
    await _prepareServer(db);

    if (!mounted) return;
    setState(() {
      _config = cfg;
      _db = db;
      _auth = auth;
      _stage = _Stage.login;
    });
  }

  /// ژبه — سمدلاسه، بې له بیا پیلولو. تلواله نومونه (د فیس ډولونه،
  /// مضامین…) او د کارتونو متن هم ورسره بدلېږي، ځکه چې چاپ او موبایل
  /// يې نېغ له ډیټابیسه لولي.
  Future<void> _setLocale(AppLocale l) async {
    if (l == _locale) return;
    final cfg = _config.copyWith(locale: l.code);
    await widget.store.save(cfg);
    appLocale = l;
    if (_db case final db?) {
      await SeedNames.sync(db, l);
      await CardRepository(db).ensureDefaultTemplates();
    }
    if (!mounted) return;
    setState(() {
      _locale = l;
      _config = cfg;
    });
  }

  Future<void> _setTheme(ThemeMode m) async {
    final cfg = _config.copyWith(
      themeMode: switch (m) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      },
    );
    await widget.store.save(cfg);
    if (!mounted) return;
    setState(() => _config = cfg);
  }

  void _onSignedIn(Session s) {
    setState(() {
      _session = s;
      _stage = _Stage.ready;
    });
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
      onLocaleChanged: _setLocale,
      onComplete: _completeSetup,
    ),
    _Stage.login => LoginPage(
      auth: _auth!,
      schoolName: _schoolName,
      onSignedIn: _onSignedIn,
    ),
    _Stage.ready => AppShell(
      session: _session!,
      schoolName: _schoolName,
      studentRepo: StudentRepository(_db!),
      academicRepo: AcademicRepository(_db!),
      teacherRepo: TeacherRepository(_db!),
      attendanceRepo: AttendanceRepository(_db!),
      leaveRepo: LeaveRepository(_db!),
      messageRepo: MessageRepository(_db!),
      notificationRepo: NotificationRepository(_db!),
      deviceRepo: DeviceRepository(_db!),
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
        setState(() => _schoolName = school?.name ?? _schoolName);
      },
      server: _server,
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
