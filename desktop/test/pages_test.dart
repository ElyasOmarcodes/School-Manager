@Tags(['screenshots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/core/widgets/panel.dart';

import 'support/demo.dart';

/// **هره نوې پاڼه، په اصلي چوکاټ کې، د ډیمو له ډیټا سره.**
///
/// هر عکس دوه شیان ازمویي: پاڼه پرته له تېروتنې جوړېږي (overflow د
/// Flutter ازموینه ماتوي)، او ښکاره بڼه يې نه بدلېږي.
void main() {
  setUpAll(prepareDemo);
  tearDownAll(disposeDemo);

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
    testWidgets('$name — $route', (t) => shootRoute(t, name, route));
  }

  testWidgets('p01d — ډاشبورډ په تیاره کې', (t) async {
    await shootRoute(
      t,
      'p01d-dashboard-dark',
      '/dashboard',
      brightness: Brightness.dark,
    );
  });
  testWidgets('p03d — حفظ په تیاره کې', (t) async {
    await shootRoute(t, 'p03d-hifz-dark', '/hifz', brightness: Brightness.dark);
  });
  testWidgets('p06d — صندوق په تیاره کې', (t) async {
    await shootRoute(t, 'p06d-cash-dark', '/cash', brightness: Brightness.dark);
  });

  // ── ډیالوګونه او دننه کتنې ────────────────────────────────
  void act(
    String name,
    String route,
    Future<void> Function(WidgetTester) steps,
  ) => testWidgets(name, (t) => shootRoute(t, name, route, act: steps));

  act('p20-fees-debtors', '/fees/debtors', (t) => t.rest(1));
  act(
    'p21-fees-generate',
    '/fees',
    (t) => t.hit(find.text('د میاشتې بلونه جوړ کړه')),
  );
  act('p22-fees-pay', '/fees', (t) => t.hit(find.text('تادیه')));
  act('p23-fee-types', '/fees', (t) => t.hit(find.text('د فیس ډولونه')));
  act('p24-payroll-run', '/payroll', (t) async {
    await t.hit(find.text('مسوده'));
  });
  act('p25-payroll-item', '/payroll', (t) async {
    await t.hit(find.text('مسوده'));
    await t.hit(find.textContaining('ورځې غیرحاضر'));
  });
  act('p26-command-palette', '/dashboard', (t) async {
    await t.hit(find.text('شاګرد، پاڼه، کار…'));
    await t.enterText(find.byType(TextField).last, 'فیس');
    await t.rest();
  });
  act(
    'p27-help',
    '/hifz',
    (t) => t.hit(find.byIcon(Icons.help_outline_rounded)),
  );
  act('p18-day-dialog', '/attendance/holidays', (t) => t.hit(find.text('۲۲')));
  act('p19-event-dialog', '/attendance/holidays', (t) async {
    await t.hit(find.text('د والدینو او استادانو غونډه').last);
  });
  act('p29-database-health', '/settings/database', (t) => t.rest(8));

  // ── د شاګرد دوسیه: هر ټب ─────────────────────────────────
  Future<void> openStudent(WidgetTester t) async {
    await t.hit(find.text('بلال صافي'));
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
          matching: find.text(label),
        ),
      );
    });
  }
  // ── ازموینې ──────────────────────────────────────────────
  Future<void> exam(WidgetTester t, String button) async {
    await t.rest(4);
    await t.hit(find.text(button));
    await t.rest(6);
  }

  act('p36-exams', '/exams', (t) => t.rest());
  act('p37-marks', '/exams', (t) => exam(t, 'د نمرو ثبت'));
  act('p38-results', '/exams', (t) => exam(t, 'پایلې'));
  act('p39-combined', '/exams', (t) => exam(t, 'راټولې پایلې'));
  act('p40-top', '/exams', (t) async {
    await t.rest(4);
    await t.hit(find.byIcon(Icons.emoji_events_rounded));
    await t.rest(4);
  });
  act('p41-students', '/students', (t) => t.rest());
  act('p42-teachers', '/teachers', (t) => t.rest());
  act('p43-staff', '/staff', (t) => t.rest());
  act('p44-classes', '/classes', (t) => t.rest());
  act('p45-subjects', '/subjects', (t) => t.rest());
  act('p46-timetable', '/timetable', (t) => t.rest());
  act('p47-leave', '/leave', (t) => t.rest());
  act('p48-messages', '/messages', (t) => t.rest());
  act('p49-users', '/users', (t) => t.rest());
  act('p50-reports', '/reports', (t) => t.rest());
  act('p51-id-cards', '/id-cards', (t) => t.rest());
  act('p52-attendance', '/attendance', (t) => t.rest());
  act('p53-exam-settings', '/exams/settings', (t) => t.rest());
  act('p54-settings', '/settings', (t) => t.rest());
  act('p55-school', '/settings/school', (t) => t.rest());
  act('p56-debtors', '/fees/debtors', (t) => t.rest());
  act('p28-row-menu', '/fees', (t) => t.hit(find.byType(RowMenu)));
}
