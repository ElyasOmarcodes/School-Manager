import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_link/school_link.dart';
import 'package:school_manager_mobile/app.dart';
import 'package:school_manager_mobile/core/calendar.dart';
import 'package:school_manager_mobile/core/engine.dart';
import 'package:school_manager_mobile/core/model.dart';
import 'package:school_manager_mobile/core/store.dart';
import 'package:school_manager_mobile/core/tr.dart';
import 'package:school_manager_mobile/core/words.dart';
import 'package:school_manager_mobile/join/join_page.dart';
import 'package:school_manager_mobile/parent/calendar_page.dart';
import 'package:school_manager_mobile/parent/fees_page.dart';
import 'package:school_manager_mobile/parent/hifz_page.dart';
import 'package:school_manager_mobile/parent/leave_page.dart';
import 'package:school_manager_mobile/parent/timetable_page.dart';
import 'package:school_manager_mobile/boss/boss_shell.dart';
import 'package:school_manager_mobile/boss/people_page.dart';
import 'package:school_manager_mobile/boss/send_page.dart';
import 'package:school_manager_mobile/settings/settings_page.dart';
import 'package:school_manager_mobile/shared/kit.dart' show Line;

import 'school.dart';

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(File(f).readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await l.load();
  }

  await load('Vazirmatn', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold'])
      'assets/fonts/Vazirmatn-$w.ttf',
  ]);
  final root = File(Platform.resolvedExecutable).parent.parent.parent.parent;
  for (final p in [
    '${root.path}/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    if (File(p).existsSync()) {
      await load('MaterialIcons', [p]);
      return;
    }
  }
}

/// یوه پرده: څه پرانیزو، او بیا څه وکړو.
class Shot {
  final String name;
  final String? role;
  final Widget Function(PhoneLink l)? page;
  final Future<void> Function(WidgetTester t)? then;
  final void Function(FakeSchool s, PhoneLink l)? change;
  final void Function(Prefs p)? prefs;
  const Shot(
    this.name, {
    this.role = 'parent',
    this.page,
    this.then,
    this.change,
    this.prefs,
  });
}

Future<void> _tab(WidgetTester t, int i) async {
  await t.tap(find.byType(NavigationDestination).at(i));
  await t.pumpAndSettle();
}

Child _kid(PhoneLink l) => l.children.first;
void _second(Prefs p) => p.child = {savedLink('parent').id: 25};
const _phone = PhoneState(allowed: true, battery: false, maker: 'huawei');

/// د اپ **هره** پاڼه. نوې پاڼه → دلته يې ورزیاته کړه.
final shots = <Shot>[
  const Shot('join', role: null),
  Shot(
    'join-code',
    role: null,
    then: (t) async {
      await t.tap(find.text(tr('کوډ ولیکئ')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, '1234567');
      await t.pumpAndSettle();
    },
  ),
  Shot(
    'joining-failed',
    role: null,
    page: (_) => const _FailedJoin(),
    then: (t) => t.pumpAndSettle(const Duration(seconds: 1)),
  ),
  const Shot('parent-home'),
  const Shot('parent-home-fees', prefs: _second),
  Shot(
    'parent-home-absent',
    prefs: _second,
    change: (s, l) {
      final d = [
        for (final x in l.part('att:25')['days'] as List)
          if ((x as List).first != isoOf(fixtureNow)) x,
        [isoOf(fixtureNow), 'absent', null, null],
      ];
      l.parts['att:25'] = {...l.part('att:25'), 'days': d};
    },
  ),
  Shot('parent-waiting', change: (s, l) => l.parts.clear()),
  Shot('parent-revoked', change: (s, l) => s.revoked = true),
  Shot(
    'parent-offline',
    change: (s, l) {
      s.online = false;
      l.syncedAt = fixtureNow.subtract(const Duration(days: 2));
    },
  ),
  Shot('parent-days', then: (t) => _tab(t, 1)),
  Shot('parent-results', then: (t) => _tab(t, 2)),
  Shot(
    'parent-result',
    then: (t) async {
      await _tab(t, 2);
      await t.tap(find.byIcon(Icons.chevron_right_rounded).last);
      await t.pumpAndSettle();
    },
  ),
  Shot('parent-messages', then: (t) => _tab(t, 3)),
  Shot(
    'parent-timetable',
    page: (l) => TimetablePage(link: l, child: _kid(l)),
  ),
  Shot(
    'parent-fees',
    page: (l) => FeesPage(link: l, child: l.children.last),
  ),
  Shot(
    'parent-hifz',
    page: (l) => HifzPage(link: l, child: _kid(l)),
  ),
  Shot('parent-calendar', page: (l) => CalendarPage(link: l)),
  Shot(
    'parent-leaves',
    page: (l) => LeavePage(link: l),
    change: (s, l) {
      s.awake = false;
      l.ask('leave.new', {
        'child': 4,
        'type': 'sick',
        'from': '2026-12-29',
        'to': '2026-12-29',
      }, now: fixtureNow);
    },
  ),
  Shot('parent-leave-new', page: (l) => NewLeavePage(link: l)),
  Shot(
    'parent-leave-range',
    page: (l) => NewLeavePage(link: l),
    then: (t) async {
      await t.tap(find.byIcon(Icons.calendar_month_rounded));
      await t.pumpAndSettle();
    },
  ),
  const Shot('boss-today', role: 'manager'),
  Shot(
    'boss-today-more',
    role: 'manager',
    then: (t) async {
      await t.drag(find.byType(ListView).first, const Offset(0, -620));
      await t.pumpAndSettle();
    },
  ),
  Shot('boss-absent', role: 'manager', then: (t) => _tab(t, 1)),
  Shot('boss-leave', role: 'manager', then: (t) => _tab(t, 2)),
  Shot(
    'boss-decline',
    role: 'manager',
    then: (t) async {
      await _tab(t, 2);
      await t.tap(find.text(tr('مه يې منئ')).first);
      await t.pumpAndSettle();
    },
  ),
  Shot('boss-messages', role: 'manager', then: (t) => _tab(t, 3)),
  Shot(
    'boss-alerts',
    role: 'manager',
    page: (l) => AlertsPage(link: l),
  ),
  Shot(
    'boss-people',
    role: 'manager',
    page: (l) => PeoplePage(link: l),
    then: (t) async {
      await t.enterText(find.byType(TextField), 'احمد');
      await t.pumpAndSettle();
    },
  ),
  Shot(
    'boss-person',
    role: 'manager',
    page: (l) => PeoplePage(link: l),
    then: (t) async {
      await t.tap(find.byType(Line).at(1));
      await t.pumpAndSettle();
    },
  ),
  Shot(
    'boss-send',
    role: 'manager',
    page: (l) => SendPage(link: l),
    then: (t) async {
      await t.enterText(
        find.byType(TextField),
        'سبا د واورې له امله رخصتي ده.',
      );
      await t.pumpAndSettle();
    },
  ),
  Shot('settings', page: (_) => const SettingsPage()),
  Shot(
    'settings-more',
    page: (_) => const SettingsPage(),
    then: (t) async {
      await t.drag(find.byType(ListView).last, const Offset(0, -700));
      await t.pumpAndSettle();
    },
  ),
  Shot('settings-battery', page: (_) => const BatteryPage(phone: _phone)),
  Shot(
    'alerts-sheet',
    then: (t) async {
      final c = t.element(find.byType(NavigationBar));
      showModalBottomSheet<void>(
        context: c,
        builder: (_) => const AlertsSheet(),
      );
      await t.pumpAndSettle();
    },
  ),
];

class _FailedJoin extends StatelessWidget {
  const _FailedJoin();
  @override
  Widget build(BuildContext context) =>
      JoiningPage(link: InviteLink(FakeSchool.code));
}

Future<LinkEngine> openShot(
  WidgetTester t,
  Shot s, {
  AppLang lang = AppLang.ps,
  Size size = const Size(390, 844),
  double text = 1,
  Brightness light = Brightness.light,
}) async {
  appLang.value = lang;
  PhoneState.load = () async => _phone;
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  t.platformDispatcher
    ..textScaleFactorTestValue = text
    ..platformBrightnessTestValue = light;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher
      ..clearTextScaleFactorTestValue()
      ..clearPlatformBrightnessTestValue();
    appLang.value = AppLang.ps;
  });
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('school/phone'),
    (_) async => 'Samsung A14',
  );
  final l = s.role == null ? null : savedLink(s.role!);
  final school = FakeSchool(savedLink(s.role ?? 'parent'));
  if (l != null) s.change?.call(school, l);
  final e = await engineWith(
    [?l],
    school: school,
    prefs: (p) {
      p.lang = lang.name;
      s.prefs?.call(p);
    },
  );
  await t.pumpWidget(SchoolApp(engine: e));
  await t.pumpAndSettle();
  if (s.page != null) {
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => s.page!(e.current ?? savedLink('parent')),
          ),
        );
    await t.pumpAndSettle();
  }
  await s.then?.call(t);
  return e;
}

/// د پروګرام خپل متن چې لا په پښتو پاتې دی.
List<String> leftInPashto(WidgetTester t, AppLang lang) => [
  for (final w in t.widgetList<RichText>(find.byType(RichText)))
    if (words[w.text.toPlainText()] case final v?)
      if (switch (lang) {
            AppLang.fa => v.$1,
            AppLang.en => v.$2,
            AppLang.ar => v.$3,
            AppLang.ps => w.text.toPlainText(),
          } !=
          w.text.toPlainText())
        // د ښوونځي ورکړي نومونه («حفظ»، «دفتر») هم ښايي همدا توري ولري.
        w.text.toPlainText(),
];

/// اپ تړل — پاتې ټیمرونه نه پرېږدي.
Future<void> closeShot(WidgetTester t, LinkEngine e) async {
  e.rest();
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 6));
}
