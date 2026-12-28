import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/config/app_config.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/l10n/tr.dart';
import 'package:school_manager/core/platform/close_dialog.dart';
import 'package:school_manager/core/utils/numerals.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/core/widgets/panel.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/features/auth/auth_service.dart';
import 'package:school_manager/features/auth/login_page.dart';
import 'package:school_manager/features/link/link_status.dart';
import 'package:school_manager/features/setup/closing_page.dart';
import 'package:school_manager/features/setup/places.dart';
import 'package:school_manager/features/setup/recovery_page.dart';
import 'package:school_manager/features/setup/setup_wizard.dart';
import 'package:school_manager/widgets/data_table_view.dart';

import 'demo.dart';
import 'printer.dart';

typedef PageShot =
    void Function(
      String name,
      String route, {
      Brightness brightness,
      Future<void> Function(WidgetTester)? act,
    });

typedef ScreenShot =
    void Function(
      String name,
      Widget Function() build, {
      Brightness brightness,
      Future<void> Function(WidgetTester)? act,
    });

/// **هغه پاڼې چې له چوکاټه بهر دي.**
void registerScreens(ScreenShot screen) {
  // ── ډیټابیس نشته یا خراب دی ──────────────────────────────
  Widget recovery(DatabaseTrouble trouble) => RecoveryPage(
    databasePath: r'E:\Madrasa\school.db',
    backupPath: demoBackups().path,
    trouble: trouble,
    onRetry: () {},
    onRestore: (_) {},
    onOpen: (_) {},
    onRepair: () async => false,
    onStartOver: () {},
  );
  Future<void> list(WidgetTester t) async {
    final row = find.text(ui('بېرته يې راوړه'));
    for (var i = 0; i < 800 && row.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
    await t.rest(2);
  }

  screen('s01-missing', () => recovery(DatabaseTrouble.missing), act: list);
  screen(
    's02-damaged',
    () => recovery(DatabaseTrouble.damaged),
    act: (t) async {
      await list(t);
      await t.hit(find.text(ui('پخپله يې سم کړه')));
    },
  );
  screen('s03-closing', () => const ClosingPage());

  // ── د کړکۍ × ─────────────────────────────────────────────
  screen(
    's04-close-dialog',
    () => Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => askHowToClose(context),
          child: const Text('×'),
        ),
      ),
    ),
    act: (t) => t.hit(find.text('×')),
  );

  // ── معرفي او لومړی پیل ────────────────────────────────────
  Widget still(Widget child) => Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child,
    ),
  );
  Widget wizard() => still(
    SetupWizard(
      config: const AppConfig(),
      places: () async => const SetupPlaces(
        folder: r'D:\School Manager',
        backup: r'C:\Users\admin\Documents\School Manager Backup',
        free: 214 * 1024 * 1024 * 1024,
      ),
      onComplete: (_) async => '7KQ2-M9XA-PLWT-4HDR',
      onDone: () {},
      themeMode: ThemeMode.light,
      onThemeChanged: (_) {},
    ),
  );
  Finder field(String label) =>
      find.widgetWithText(TextField, ui(label), skipOffstage: false).first;
  Future<void> next(WidgetTester t) async {
    await t.hit(find.widgetWithText(FilledButton, S(appLocale).next));
    await t.rest(3);
  }

  Future<void> begin(WidgetTester t) async {
    await t.hit(find.text(ui('راځئ پیل يې کړو')));
    await t.rest(3);
  }

  Future<void> toSchool(WidgetTester t) async {
    await begin(t);
    await next(t);
    await t.enterText(field('د ښوونځي یا مدرسې نوم'), ui('د نور مدرسه'));
    await t.rest(2);
  }

  Future<void> toAdmin(WidgetTester t) async {
    await toSchool(t);
    await next(t);
    await t.enterText(field('بشپړ نوم'), ui('احمد'));
    await t.enterText(field('پاسورډ'), 'maktab-1405');
    await t.enterText(field('پاسورډ بیا ولیکئ'), 'maktab-1405');
    await t.rest(2);
  }

  screen('s05-intro', wizard);
  screen('s06-intro-dark', wizard, brightness: Brightness.dark);
  screen('s07-setup-place', wizard, act: begin);
  screen('s08-setup-school', wizard, act: toSchool);
  screen('s09-setup-admin', wizard, act: toAdmin);
  screen(
    's10-setup-done',
    wizard,
    act: (t) async {
      await toAdmin(t);
      await t.hit(find.byType(FilledButton));
      await t.rest(3);
    },
  );

  // ── ننوتل ────────────────────────────────────────────────
  Widget login([AppDatabase? db]) => still(
    LoginPage(
      auth: AuthService(db ?? openDemo()),
      schoolName: 'د دارالعلوم نور مدرسه',
      lastUser: 'admin',
      onSignedIn: (_) {},
      themeMode: ThemeMode.light,
      onThemeChanged: (_) {},
    ),
  );
  screen('s11-login', login);
  screen('s12-login-dark', login, brightness: Brightness.dark);
  screen(
    's13-login-wrong',
    login,
    act: (t) async {
      await t.enterText(find.byType(TextField).last, 'شسیب');
      await t.runAsync(() async {
        await t.tap(find.byType(FilledButton));
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await t.rest(3);
      await t.enterText(find.byType(TextField).last, 'شسیب');
      await t.rest(2);
    },
  );
  Future<void> forgot(WidgetTester t) async {
    await t.runAsync(() async {
      await t.tap(find.text(ui('پاسورډ مو هېر شوی؟')));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await t.rest(3);
  }

  screen('s14-forgot-no-code', login, act: forgot);
  screen(
    's15-forgot',
    () {
      final db = openDemo();
      unawaited(
        db
            .update(db.schools)
            .write(
              SchoolsCompanion(
                recoveryHash: const Value('x'),
                recoverySalt: const Value('x'),
                recoverySetAt: Value(DateTime(2026)),
              ),
            ),
      );
      return login(db);
    },
    act: (t) async {
      await forgot(t);
      await t.enterText(find.byType(TextField).at(2), '7kq2 m9xa');
      await t.enterText(find.byType(TextField).at(3), 'maktab');
      await t.rest(2);
    },
  );
}

/// د پردې متن په روانه ژبه — چې همدا کلیکونه په څلورو ژبو کار وکړي.
String ui(String ps) {
  if (appLocale == AppLocale.ps) return ps;
  if (ps == 'کلنۍ ازموینه ۱۴۰۵') {
    return tr('{0} ازموینه{1}', [tr('کلنۍ'), ' ${appLocale.num(1405)}']);
  }
  if (int.tryParse(Numerals.toLatin(ps)) case final n?) return appLocale.num(n);
  final whole = tr(ps);
  return whole == ps && ps.contains(' — ')
      ? ps.split(' — ').map(tr).join(' — ')
      : whole;
}

/// د «ولد {0}» په شان متن هغه برخه چې تل ښکاري.
String _part(String key) => tr(key)
    .split(RegExp(r'\{[^}]*\}'))
    .reduce((a, b) => a.trim().length >= b.trim().length ? a : b)
    .trim();

/// **د پروګرام هره پاڼه او کړکۍ، یو ځای** — پښتو عکسونه
/// (`pages_test.dart`) او د نورو ژبو کتنه (`languages_test.dart`) دواړه
/// همدا لیست کاروي.
void registerPages(PageShot page) {
  // ── ساده پاڼې ─────────────────────────────────────────────
  const plain = <(String, String)>[
    ('p01-dashboard', '/dashboard'),
    ('p02-years', '/classes/years'),
    ('p03-hifz', '/hifz'),
    ('p04-logs', '/students/logs'),
    ('p05-certificates', '/students/certificates'),
    ('p06-cash', '/cash'),
    ('p07-papers', '/exams/papers'),
    ('p08-substitutes', '/timetable/substitutes'),
    ('p09-library', '/library'),
    ('p10-loans', '/library/loans'),
    ('p11-hostel', '/hostel'),
    ('p12-inventory', '/inventory'),
    ('p13-audit', '/users/audit'),
    ('p14-modules', '/settings/modules'),
    ('p15-fees', '/fees'),
    ('p16-payroll', '/payroll'),
    ('p17-holidays', '/attendance/holidays'),
  ];
  for (final (name, route) in plain) {
    page(name, route);
  }

  page('p01d-dashboard-dark', '/dashboard', brightness: Brightness.dark);
  page('p03d-hifz-dark', '/hifz', brightness: Brightness.dark);
  page('p06d-cash-dark', '/cash', brightness: Brightness.dark);

  // ── ډیالوګونه او دننه کتنې ────────────────────────────────
  void act(
    String name,
    String route,
    Future<void> Function(WidgetTester) steps,
  ) => page(name, route, act: steps);

  act('p20-fees-debtors', '/fees/debtors', (t) => t.rest(1));
  act(
    'p21-fees-generate',
    '/fees',
    (t) => t.hit(find.text(ui('د میاشتې بلونه جوړ کړه'))),
  );
  act('p22-fees-pay', '/fees', (t) => t.hit(find.text(ui('تادیه'))));
  act('p23-fee-types', '/fees', (t) => t.hit(find.text(ui('د فیس ډولونه'))));
  act('p24-payroll-run', '/payroll', (t) async {
    await t.hit(find.text(ui('مسوده')));
  });
  act('p25-payroll-item', '/payroll', (t) async {
    await t.hit(find.text(ui('مسوده')));
    await t.hit(find.textContaining(_part('{0} غیرحاضر')));
  });
  act('p26-command-palette', '/dashboard', (t) async {
    await t.hit(find.text(ui('شاګرد، پاڼه، کار…')));
    await t.enterText(find.byType(TextField).last, 'فیس');
    await t.rest();
  });
  act(
    'p27-help',
    '/hifz',
    (t) => t.hit(find.byIcon(Icons.help_outline_rounded)),
  );
  act(
    'p18-day-dialog',
    '/attendance/holidays',
    (t) => t.hit(find.text(ui('۲۲'))),
  );
  act('p19-event-dialog', '/attendance/holidays', (t) async {
    await t.hit(find.text(ui('د والدینو او استادانو غونډه')).last);
  });
  act('p29-database-health', '/settings/database', (t) async {
    fakeWindows(drive: {'root': 'D:', 'type': 2, 'free': 640 << 20});
    await t.hit(find.text(ui('بیا وګوره')));
    await t.rest(8);
  });
  act('p85-windows', '/settings', (t) async {
    await t.ensureVisible(find.text(ui('کله چې کړکۍ وتړئ')));
    await t.rest();
  });

  // ── د شاګرد دوسیه: هر ټب ─────────────────────────────────
  Future<void> openStudent(WidgetTester t) async {
    await t.hit(find.text(ui('بلال صافي')));
    await t.rest(10);
  }

  act('p30-student', '/students', openStudent);
  for (final (n, label) in const [
    ('p31-student-exams', 'ازموینې'),
    ('p32-student-fees', 'فیس'),
    ('p33-student-hifz', 'حفظ'),
    ('p34-student-logs', 'یادښتونه'),
    ('p35-student-more', 'نور او تاریخچه'),
  ]) {
    act(n, '/students', (t) async {
      await openStudent(t);
      await t.hit(
        find.descendant(
          of: find.byType(SegmentedChoice<String>),
          matching: find.text(ui(label)),
        ),
      );
    });
  }
  // ── ازموینې ──────────────────────────────────────────────
  /// ازموینې › ازموینه › ټولګی › مضمون.
  Future<void> into(WidgetTester t, List<String> path) async {
    await t.rest(4);
    for (final x in path) {
      await t.hit(find.text(ui(x)));
    }
  }

  const mid = 'څلورنیم‌میاشتنۍ';

  act('p36-exams', '/exams', (t) => t.rest());
  act('p37-exam', '/exams', (t) => into(t, [mid]));
  act('p37b-exam-running', '/exams', (t) => into(t, ['کلنۍ']));
  act('p38-exam-class', '/exams', (t) => into(t, ['کلنۍ', 'ابتدائیه — ب']));
  act('p39-exam-marks', '/exams', (t) async {
    await into(t, [mid, 'ابتدائیه — ب', 'وګوره']);
  });
  act('p39b-exam-failed', '/exams', (t) => into(t, [mid, 'ناکام']));
  act('p39c-exam-class-results', '/exams', (t) async {
    await into(t, [mid, 'ابتدائیه — ب', 'د شاګردانو پایلې']);
  });
  act('p40-results-year', '/exams/results', (t) => t.rest());
  act('p40b-results-one', '/exams/results', (t) async {
    await t.rest();
    await t.hit(find.widgetWithText(FilterChip, ui('کلنۍ ازموینه ۱۴۰۵')));
  });
  act('p40c-results-leaders', '/exams/results', (t) async {
    await t.rest();
    await t.hit(find.textContaining(ui('لومړي نمرې')));
  });
  act('p40d-results-filters', '/exams/results', (t) async {
    await t.rest();
    await t.hit(find.text(ui('پرمختللي فلټرونه')));
  });
  act('p40e-student-result', '/exams/results', (t) async {
    await t.rest();
    await t.hit(find.textContaining(_part('ولد {0}')));
  });
  act('p40f-exam-new', '/exams/new', (t) => t.rest());
  act('p40g-exam-new-kind', '/exams/new', (t) async {
    await t.rest();
    await t.hit(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text(ui('میاشتنۍ')),
      ),
    );
  });
  act('p41-students', '/students', (t) => t.rest());
  act('p42-teachers', '/teachers', (t) => t.rest());
  act('p43-staff', '/staff', (t) => t.rest());
  act('p44-classes', '/classes', (t) => t.rest());
  act('p45-subjects', '/subjects', (t) => t.rest());
  act('p46-timetable', '/timetable', (t) => t.rest());
  act('p47-leave', '/leave', (t) => t.rest());
  act('p48-messages', '/messages', (t) => t.rest());
  // ── والدین او موبایل ──────────────────────────────────────
  act('pa1-phones', '/messages/phones', (t) => t.rest());
  act('pa2-phones-filters', '/messages/phones', (t) async {
    await t.hit(find.text(S(appLocale).advancedFilters));
    await t.hit(find.text(ui('بلل شوي، لا نه دي نښتي')));
  });
  act('pa3-invite', '/messages/phones', (t) async {
    await t.hit(find.text(ui('لا نه دي بلل شوي')));
    await t.hit(find.text(ui('بلنه')).first);
    await t.wait(find.byType(CodeText));
  });
  act('pa4-home-phones', '/messages/phones', (t) async {
    await t.hit(find.text(ui('نښلول شوي کورونه')));
    await t.hit(find.text(ui('تلیفونونه')).first);
    await t.wait(find.byIcon(Icons.phonelink_erase_rounded));
  });
  act('pa5-my-phone', '/messages/phones', (t) async {
    await t.hit(find.text(ui('زما تلیفون')).first);
    await t.wait(find.byIcon(Icons.phonelink_erase_rounded));
    await t.hit(find.text(ui('بل تلیفون ونښلوه')));
    await t.wait(find.byType(CodeText));
  });
  act('pa6-link-settings', '/messages/phones', (t) async {
    await t.hit(find.byIcon(Icons.settings_rounded).last);
  });
  act('pa7-announce', '/messages', (t) async {
    await t.hit(find.text(ui('نوی اعلان')));
    await t.enterText(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.byType(TextField),
      ),
      ui('سبا د واورې له امله رخصتي ده.'),
    );
    await t.rest();
  });
  act('p49-users', '/users', (t) => t.rest());
  act('p50-reports', '/reports', (t) => t.rest());
  act('p51-id-cards', '/id-cards', (t) => t.rest());
  act('p52-attendance', '/attendance', (t) => t.rest());
  act('p53-exam-settings', '/exams/settings', (t) => t.rest());
  act('p54-settings', '/settings', (t) => t.rest());
  act('p55-school', '/settings/school', (t) => t.rest());
  act('p56-debtors', '/fees/debtors', (t) => t.rest());
  // ── د نویو پاڼو هره کړکۍ ──────────────────────────────────
  Future<void> press(WidgetTester t, String label) =>
      t.hit(find.text(ui(label)).first);
  Future<void> menu(WidgetTester t, String item) async {
    await t.hit(find.byType(RowMenu).first);
    await t.hit(find.text(ui(item)).last);
  }

  act('p60-hifz-record', '/hifz', (t) => press(t, trAs('سبق', 'ثبت')));
  act('p61-hifz-enroll', '/hifz', (t) => press(t, 'شاګردان زیات کړئ'));
  act('p62-log-new', '/students/logs', (t) => press(t, 'نوی یادښت'));
  act('p63-cash-in', '/cash', (t) => press(t, 'عاید'));
  act('p64-cash-out', '/cash', (t) => press(t, 'لګښت'));
  act('p65-certificate', '/students/certificates', (t) => press(t, 'نوی سند'));
  act('p66-room', '/hostel', (t) => press(t, 'نوې خونه'));
  act('p67-assign', '/hostel', (t) => press(t, 'شاګرد ځای پر ځای کړه'));
  act('p68-book', '/library', (t) => press(t, 'نوی کتاب'));
  act('p69-loan', '/library', (t) => press(t, 'امانت ورکول'));
  act('p70-item', '/inventory', (t) => press(t, 'نوی توکی'));
  act('p71-count', '/inventory', (t) => menu(t, 'له سره شمېرل'));
  act('p72-item-history', '/inventory', (t) => menu(t, 'تاریخچه'));
  act('p73-year-edit', '/classes/years', (t) => press(t, 'سمول'));
  act('p74-rollover', '/classes/years', (t) async {
    await press(t, 'کال تړل او ارتقا');
    await t.rest(8);
  });
  act('p75-paper-new', '/exams/papers', (t) async {
    await press(t, 'نوې پاڼه');
    await t.rest(6);
  });
  Future<void> typed(WidgetTester t, String type) async {
    await press(t, 'نوې پاڼه');
    await t.rest(4);
    await press(t, type);
  }

  act('p75b-paper-essay', '/exams/papers', (t) async {
    await typed(t, 'تشریحي');
    await t.enterText(
      find.byType(TextField).last,
      'د معرب او مبني توپیر په تفصیل سره بیان کړئ.',
    );
    await t.hit(find.text(trAs('ځواب', '{0} کرښې', [appLocale.num(10)])));
  });
  act('p75c-paper-choice', '/exams/papers', (t) async {
    await typed(t, 'څلور ځوابه');
    final f = find.byType(TextField);
    final n = t.widgetList(f).length;
    for (final (i, x) in const [
      'په لاندې کلمو کې کومه یوه فعل ده؟',
      'زیدٌ',
      'ضَرَبَ',
      'في',
      'المسجدُ',
    ].indexed) {
      await t.enterText(f.at(n - 5 + i), x);
    }
    await t.hit(find.text(ui('ب')));
  });
  act('p75d-paper-blank', '/exams/papers', (t) async {
    await typed(t, 'خانه خالي');
    await t.enterText(find.byType(TextField).last, 'الحمد لله رب العالمین');
    await t.rest(1);
    await t.hit(find.text(ui('لله')));
  });
  act('p75e-paper-truefalse', '/exams/papers', (t) async {
    await typed(t, 'صحیح / غلط');
    await t.enterText(find.byType(TextField).last, 'فاعل تل مرفوع وي.');
    await t.hit(find.byIcon(Icons.check_rounded).last);
  });
  act('p75f-paper', '/exams/papers', (t) async {
    await t.hit(find.textContaining(ui('د نحوې')));
    await t.rest(4);
  });
  act('p75g-paper-print', '/exams/papers', (t) async {
    FakePrinter.install();
    await t.hit(find.text(ui('چاپ')).first);
    for (var i = 0; i < 800 && find.byType(RawImage).evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
    await t.rest(2);
  });
  act('p76-payroll-new', '/payroll', (t) => press(t, 'د میاشتې لیست جوړ کړه'));
  act('p77-fee-history', '/fees', (t) => menu(t, 'تادیې او رسیدونه'));
  act('p78-fee-type-new', '/fees', (t) async {
    await press(t, 'د فیس ډولونه');
    await press(t, 'نوی ډول');
  });
  act(
    'p79-staff-edit',
    '/staff',
    (t) => t.hit(find.byIcon(Icons.edit_rounded).first),
  );
  act('p80-teacher-new', '/teachers', (t) => press(t, 'نوی استاد'));
  act('p81-staff-delete', '/staff', (t) async {
    await t.hit(find.byIcon(Icons.delete_outline_rounded).first);
  });
  act('p82-leave-filters', '/leave', (t) => press(t, 'پرمختللي فلټرونه'));
  act('p83-cards-back', '/id-cards', (t) => press(t, 'شا'));
  act('p84-hifz-profile', '/hifz', (t) async {
    await t.hit(find.byType(AvatarCell).first);
    await t.rest(8);
  });
  act('p28-row-menu', '/fees', (t) => t.hit(find.byType(RowMenu)));
}
