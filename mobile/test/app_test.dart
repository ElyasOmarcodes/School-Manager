import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager_mobile/app.dart';
import 'package:school_manager_mobile/boss/boss_shell.dart';
import 'package:school_manager_mobile/core/calendar.dart';
import 'package:school_manager_mobile/core/engine.dart';
import 'package:school_manager_mobile/core/model.dart';
import 'package:school_manager_mobile/core/tr.dart';
import 'package:school_manager_mobile/join/join_page.dart';
import 'package:school_manager_mobile/parent/parent_shell.dart';
import 'package:school_manager_mobile/settings/settings_page.dart';

import 'support/school.dart';
import 'support/screens.dart';

/// د کارن ریښتیني کارونه، تر پایه: کلیک ← د ښوونځي کمپیوټر ته څه ورسېدل
/// ← پرده څه وښودل.
void main() {
  setUpAll(loadFonts);

  late FakeSchool school;
  Future<LinkEngine> open(
    WidgetTester t,
    String? role, {
    Size size = const Size(390, 844),
  }) async {
    t.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('school/phone'),
      (_) async => 'Samsung A14',
    );
    PhoneState.load = () async =>
        const PhoneState(allowed: true, battery: true, maker: '');
    appLang.value = AppLang.ps;
    addTearDown(() {
      t.view.reset();
      appLang.value = AppLang.ps;
    });
    school = FakeSchool(savedLink(role ?? 'parent'));
    final e = await engineWith([
      if (role != null) savedLink(role),
    ], school: school);
    await t.pumpWidget(SchoolApp(engine: e));
    await t.pumpAndSettle();
    return e;
  }

  Future<void> tap(WidgetTester t, String text, {int at = -1}) async {
    final f = find.text(text);
    final w = at < 0 ? f.last : f.at(at);
    await t.ensureVisible(w);
    await t.pumpAndSettle();
    await t.tap(w);
    await t.pumpAndSettle();
  }

  testWidgets('د کوډ په لیکلو نښلول ← د کور پاڼه', (t) async {
    final e = await open(t, null);
    final full = savedLink('parent');
    full.parts.forEach(school.put);
    await tap(t, 'کوډ ولیکئ');
    final go = find.widgetWithText(FilledButton, 'ونښلوه');
    // یوه غلطه شمېره سمدلاسه معلومېږي — سرور ته نه ځي.
    final bad =
        '${FakeSchool.code[0] == '1' ? 2 : 1}'
        '${FakeSchool.code.substring(1)}';
    await t.enterText(find.byType(TextField), num_(bad));
    await t.pumpAndSettle();
    expect(find.text('یوه شمېره غلطه ده — بیا يې وګورئ'), findsOneWidget);
    expect(t.widget<FilledButton>(go).onPressed, isNull);

    final code = FakeSchool.code;
    await t.enterText(find.byType(TextField), num_(code));
    await t.pumpAndSettle();
    expect(find.text('کوډ سم دی'), findsOneWidget);
    await t.tap(go);
    await t.pumpAndSettle();
    // بې پتې: اپ وايي چې پته هم پکار ده، نه «انټرنټ نشته».
    expect(find.text('د ښوونځي پته ولیکئ'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'post.example');
    await tap(t, 'ونښلوه');
    expect(find.byType(ParentShell), findsOneWidget);
    expect(find.text('معاذ لوګري'), findsWidgets);
    expect(e.links, hasLength(1));
    await closeShot(t, e);
  });

  testWidgets('رخصتي وغواړئ ← ښوونځي ته رسېږي، بیا لغوه', (t) async {
    final e = await open(t, 'parent');
    await tap(t, 'رخصتي وغواړئ');
    await tap(t, 'نوې غوښتنه');
    await tap(t, 'یوسف لوګري');
    await tap(t, 'سفر');
    await tap(t, 'سبا');
    await t.enterText(find.byType(TextField), 'د تره کره ځو');
    school.awake = false;
    await tap(t, 'ښوونځي ته يې ولېږئ');
    final (kind, body) = school.asked.single;
    expect(kind, 'leave.new');
    expect(body, {
      'child': 25,
      'type': 'travel',
      'from': isoOf(fixtureNow.add(const Duration(days: 1))),
      'to': isoOf(fixtureNow.add(const Duration(days: 1))),
      'text': 'د تره کره ځو',
    });
    expect(
      find.text('ولېږل شوه — د ښوونځي کمپیوټر يې لا نه ده لیدلې'),
      findsOneWidget,
    );

    // ښوونځی يې نه مني (نېټه سمه نه ده) → کارن دلیل ویني.
    school
      ..answer = ((_, _) => {'ok': false, 'why': 'dates'})
      ..wake();
    await e.refresh(e.current!);
    await t.pumpAndSettle();
    expect(find.text('نېټې سمې نه دي.'), findsOneWidget);
    expect(e.current!.queue, isEmpty);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();

    await tap(t, 'غوښتنه لغوه کړئ', at: 0);
    await tap(t, 'هو، لغوه يې کړئ');
    expect(school.asked.last.$1, 'leave.cancel');
    await closeShot(t, e);
  });

  testWidgets('انټرنټ نشته ← غوښتنه په تمه، بیا پخپله ځي', (t) async {
    final e = await open(t, 'parent');
    school.online = false;
    await tap(t, 'رخصتي وغواړئ');
    await tap(t, 'نوې غوښتنه');
    await tap(t, 'ښوونځي ته يې ولېږئ');
    expect(find.text('کله چې انټرنټ راشي، پخپله ځي'), findsOneWidget);
    school.online = true;
    // اپ پخپله هره څو ثانیې ګوري.
    await t.pump(const Duration(seconds: 46));
    await t.pumpAndSettle();
    expect(school.asked.single.$1, 'leave.new');
    expect(find.text('کله چې انټرنټ راشي، پخپله ځي'), findsNothing);
    await closeShot(t, e);
  });

  testWidgets('پیغام یوازې د پیغامونو په پاڼه کې «لوستل» کېږي', (t) async {
    final e = await open(t, 'parent');
    expect(e.unread(e.current!), 1);
    expect(school.asked, isEmpty);
    await t.tap(find.byType(NavigationDestination).at(3));
    await t.pumpAndSettle();
    expect(e.unread(e.current!), 0);
    expect(school.asked.single.$1, 'msg.read');
    await closeShot(t, e);
  });

  testWidgets('ماشوم بدلول ټولې پاڼې بدلوي', (t) async {
    final e = await open(t, 'parent');
    expect(e.child!.id, 4);
    await tap(t, 'یوسف لوګري', at: 0);
    expect(e.child!.id, 25);
    await tap(t, 'فیس', at: 0);
    expect(find.text('د یوسف لوګري پاتې فیس'), findsOneWidget);
    await closeShot(t, e);
  });

  testWidgets('د حاضرۍ ورځ ← جزئیات او مخکنۍ میاشت', (t) async {
    final e = await open(t, 'parent');
    await t.tap(find.byType(NavigationDestination).at(1));
    await t.pumpAndSettle();
    expect(find.text('جدي ۱۴۰۵'), findsOneWidget);
    await t.tap(find.byTooltip('مخکنۍ میاشت'));
    await t.pumpAndSettle();
    expect(find.text('قوس ۱۴۰۵'), findsOneWidget);
    await closeShot(t, e);
  });

  testWidgets('مدیر: غیرحاضر ← د ټولو کورونو خبر', (t) async {
    final e = await open(t, 'manager');
    await tap(t, 'غیرحاضر', at: 0);
    final n = e.current!.absent.length;
    await tap(t, '${num_(n)} کورونو ته خبر ورکړئ');
    await tap(t, 'هو، خبر يې کړئ');
    final (kind, body) = school.asked.single;
    expect(kind, 'absent.notify');
    expect(body['ids'], hasLength(n));
    expect(body['on'], isoOf(fixtureNow));
    await closeShot(t, e);
  });

  testWidgets('مدیر: رخصتي منل او نه منل (له دلیل سره)', (t) async {
    final e = await open(t, 'manager');
    school.awake = false;
    await t.tap(find.byType(NavigationDestination).at(2));
    await t.pumpAndSettle();
    final open_ = e.current!.leaves.where((l) => l.status == 'pending');
    final first = open_.first.id;
    await tap(t, 'ومنئ', at: 0);
    expect(school.asked.last.$2, {'id': first, 'yes': true});
    await tap(t, 'مه يې منئ', at: 0);
    await t.enterText(find.byType(TextField), 'ازموینې دي');
    await tap(t, 'ځواب ولېږئ');
    final (_, body) = school.asked.last;
    expect(body['yes'], isFalse);
    expect(body['note'], 'ازموینې دي');
    expect(body['id'], isNot(first), reason: 'لومړۍ له لیسته وتلې');
    await closeShot(t, e);
  });

  testWidgets('مدیر: اعلان یوه ټولګي ته، پیغام یوه کور ته', (t) async {
    final e = await open(t, 'manager');
    await t.tap(find.byType(NavigationDestination).at(3));
    await t.pumpAndSettle();
    await tap(t, 'نوی اعلان', at: 0);
    final send = find.widgetWithText(FilledButton, 'ولېږئ');
    expect(t.widget<FilledButton>(send).onPressed, isNull, reason: 'تش متن');
    await tap(t, 'یو ټولګی…');
    await tap(t, 'متوسطه — الف');
    await t.enterText(find.byType(TextField), 'سبا کتابونه راوړئ');
    await t.pumpAndSettle();
    expect(find.text('متوسطه — الف: ټول کورونه'), findsOneWidget);
    await t.tap(send);
    await t.pumpAndSettle();
    await tap(t, 'هو، ولېږئ');
    expect(school.asked.single.$2, {'body': 'سبا کتابونه راوړئ', 'section': 2});

    await tap(t, 'نوی اعلان', at: 0);
    await tap(t, 'یو کور…');
    // ي/ی او د کلیمو ترتیب مهم نه دي.
    await t.enterText(find.byType(TextField), 'لوگری يوسف');
    await t.pumpAndSettle();
    await tap(t, 'یوسف لوګري');
    await t.enterText(find.byType(TextField), 'سلام');
    await t.pumpAndSettle();
    await t.tap(send);
    await t.pumpAndSettle();
    expect(school.asked.last.$2, {
      'body': 'سلام',
      'ids': [25],
    });
    await closeShot(t, e);
  });

  testWidgets('مدیر: د ادارې خبرتیا لوستل د زنګ شمېره ورکوي', (t) async {
    final e = await open(t, 'manager');
    expect(e.unread(e.current!), 4);
    await t.tap(find.byTooltip('خبرتیاوې'));
    await t.pumpAndSettle();
    expect(find.byType(AlertsPage), findsOneWidget);
    expect(e.unread(e.current!), 0);
    expect(school.asked.single.$1, 'noti.read');
    await closeShot(t, e);
  });

  testWidgets('تنظیمات: ژبه سمدلاسه، خبرتیا بندول، تړاو لرې کول', (t) async {
    final e = await open(t, 'parent');
    await t.tap(find.byTooltip('تنظیمات'));
    await t.pumpAndSettle();
    await tap(t, 'فیس');
    expect(e.prefs.muted, {'fee'});
    await tap(t, 'English');
    expect(find.text('Settings'), findsOneWidget);
    expect(
      Directionality.of(t.element(find.text('Settings'))),
      TextDirection.ltr,
    );
    expect(e.prefs.lang, 'en');
    await tap(t, 'Dark');
    expect(
      Theme.of(t.element(find.text('Settings'))).brightness,
      Brightness.dark,
    );
    final off = find.byTooltip('Disconnect');
    await t.ensureVisible(off);
    await t.pumpAndSettle();
    await t.tap(off);
    await t.pumpAndSettle();
    await tap(t, 'Yes, disconnect');
    expect(e.links, isEmpty);
    expect(find.byType(JoinPage), findsOneWidget);
    await closeShot(t, e);
  });

  testWidgets('لرې شوی تلیفون: معلومات پاتې، نوې بلنه يې خلاصوي', (t) async {
    final e = await open(t, 'parent');
    school.revoked = true;
    await e.refresh(e.current!);
    await t.pumpAndSettle();
    expect(find.text('معاذ لوګري'), findsWidgets);
    await tap(t, 'نوې بلنه لرم');
    expect(find.byType(JoinPage), findsOneWidget);
    await closeShot(t, e);
  });
}
