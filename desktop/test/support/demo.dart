import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/link/link_hub.dart';
import 'package:school_manager/core/config/app_config.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/platform/system_bridge.dart';
import 'package:school_manager/core/theme/app_theme.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/core/utils/clock.dart';
import 'package:school_manager/core/l10n/tr.dart';
import 'package:school_manager/data/db/backup.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/db/seed_names.dart';
import 'package:school_manager/data/repositories/card_repository.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/attendance_repository.dart';
import 'package:school_manager/data/repositories/attendance_session_repository.dart';
import 'package:school_manager/data/repositories/exam_repository.dart';
import 'package:school_manager/data/repositories/fee_repository.dart';
import 'package:school_manager/data/repositories/leave_repository.dart';
import 'package:school_manager/data/repositories/message_repository.dart';
import 'package:school_manager/data/repositories/notification_repository.dart';
import 'package:school_manager/data/repositories/payroll_repository.dart';
import 'package:school_manager/data/repositories/report_repository.dart';
import 'package:school_manager/data/repositories/staff_attendance_repository.dart';
import 'package:school_manager/data/repositories/staff_repository.dart';
import 'package:school_manager/data/repositories/student_repository.dart';
import 'package:school_manager/data/repositories/teacher_repository.dart';
import 'package:school_manager/data/repositories/timetable_repository.dart';
import 'package:school_manager/data/repositories/user_repository.dart';
import 'package:school_manager/features/auth/auth_service.dart';
import 'package:school_manager/features/shell/app_shell.dart';

import '../../tool/make_demo_db.dart' show buildDemo;
import 'shoot.dart';
import 'demo_hub.dart';

/// د عکسونو «نن» — یکشنبه، ۲۰ ثور ۱۴۰۵، د سهار ۹:۳۰.
final demoToday = DateTime(2026, 5, 10, 9, 30);

final demoAdmin = Session(
  userId: 1,
  username: 'admin',
  fullName: 'مولوي عبدالرحمن نوري',
  role: 'admin',
);

late File _master;

/// ډیمو یو ځل جوړېږي؛ هره ازموینه خپله کاپي اخلي.
Future<void> prepareDemo() async {
  await loadFonts();
  activeCalendarSystem = CalendarSystem.jalali;
  appClock = () => demoToday;
  final dir = Directory.systemTemp.createTempSync('sm-demo');
  _master = File('${dir.path}/master.db');
  final db = AppDatabase.atPath(_master.path);
  await buildDemo(db, demoToday);
  // د SQLite خپل `created_at` د کمپیوټر ساعت کاروي — په عکس کې به هره
  // ورځ بدلېده. راتلونکې نېټې بېرته «نن» ته راوړو.
  final now = demoToday.millisecondsSinceEpoch ~/ 1000;
  for (final t in db.allTables) {
    for (final c in t.$columns) {
      if (!const {
        'at',
        'created_at',
        'updated_at',
        'recorded_at',
        'entered_at',
        'paired_at',
      }.contains(c.name)) {
        continue;
      }
      await db.customStatement(
        'UPDATE "${t.actualTableName}" SET "${c.name}" = $now '
        'WHERE "${c.name}" > $now',
      );
    }
  }
  await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
  await db.close();
}

void disposeDemo() {
  appClock = DateTime.now;
  _master.parent.deleteSync(recursive: true);
}

/// د ډیمو کاپي چې تلواله نومونه يې په [locale] دي — لکه کله چې کارن په
/// تنظیماتو کې ژبه بدله کړي.
Future<void> translateDemo(AppLocale locale) async {
  final db = AppDatabase.atPath(_master.path);
  appLocale = locale;
  await SeedNames.sync(db, locale);
  await CardRepository(db).ensureDefaultTemplates();
  await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
  await db.close();
}

/// دوه بیک‌اپونه، لکه پر USB.
Directory demoBackups() {
  final dir = Directory('${_master.parent.path}/usb')..createSync();
  for (final stamp in ['20260510-081500', '20260509-081000']) {
    final f = File('${dir.path}/${DatabaseBackup.prefix}$stamp.db');
    if (!f.existsSync()) _master.copySync(f.path);
  }
  return dir;
}

int _n = 0;
AppDatabase openDemoFile() => AppDatabase.atPath(
  _master.copySync('${_master.parent.path}/${_n++}.db').path,
);

AppDatabase openDemo() {
  final db = openDemoFile();
  addTearDown(db.close);
  return db;
}

/// ټول چوکاټ — سایډبار، پورتنۍ کرښه، او ټاکل شوې پاڼه.
/// ویندوز په ازموینه کې: ډیسک روغ، نښه نشته. [drive] د خطر ازمویلو لپاره.
SystemBridge fakeWindows({Map<String, Object?>? drive, bool autostart = true}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    SystemBridge.channel,
    (call) async => switch (call.method) {
      'drive' => drive ?? {'root': 'D:\\', 'type': 3, 'free': 80 << 30},
      'autostart' => autostart,
      _ => true,
    },
  );
  return SystemBridge(supported: true);
}

Widget demoShell(
  AppDatabase db,
  String route, {
  Session? session,
  ThemeMode mode = ThemeMode.light,
  LinkHub? hub,
}) => AppShell(
  session: session ?? demoAdmin,
  schoolName: 'د دارالعلوم نور مدرسه',
  initialRoute: route,
  db: db,
  studentRepo: StudentRepository(db),
  academicRepo: AcademicRepository(db),
  teacherRepo: TeacherRepository(db),
  attendanceRepo: AttendanceRepository(db),
  leaveRepo: LeaveRepository(db),
  messageRepo: MessageRepository(db),
  notificationRepo: NotificationRepository(db),
  timetableRepo: TimetableRepository(db),
  examRepo: ExamRepository(db),
  staffRepo: StaffRepository(db),
  feeRepo: FeeRepository(db),
  payrollRepo: PayrollRepository(db),
  userRepo: UserRepository(db),
  reportRepo: ReportRepository(db),
  sessionRepo: AttendanceSessionRepository(db),
  staffAttendanceRepo: StaffAttendanceRepository(db),
  hub: hub ?? DemoHub(db),
  system: fakeWindows(),
  config: const AppConfig(
    databasePath: r'D:\Madrasa\school.db',
    setupComplete: true,
    onClose: CloseAction.background,
  ),
  themeMode: mode,
  onThemeChanged: (_) {},
  onSignOut: () {},
);

/// یوه پاڼه عکسوي. [act] = کېکاږل مخکې له عکسه.
Future<AppDatabase> shootRoute(
  WidgetTester tester,
  String name,
  String route, {
  Future<void> Function(WidgetTester)? act,
  Brightness brightness = Brightness.light,
  Session? session,
  AppDatabase? db,
}) async {
  final d = db ?? openDemo();
  await shoot(
    tester,
    name: name,
    brightness: brightness,
    // د ژوندۍ حاضرۍ نښه تل ټکنده ده — pumpAndSettle ورسره نه پای ته رسي.
    infiniteAnimation: true,
    settle: const Duration(milliseconds: 250),
    locale: AppLocale.ps,
    child: demoShell(
      d,
      route,
      session: session,
      mode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    ),
    after: act,
  );
  return d;
}

/// کېکاږل او د پاڼې د ارامېدو انتظار.
extension DemoTester on WidgetTester {
  Future<void> rest([int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await pump(const Duration(milliseconds: 200));
    }
  }

  /// ریښتینی کار (ډیټابیس، د کوډ کلي) د [f] تر ښکارېدو پورې.
  Future<void> wait(Finder f) async {
    for (var i = 0; i < 300 && f.evaluate().isEmpty; i++) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await pump(const Duration(milliseconds: 20));
    }
    await rest(2);
  }

  Future<void> hit(Finder f) async {
    await ensureVisible(f.first);
    await tap(f.first);
    await rest();
  }
}

/// یوه پاڼه پرانیزي — پرته له عکسه (د چاپ او منطق ازموینو لپاره).
Future<AppDatabase> openRoute(
  WidgetTester tester,
  String route, {
  Session? session,
  AppDatabase? db,
}) async {
  final d = db ?? openDemo();
  await openScreen(tester, demoShell(d, route, session: session));
  return d;
}

/// بې له چوکاټه پاڼې: ننوتل، لومړني تنظیمات، د ژغورلو پاڼه…
Future<void> openScreen(WidgetTester tester, Widget screen) async {
  await tester.binding.setSurfaceSize(windowSize);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    return tester.binding.setSurfaceSize(null);
  });
  await tester.pumpWidget(
    LocaleScope(
      locale: appLocale,
      setLocale: (_) {},
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(Brightness.light),
        builder: (_, child) =>
            Directionality(textDirection: appLocale.direction, child: child!),
        home: screen,
      ),
    ),
  );
  await tester.rest(8);
}
