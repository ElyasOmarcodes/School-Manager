@Tags(['screenshots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/widgets/form_kit.dart';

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
  act('p27-help', '/hifz', (t) => t.hit(find.byIcon(Icons.help_outline_rounded)));
  act('p28-row-menu', '/fees', (t) => t.hit(find.byType(RowMenu)));
}
