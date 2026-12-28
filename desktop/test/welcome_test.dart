import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:school_manager/app.dart';
import 'package:school_manager/core/config/app_config.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/l10n/tr.dart';
import 'package:school_manager/core/platform/system_bridge.dart';
import 'package:school_manager/core/theme/app_theme.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/features/auth/auth_service.dart';
import 'package:school_manager/features/auth/login_page.dart';
import 'package:school_manager/features/auth/recovery_code.dart';
import 'package:school_manager/features/setup/places.dart';
import 'package:school_manager/features/setup/setup_wizard.dart';
import 'package:school_manager/features/welcome/motion_stage.dart';
import 'package:school_manager/features/welcome/welcome_frame.dart';

/// معرفي، لومړی پیل، ننوتل، او هېر شوی پاسورډ.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory work;
  setUp(() => work = Directory.systemTemp.createTempSync('sm-start-'));
  tearDown(() => work.deleteSync(recursive: true));

  group('د ژغورنې کوډ', () {
    test('بڼه، او په لاس لیکل', () {
      final all = {for (var i = 0; i < 200; i++) RecoveryCode.create()};
      expect(all, hasLength(200));
      for (final c in all) {
        expect(
          c,
          matches(RegExp(r'^([2-9A-HJ-NP-Z]{4}-){3}[2-9A-HJ-NP-Z]{4}$')),
        );
        expect(RecoveryCode.complete(c), isTrue);
      }
      expect(RecoveryCode.plain(' ۷kq۲ m9xa '), '7KQ2M9XA');
      expect(RecoveryCode.complete('7KQ2-M9XA'), isFalse);
    });

    test('یوازې سم کوډ پاسورډ بدلوي؛ نوی کوډ پخوانی باطلوي', () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await db.into(db.schools).insert(SchoolsCompanion.insert(name: 'نور'));
      final auth = AuthService(db);
      await auth.createUser(
        username: 'admin',
        fullName: 'مدیر',
        password: 'admin-1234',
        role: 'admin',
      );
      final admin = (await auth.admins()).single;
      Future<bool> use(String code, String pass) =>
          auth.recover(code: code, admin: admin, newPassword: pass);

      expect(await auth.recoverySetAt(), isNull);
      expect(await use('7KQ2-M9XA-PLWT-4HDR', 'new-12345'), isFalse);

      final first = await auth.newRecoveryCode();
      final school = await db.select(db.schools).getSingle();
      expect(school.recoveryHash, isNot(contains(RecoveryCode.plain(first))));
      expect(await auth.recoverySetAt(), isNotNull);

      // پنځه ناسمې هڅې حساب بندوي — کوډ يې خلاصوي.
      for (var i = 0; i < 6; i++) {
        await auth.signIn('admin', 'x');
      }
      expect(await auth.signIn('admin', 'admin-1234'), isA<SignInLocked>());
      expect(
        await use(first.toLowerCase().replaceAll('-', ' '), 'new-12345'),
        isTrue,
      );
      expect(await auth.signIn('admin', 'new-12345'), isA<SignInOk>());
      expect(await auth.signIn('admin', 'admin-1234'), isA<SignInWrong>());

      final second = await auth.newRecoveryCode();
      expect(await use(first, 'other-1234'), isFalse);
      expect(await use(second, 'other-1234'), isTrue);
    });
  });

  group('وړاندیز شوي ځایونه', () {
    /// یو خیالي ویندوز: د ډرایو توری ← (ډول، تش GB).
    SystemBridge windows(Map<String, (int, int)> drives) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemBridge.channel, (call) async {
            final path = '${(call.arguments as Map)['path']}';
            final d = drives[path[0]];
            if (d == null) return null;
            return {
              'root': '${path[0]}:\\',
              'type': d.$1,
              'free': d.$2 * 1024 * 1024 * 1024,
            };
          });
      return SystemBridge(supported: true);
    }

    Future<SetupPlaces?> suggest(
      Map<String, (int, int)> drives, {
      Set<String> readOnly = const {},
    }) => SetupPlaces.suggest(
      windows(drives),
      environment: {'USERPROFILE': r'C:\Users\Ahmad'},
      check: (dir) async => readOnly.contains(dir)
          ? const PathCheck.fail('pathNotWritable')
          : const PathCheck.ok(9),
    );

    test('دویم ډرایو شته: ډیټابیس پر D، بیک‌اپ پر C', () async {
      final s = await suggest({'C': (3, 40), 'D': (3, 200)});
      expect(s!.folder, r'D:\School Manager');
      expect(s.backup, r'C:\Users\Ahmad\School Manager Backup');
      expect(s.free, 200 * 1024 * 1024 * 1024);
    });

    test('USB، CD، ډک او بند ډرایو نه ټاکل کېږي', () async {
      final s = await suggest(
        {'C': (3, 40), 'D': (5, 0), 'E': (2, 60), 'F': (3, 1), 'G': (3, 99)},
        readOnly: {r'G:\'},
      );
      expect(s!.folder, r'C:\Users\Ahmad\School Manager');
      expect(s.backup, r'C:\Users\Ahmad\School Manager\Backup');
    });

    test('په OneDrive کې نه', () async {
      final home = Directory(p.join(work.path, 'OneDrive'))..createSync();
      Directory(p.join(home.path, 'Documents')).createSync();
      final s = await SetupPlaces.suggest(
        SystemBridge(supported: false),
        environment: {'HOME': home.path},
      );
      expect(s!.folder, p.join(home.path, 'School Manager'));
      expect(Directory(s.folder).existsSync(), isFalse, reason: 'لا نه');
    });
  });

  // ═════════════════════════════════════════════════════════

  /// ریښتیني فایلونه — نو د پردې تر څنګ ریښتینی وخت هم پکار دی.
  Future<void> until(WidgetTester t, Finder f) async {
    for (var i = 0; i < 1200 && f.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(f, findsWidgets);
  }

  Future<ConfigStore> start(WidgetTester t, String home) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final store = ConfigStore(directory: Directory(p.join(work.path, 'cfg')));
    await t.pumpWidget(
      SchoolManagerApp(
        store: store,
        initialConfig: const AppConfig(),
        system: SystemBridge(supported: false),
        places: () async => SetupPlaces(
          folder: p.join(home, 'School Manager'),
          backup: p.join(home, 'Backup'),
        ),
      ),
    );
    await until(t, find.byType(SetupWizard));
    return store;
  }

  Finder field(String label) => find.widgetWithText(TextField, label).first;
  Finder button(String label) => find.widgetWithText(FilledButton, label);

  testWidgets('له معرفي تر ډاشبورډ — په ریښتیني فایل', (t) async {
    final store = await start(t, work.path);
    await t.tap(find.text('راځئ پیل يې کړو'));
    await t.pumpAndSettle();

    // ځای دمخه ټاکل شوی دی.
    expect(find.textContaining('School Manager'), findsWidgets);
    await t.tap(button('بل'));
    await t.pumpAndSettle();

    // بې له نومه مخته نه ځي.
    expect(t.widget<FilledButton>(button('بل')).onPressed, isNull);
    await t.enterText(field('د ښوونځي یا مدرسې نوم'), 'نور لېسه');
    await t.tap(find.text('مدرسه'));
    await t.pumpAndSettle();
    await t.tap(button('بل'));
    await t.pumpAndSettle();

    await t.enterText(field('بشپړ نوم'), 'احمد');
    await t.enterText(field('کارن نوم'), 'ahmad');
    await t.enterText(field('پاسورډ'), 'maktab-1405');
    await t.enterText(field('پاسورډ بیا ولیکئ'), 'maktab-140');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(button('پای')).onPressed, isNull);
    await t.enterText(field('پاسورډ بیا ولیکئ'), 'maktab-1405');
    await t.pumpAndSettle();
    await t.tap(button('پای'));
    await until(t, find.text('د ژغورنې کوډ'));

    final code = t
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((w) => w.data ?? '')
        .firstWhere(RecoveryCode.complete);
    await t.tap(find.text('کوډ مې وساته — ننوتلو ته'));
    await until(t, find.byType(LoginPage));
    await t.pumpAndSettle();

    // کارن‌نوم دمخه ډک دی.
    expect(find.text('ahmad'), findsOneWidget);
    expect(find.text('نور لېسه'), findsOneWidget);

    // «پاسورډ مو هېر شوی؟» — له هماغه کوډ سره.
    await t.tap(find.text('پاسورډ مو هېر شوی؟'));
    await until(t, find.text('پاسورډ بدل کړه'));
    await t.enterText(find.byType(TextField).at(2), '7KQ2-M9XA-PLWT-4HDR');
    await t.enterText(find.byType(TextField).at(3), 'nawai-9876');
    await t.enterText(find.byType(TextField).at(4), 'nawai-9876');
    await t.pumpAndSettle();
    await t.tap(button('پاسورډ بدل کړه'));
    await until(t, find.textContaining('دا کوډ سم نه دی'));
    await t.enterText(find.byType(TextField).at(2), code.toLowerCase());
    await t.pumpAndSettle();
    await t.tap(button('پاسورډ بدل کړه'));
    await until(t, find.textContaining('پاسورډ بدل شو'));
    await t.pumpAndSettle();

    await t.enterText(find.byType(TextField).last, 'nawai-9876');
    await t.tap(button('ننوتل'));
    await until(t, find.text('ډاشبورډ'));

    final cfg = (await t.runAsync(store.load))!;
    expect(cfg.setupComplete, isTrue);
    expect(cfg.lastUser, 'ahmad');
    expect(cfg.backupPath, p.join(work.path, 'Backup'));
    expect(Directory(cfg.backupPath!).existsSync(), isTrue);
    expect(DatabaseFile.isValidSqlite(cfg.databasePath!), isTrue);
    await _close(t);
  });

  testWidgets('ژبه ژوندۍ بدلېږي — هېڅ کرښه په پخوانۍ ژبه نه پاتې کېږي', (
    t,
  ) async {
    await start(t, work.path);
    final foreign = RegExp('[\u0600-\u06ff]');
    List<String> left() => [
      for (final w in t.widgetList<Text>(find.byType(Text)))
        if (foreign.hasMatch(w.data ?? '') &&
            !AppLocale.values.any((l) => l.label == w.data))
          w.data!,
    ];
    await t.tap(find.text('English'));
    await until(t, find.text("Let's get started"));
    await t.pumpAndSettle();
    expect(left(), isEmpty, reason: 'معرفي');
    await t.tap(find.text('پښتو'));
    await until(t, find.text('راځئ پیل يې کړو'));
    await t.tap(find.text('راځئ پیل يې کړو'));
    await t.pumpAndSettle();
    await t.tap(find.text('English'));
    await until(t, find.text('Next'));
    await t.pumpAndSettle();
    expect(left(), isEmpty, reason: 'ځای');
    appLocale = AppLocale.ps;
    await _close(t);
  });

  testWidgets('پروګرام بیا نصب شو: د همدې ځای ډیټابیس پرانیزي', (t) async {
    await t.runAsync(() async {
      final path = p.join(work.path, 'School Manager', 'school.db');
      File(path).parent.createSync();
      final db = AppDatabase.atPath(path);
      await db
          .into(db.schools)
          .insert(SchoolsCompanion.insert(name: 'د نور لیسه'));
      await AuthService(db).createUser(
        username: 'modir',
        fullName: 'مدیر',
        password: 'admin-1234',
        role: 'admin',
      );
      await db.close();
    });
    await start(t, work.path);
    await t.tap(find.text('راځئ پیل يې کړو'));
    await t.pumpAndSettle();
    expect(find.text('ډیټابیس وموندل شو'), findsOneWidget);
    expect(find.text('د نور لیسه'), findsOneWidget);
    // د مدیر ګام نشته.
    expect(find.text('مدیر'), findsNothing);
    await t.tap(button('بل'));
    await t.pumpAndSettle();
    await t.tap(button('پای'));
    await until(t, find.byType(LoginPage));
    await t.pumpAndSettle();
    expect(find.text('modir'), findsOneWidget);
    await _close(t);
  });

  group('خوځنده معرفي', () {
    Future<void> show(WidgetTester t, {bool still = false}) => t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            body: MotionStage(
              scenes: [
                for (final n in ['یو', 'دوه', 'درې'])
                  MotionScene(
                    title: n,
                    text: '',
                    build: (_, t) => Text('$n ${t.toStringAsFixed(1)}'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    testWidgets('دوه دورې، بیا ارام؛ موږک يې بیا پیلوي', (t) async {
      await show(t);
      expect(t.hasRunningAnimations, isTrue);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(Duration(milliseconds: (sceneSeconds * 1000).round()));
      expect(find.text('دوه'), findsOneWidget);
      for (var i = 0; i < 7; i++) {
        await t.pump(Duration(milliseconds: (sceneSeconds * 1000).round()));
      }
      expect(t.hasRunningAnimations, isFalse);
      expect(find.text('درې'), findsOneWidget);

      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(20, 20));
      await mouse.moveTo(const Offset(200, 200));
      await t.pump();
      expect(t.hasRunningAnimations, isTrue);
      await mouse.removePointer();
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('په ویندوز کې بند انیمیشنونه: ولاړ انځور', (t) async {
      await show(t, still: true);
      expect(t.hasRunningAnimations, isFalse);
      expect(find.text('یو 5.2'), findsOneWidget);
      await t.tapAt(t.getCenter(find.byType(Tooltip).at(1)));
      await t.pump();
      expect(find.text('دوه 5.2'), findsOneWidget);
    });
  });

  testWidgets('د پاسورډ خانه: لیدل، او د پښتو کیبورډ خبرداری', (t) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light),
        home: Scaffold(
          body: PasswordBox(controller: c, label: 'پاسورډ'),
        ),
      ),
    );
    EditableText box() => t.widget(find.byType(EditableText));
    expect(box().obscureText, isTrue);
    await t.tap(find.byIcon(Icons.visibility_rounded));
    await t.pump();
    expect(box().obscureText, isFalse);
    await t.enterText(find.byType(TextField), 'شسی');
    await t.pump();
    expect(find.textContaining('Alt + Shift'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'abc');
    await t.pump();
    expect(find.textContaining('Alt + Shift'), findsNothing);
  });
}

/// د پروګرام ټایمرونه او ډیټابیس بندوي.
Future<void> _close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await t.pump(const Duration(seconds: 1));
}
