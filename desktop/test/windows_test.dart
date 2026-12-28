import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:school_manager/app.dart';
import 'package:school_manager/core/config/app_config.dart';
import 'package:school_manager/core/platform/app_window.dart';
import 'package:school_manager/core/platform/background_mode.dart';
import 'package:school_manager/core/platform/crash_log.dart';
import 'package:school_manager/core/platform/system_bridge.dart';
import 'package:school_manager/core/theme/app_theme.dart';
import 'package:school_manager/core/utils/clock.dart';
import 'package:school_manager/data/db/backup.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/db/safety.dart';
import 'package:school_manager/features/auth/auth_service.dart';
import 'package:school_manager/features/auth/login_page.dart';
import 'package:school_manager/features/setup/recovery_page.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

/// د پروګرام او ویندوز ګډ ژوند: برېښنا، خوب، بندېدل، خراب فایل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory work;
  setUp(() => work = Directory.systemTemp.createTempSync('sm-win-'));
  tearDown(() {
    appClock = DateTime.now;
    work.deleteSync(recursive: true);
  });

  Future<String> school(String name, {int students = 0}) async {
    final path = p.join(work.path, name);
    final db = AppDatabase.atPath(path);
    await db
        .into(db.schools)
        .insert(SchoolsCompanion.insert(name: 'د نور لیسه'));
    await AuthService(db).createUser(
      username: 'admin',
      fullName: 'مدیر',
      password: 'admin-1234',
      role: 'admin',
    );
    for (var i = 0; i < students; i++) {
      await _student(db, i);
    }
    await db.close();
    return path;
  }

  int count(String path) {
    final d = sqlite3.open(path);
    final n = d.select('SELECT COUNT(*) AS c FROM students').first['c'] as int;
    d.dispose();
    return n;
  }

  group('برېښنا', () {
    test('هر ثبت شوی شی پاتې کېږي — که پروګرام هېڅ ونه تړل شي', () async {
      final path = await school('school.db');
      final db = AppDatabase.atPath(path);
      for (var i = 0; i < 60; i++) {
        await _student(db, i);
      }
      // دا شېبه برېښنا لاړه: فایلونه لکه څنګه چې پر ډیسک دي.
      final cut = p.join(work.path, 'cut.db');
      File(path).copySync(cut);
      File('$path-wal').copySync('$cut-wal');
      await db.close();

      expect(DatabaseFile.isValidSqlite(cut), isTrue);
      expect(count(cut), 60);
    });

    test('د لیکلو په منځ کې: نیم ثبت لرې کېږي، پاتې روغ دي', () async {
      final path = await school('school.db');
      final db = AppDatabase.atPath(path);
      for (var i = 0; i < 40; i++) {
        await _student(db, i);
      }
      final wal = File('$path-wal').readAsBytesSync();
      final random = Random(7);
      for (var round = 0; round < 12; round++) {
        final cut = p.join(work.path, 'cut$round.db');
        File(path).copySync(cut);
        File(
          '$cut-wal',
        ).writeAsBytesSync(wal.sublist(0, random.nextInt(wal.length)));
        expect(DatabaseFile.isValidSqlite(cut), isTrue, reason: '$round');
      }
      await db.close();
    });

    test('د ډیټابیس تنظیم: هر ثبت سمدلاسه پر ډیسک', () async {
      final db = AppDatabase.atPath(await school('school.db'));
      final r = await db.customSelect('PRAGMA synchronous').getSingle();
      expect(r.data.values.first, 2, reason: '2 = FULL');
      await db.close();
    });
  });

  group('خراب فایل', () {
    test('خراب index پخپله سمېږي او هېڅ شاګرد نه ورکېږي', () async {
      final path = await school('school.db', students: 80);
      _damage(path, _indexOf(path));
      expect(DatabaseFile.isValidSqlite(path), isFalse);

      expect(await DatabaseBackup.repair(path), isTrue);
      expect(DatabaseFile.isValidSqlite(path), isTrue);
      expect(count(path), 80);
      expect(
        work.listSync().where((f) => f.path.contains('-damaged-')),
        hasLength(1),
        reason: 'اصلي فایل پاتې کېږي',
      );
    });

    test('که معلومات پخپله خراب وي، نیم فایل نه منل کېږي', () async {
      final path = await school('school.db', students: 80);
      _damage(path, 'students');
      final before = File(path).readAsBytesSync();
      expect(await DatabaseBackup.repair(path), isFalse);
      expect(File(path).readAsBytesSync(), before, reason: 'لاس نه خوړلی');
      expect(File('$path.repaired').existsSync(), isFalse);
    });
  });

  test('نوې نسخه لومړی د زاړه ډیټابیس کاپي اخلي', () async {
    final path = await school('school.db', students: 3);
    expect(await DatabaseBackup.beforeUpgrade(path), isNull);
    final d = sqlite3.open(path)..userVersion = AppDatabase.version - 1;
    d.dispose();
    final copy = await DatabaseBackup.beforeUpgrade(path);
    expect(p.basename(copy!), contains('v${AppDatabase.version - 1}'));
    expect(count(copy), 3);
  });

  group('تنظیمات', () {
    test('خراب config.json له مخکنۍ نسخې لوستل کېږي', () async {
      final store = ConfigStore(directory: work);
      await store.save(const AppConfig(databasePath: '/a.db'));
      await store.save(
        const AppConfig(databasePath: '/a.db', onClose: CloseAction.exit),
      );
      File(await store.configFilePath()).writeAsStringSync('{"databa');
      final c = await ConfigStore(directory: work).load();
      expect(c.databasePath, '/a.db');
    });

    test('ګڼ یوځای ثبتونه یو بل نه خرابوي', () async {
      final store = ConfigStore(directory: work);
      await Future.wait([
        for (var i = 0; i < 20; i++) store.save(AppConfig(locale: 'l$i')),
      ]);
      expect((await store.load()).locale, 'l19');
    });

    test('ناڅاپي بندېدل پېژندل کېږي؛ سم بندول نه', () async {
      expect(await ConfigStore(directory: work).begin(), isFalse);
      final second = ConfigStore(directory: work);
      expect(await second.begin(), isTrue, reason: 'لومړی سم ونه تړل شو');
      second.endSync();
      expect(await ConfigStore(directory: work).begin(), isFalse);
    });

    test('د بندېدو ټاکنه ساتل کېږي', () {
      const c = AppConfig(onClose: CloseAction.background, closeNotice: false);
      final back = AppConfig.fromJson(c.toJson());
      expect(back.onClose, CloseAction.background);
      expect(back.closeNotice, isFalse);
      expect(AppConfig.fromJson(const {}).onClose, CloseAction.ask);
    });
  });

  test('د تېروتنو یادښت: لیکل کېږي او بې‌حده نه لویېږي', () {
    final log = CrashLog(File(p.join(work.path, 'errors.log')));
    log.write('لومړی', StackTrace.current);
    expect(log.file.readAsStringSync(), contains('لومړی'));
    log.file.writeAsBytesSync(List.filled(CrashLog.maxBytes + 1, 65));
    log.write('دویم');
    expect(log.file.lengthSync(), lessThan(1024));
    expect(File('${log.file.path}.old').existsSync(), isTrue);
  });

  group('د کمپیوټر خطرونه', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase.memory());
    tearDown(() => db.close());

    Future<Set<String>> risks({
      String path = r'D:\School\school.db',
      String? backup,
      Map<String, Map<String, Object?>> drives = const {},
      DateTime? now,
    }) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemBridge.channel, (call) async {
            final path = (call.arguments as Map)['path'] as String;
            for (final e in drives.entries) {
              if (path.startsWith(e.key)) return e.value;
            }
            return {'root': path.substring(0, 2), 'type': 3, 'free': 9 << 32};
          });
      final list = await SafetyCheck.run(
        db: db,
        databasePath: path,
        backupPath: backup,
        system: SystemBridge(supported: true),
        now: now,
      );
      return {for (final r in list) r.key};
    }

    test('عادي ډیسک: هېڅ خبرداری', () async {
      expect(await risks(), isEmpty);
    });

    test('OneDrive، شبکه، USB، ډک ډیسک، یو ډیسک', () async {
      expect(
        await risks(path: r'C:\Users\a\OneDrive - School\s.db'),
        contains('synced'),
      );
      expect(await risks(path: r'\\server\share\s.db'), contains('network'));
      expect(
        await risks(
          path: r'E:\s.db',
          drives: {
            'E:': {'root': 'E:', 'type': 2, 'free': 500 << 20},
          },
        ),
        {'removable', 'space'},
      );
      expect(await risks(backup: work.path), isEmpty);
      expect(
        await risks(path: '${work.path}/s.db', backup: work.path),
        contains('same_disk'),
      );
    });

    test('د «One» یا «Dropper» په نامه پوښۍ کلاوډ نه ده', () {
      expect(SafetyCheck.syncedBy(r'D:\Dropper\One\school.db'), isNull);
      expect(SafetyCheck.syncedBy(r'D:\Dropbox\school.db'), 'Dropbox');
    });

    test('غلط ساعت: ثبتونه له «نن» وروسته', () async {
      await db
          .into(db.auditLogs)
          .insert(AuditLogsCompanion.insert(action: 'x', entity: 'y'));
      expect(await risks(), isEmpty);
      expect(await risks(now: DateTime(2000)), {'clock'});
    });
  });

  // ═════════════════════════════════════════════════════════
  group('د کړکۍ ×', () {
    late List<String> did;
    late FakeWindow window;
    late AppConfig config;
    late BackgroundMode mode;
    final nav = GlobalKey<NavigatorState>();
    Duration? away;

    Future<void> native(String event) => TestDefaultBinaryMessengerBinding
        .instance
        .defaultBinaryMessenger
        .handlePlatformMessage(
          SystemBridge.channel.name,
          SystemBridge.channel.codec.encodeMethodCall(MethodCall(event)),
          null,
        );

    Future<void> open(
      WidgetTester t, {
      CloseAction action = CloseAction.ask,
      bool notice = true,
    }) async {
      did = [];
      away = null;
      window = FakeWindow(did);
      config = AppConfig(onClose: action, closeNotice: notice);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemBridge.channel,
        (call) async {
          final a = call.arguments;
          did.add(
            call.method == 'notify' ? 'notify: ${a['title']}' : call.method,
          );
          return true;
        },
      );
      mode = BackgroundMode(
        window: window,
        system: SystemBridge(supported: true),
        navigator: nav,
        config: () => config,
        saveConfig: (c) async => config = c,
        backupNow: () async => 'ok',
        shutdown: () async => did.add('shutdown'),
        onReturn: (d) => away = d,
        onResumed: () => did.add('resumed'),
        onEnding: () => did.add('ending'),
      );
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          theme: AppTheme.build(Brightness.light),
          builder: (_, c) =>
              Directionality(textDirection: TextDirection.rtl, child: c!),
          home: const Scaffold(body: Text('کور')),
        ),
      );
      await mode.start();
      did.clear();
    }

    testWidgets('لومړی ځل پوښتنه؛ ځواب یادېږي؛ خبرتیا هر ځل', (t) async {
      await open(t);
      window.close();
      await t.pumpAndSettle();
      expect(find.text('پروګرام څنګه بند شي؟'), findsOneWidget);
      expect(did, isEmpty, reason: 'تر ځوابه مخکې هېڅ');
      await t.tap(find.text('شا ته يې پرېږده'));
      await t.pumpAndSettle();
      expect(did, ['setAutostart', 'hide', 'notify: پروګرام لا روان دی']);
      expect(config.onClose, CloseAction.background);

      did.clear();
      await native('open');
      window.close();
      await t.pumpAndSettle();
      expect(find.text('پروګرام څنګه بند شي؟'), findsNothing);
      expect(did, ['show', 'hide', 'notify: پروګرام لا روان دی']);
      mode.dispose();
    });

    testWidgets('«لغوه» هېڅ نه کوي؛ دوه ځله × یوه پوښتنه', (t) async {
      await open(t);
      window.close();
      window.close();
      await t.pumpAndSettle();
      expect(find.text('پروګرام څنګه بند شي؟'), findsOneWidget);
      await t.tap(find.text('لغوه'));
      await t.pumpAndSettle();
      expect(did, isEmpty);
      expect(config.onClose, CloseAction.ask);
      mode.dispose();
    });

    testWidgets('بشپړ بندول: لومړی خوندي، بیا خبرتیا، بیا وتل', (t) async {
      await open(t, action: CloseAction.exit);
      window.close();
      await t.pump(const Duration(milliseconds: 100));
      expect(did, [
        'shutdown',
        'release',
        'hide',
        'notify: پروګرام بشپړ بند شو',
      ]);
      window.close(); // دویم ځل بې اغېزې
      await t.pump(const Duration(seconds: 7));
      expect(did.skip(4), ['hideTray', 'quit']);
    });

    testWidgets('خبرتیا بنده وي: سمدلاسه وځي', (t) async {
      await open(t, action: CloseAction.exit, notice: false);
      window.close();
      await t.pump(const Duration(milliseconds: 100));
      expect(did, ['shutdown', 'release', 'hide', 'hideTray', 'quit']);
    });

    testWidgets('خلاصه کړکۍ: له بندېدو مخکې پوښتنه', (t) async {
      await open(t, action: CloseAction.exit);
      unawaited(
        showDialog<void>(
          context: nav.currentContext!,
          builder: (_) => const AlertDialog(content: Text('نیم لیکل')),
        ),
      );
      await t.pumpAndSettle();
      window.close();
      await t.pumpAndSettle();
      await t.tap(find.text('نه، پرېږده'));
      await t.pumpAndSettle();
      expect(did, isEmpty);
      expect(find.text('نیم لیکل'), findsOneWidget);
      window.close();
      await t.pumpAndSettle();
      await t.tap(find.text('هو، بند يې کړه'));
      await t.pumpAndSettle();
      expect(did.first, 'shutdown');
      await t.pump(const Duration(seconds: 7));
    });

    testWidgets('منو، خوب، د ویندوز بندېدل، بېرته راتګ', (t) async {
      final start = DateTime(2026, 5, 10, 9);
      appClock = () => start;
      await open(t, action: CloseAction.background);
      await native('backup');
      await native('resumed');
      await native('ending');
      expect(did, ['notify: بیک‌اپ', 'resumed', 'ending']);
      window.close();
      await t.pump();
      expect(mode.hidden, isTrue);
      appClock = () => start.add(const Duration(minutes: 42));
      await native('open');
      expect(away, const Duration(minutes: 42));
      expect(mode.hidden, isFalse);
      mode.dispose();
    });
  });

  // ═════════════════════════════════════════════════════════
  group('ټول پروګرام، ریښتینی فایل', () {
    Future<void> settle(WidgetTester t, Finder until) async {
      for (var i = 0; i < 1200 && until.evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pump(const Duration(milliseconds: 400));
    }

    Future<ConfigStore> run(
      WidgetTester t,
      AppConfig config, {
      FakeWindow? window,
      bool cut = false,
    }) async {
      await t.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final store = ConfigStore(directory: work);
      await t.runAsync(store.begin);
      await t.pumpWidget(
        SchoolManagerApp(
          store: store,
          initialConfig: config,
          window: window,
          system: SystemBridge(supported: false),
          wasCut: cut,
        ),
      );
      return store;
    }

    testWidgets('خراب فایل ← «سم يې کړه» ← ننوتل', (t) async {
      final path = (await t.runAsync(() => school('school.db', students: 60)))!;
      _damage(path, _indexOf(path));
      await run(t, AppConfig(databasePath: path, setupComplete: true));
      await settle(t, find.byType(RecoveryPage));
      expect(find.text('د ډیټابیس فایل زیانمن شوی'), findsOneWidget);
      await t.tap(find.text('پخپله يې سم کړه'));
      await settle(t, find.byType(LoginPage));
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('ډیټابیس بېرته روغ دی — ننوځئ.'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('USB ایستل شوی ← بېرته راځي ← «بیا هڅه»', (t) async {
      final path = (await t.runAsync(() => school('school.db')))!;
      final away = File(path).renameSync('$path.away');
      final store = await run(
        t,
        AppConfig(databasePath: path, setupComplete: true),
      );
      await settle(t, find.byType(RecoveryPage));
      expect(find.text('د ډیټابیس فایل ونه موندل شو'), findsOneWidget);
      away.renameSync(path);
      await t.tap(find.text('بیا هڅه'));
      await settle(t, find.byType(LoginPage));
      expect(find.text('د نور لیسه'), findsWidgets);
      expect(store, isNotNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('ورک ډیټابیس ← له بیک‌اپه بېرته', (t) async {
      final path = (await t.runAsync(() => school('school.db', students: 5)))!;
      final usb = Directory(p.join(work.path, 'usb'))..createSync();
      File(path)
        ..copySync(p.join(usb.path, 'school-backup-20260510-081500.db'))
        ..deleteSync();
      await run(
        t,
        AppConfig(
          databasePath: path,
          backupPath: usb.path,
          setupComplete: true,
        ),
      );
      await settle(t, find.text('بېرته يې راوړه'));
      await t.tap(find.text('بېرته يې راوړه'));
      await settle(t, find.byType(LoginPage));
      expect(find.byType(LoginPage), findsOneWidget);
      expect(count(path), 5);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    });

    testWidgets('× په لینکس کې: د نن بیک‌اپ، تړل، وتل', (t) async {
      final path = (await t.runAsync(() => school('school.db', students: 2)))!;
      final usb = Directory(p.join(work.path, 'usb'))..createSync();
      final did = <String>[];
      final window = FakeWindow(did);
      final store = await run(
        t,
        AppConfig(databasePath: path, setupComplete: true),
        window: window,
        cut: true,
      );
      await settle(t, find.byType(LoginPage));
      await t.pump();
      expect(find.textContaining('ناڅاپي بند شوی و'), findsOneWidget);
      expect(usb.listSync(), isEmpty);
      window.close();
      for (var i = 0; i < 1200 && !did.contains('quit'); i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(did, ['hide', 'quit']);
      expect(find.text('معلومات خوندي کېږي…'), findsOneWidget);
      expect(File('$path-wal').existsSync(), isFalse, reason: 'سم وتړل شو');
      expect(await t.runAsync(store.begin), isFalse, reason: 'سم پای');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    });
  });
}

/// د یوې پاڼې منځ له بېځایه بایټونو ډکوي.
void _damage(String path, String object) {
  final d = sqlite3.open(path);
  final root =
      d.select('SELECT rootpage AS r FROM sqlite_master WHERE name = ?', [
            object,
          ]).first['r']
          as int;
  final size = d.select('PRAGMA page_size').first.values.first as int;
  d.dispose();
  final f = File(path).openSync(mode: FileMode.append)
    ..setPositionSync((root - 1) * size + 200);
  f
    ..writeFromSync(List.filled(size - 200, 0x5a))
    ..closeSync();
}

String _indexOf(String path) {
  final d = sqlite3.open(path);
  final n =
      d
              .select(
                "SELECT name FROM sqlite_master WHERE type = 'index' "
                "AND tbl_name = 'students' LIMIT 1",
              )
              .first['name']
          as String;
  d.dispose();
  return n;
}

Future<void> _student(AppDatabase db, int i) => db
    .into(db.students)
    .insert(
      StudentsCompanion.insert(
        admissionNo: 'S-$i',
        firstName: 'شاګرد $i',
        fatherName: 'پلار $i',
        gender: 'male',
      ),
    );

class FakeWindow implements AppWindow {
  FakeWindow(this.did);
  final List<String> did;
  VoidCallback? _onClose;

  void close() => _onClose?.call();

  @override
  set onClose(VoidCallback? handler) => _onClose = handler;
  @override
  Future<void> show() async => did.add('show');
  @override
  Future<void> hide() async => did.add('hide');
  @override
  Future<void> quit() async => did.add('quit');
}
