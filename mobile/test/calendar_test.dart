import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager_mobile/app.dart';
import 'package:school_manager_mobile/core/api_client.dart';
import 'package:school_manager_mobile/core/calendar.dart';
import 'package:school_manager_mobile/core/session_store.dart';
import 'package:school_manager_mobile/core/strings.dart';

import 'app_test.dart' show MemoryStore;
import 'fake_server.dart';

/// د ښوونځي کلیز په اپ کې — نومونه، میاشتې، او دا چې هېڅ پرده خامه
/// میلادي نېټه نه ښیي.
void main() {
  tearDown(() => schoolCalendar.value = SchoolCalendar.jalali);
  const ps = MLocale.ps;

  test('شمسي: ۲۲ ثور ۱۴۰۵', () {
    expect(isoLong('2026-05-12', ps), '۲۲ ثور ۱۴۰۵');
    expect(isoLong('نا معلوم', ps), 'نا معلوم');
  });

  test('موده: یوه ورځ یو ځل؛ د کال بدلون دواړه کلونه لیکي', () {
    final a = DateTime(2026, 5, 12);
    expect(dateRange(a, a, ps), '۲۲ ثور ۱۴۰۵');
    expect(dateRange(a, DateTime(2026, 5, 14), ps), '۲۲ ثور – ۲۴ ثور ۱۴۰۵');
    expect(
      dateRange(DateTime(2026, 3, 20), DateTime(2026, 3, 21), ps),
      '۲۹ حوت ۱۴۰۴ – ۱ حمل ۱۴۰۵',
    );
  });

  test('میاشت: لومړۍ ورځ، شمېر، مخکې او وروسته', () {
    final m = CalMonth.of(DateTime(2026, 5, 12));
    expect(m.first, DateTime(2026, 4, 21));
    expect(m.days, 31);
    expect(m.key, '1405-02');
    expect(m.day(22), DateTime(2026, 5, 12));
    expect(m.shift(-2).key, '1404-12');
    expect(m.shift(-2).days, 29);
    expect(m.shift(11).key, '1406-01');
  });

  test('قمري او میلادي هم', () {
    for (final (c, days) in [
      (SchoolCalendar.hijri, 30),
      (SchoolCalendar.gregorian, 31),
    ]) {
      schoolCalendar.value = c;
      final m = CalMonth.of(DateTime(2026, 5, 12));
      expect(m.days, lessThanOrEqualTo(days));
      expect(CalMonth.of(m.first).key, m.key);
      expect(CalMonth.of(m.day(m.days)).key, m.key);
      expect(CalMonth.of(m.day(m.days + 1)).key, m.shift(1).key);
    }
    schoolCalendar.value = SchoolCalendar.gregorian;
    expect(isoLong('2026-05-12', ps), '۱۲ می ۲۰۲۶');
  });

  group('پردې', () {
    late FakeServer server;
    setUp(() => server = FakeServer());

    Future<void> open(WidgetTester t, String role) async {
      await t.binding.setSurfaceSize(const Size(412, 892));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        SchoolManagerMobile(
          store: MemoryStore(
            SchoolSession(
              baseUrl: 'http://x',
              token: 't',
              role: role,
              school: 'د نور لیسه',
              deviceName: 'd',
              guardianId: role == 'parent' ? 7 : null,
            ),
          ),
          clientFactory: (s) => ApiClient(
            baseUrl: s.baseUrl,
            token: s.token,
            client: server.client,
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    final raw = find.textContaining(RegExp('[0-9۰-۹]{4}-[0-9۰-۹]{2}-'));

    testWidgets('د اجازې غوښتنې شمسي نېټې لري', (t) async {
      await open(t, 'manager');
      await t.tap(find.text('د تصویب په تمه اجازې').last);
      await t.pumpAndSettle();
      expect(find.textContaining('۲۲ ثور – ۲۴ ثور ۱۴۰۵'), findsOneWidget);
      expect(find.textContaining('(۱ ورځ)'), findsOneWidget);
      expect(raw, findsNothing);
    });

    testWidgets('که ښوونځی کلیز بدل کړي، اپ هم بدلېږي', (t) async {
      server.calendar = 'gregorian';
      await open(t, 'manager');
      await t.tap(find.text('د تصویب په تمه اجازې').last);
      await t.pumpAndSettle();
      expect(find.textContaining('۱۲ می – ۱۴ می ۲۰۲۶'), findsOneWidget);
    });

    testWidgets('د حاضرۍ میاشت: ثور، بیا حمل', (t) async {
      await open(t, 'parent');
      await t.tap(find.text('حاضري').last);
      await t.pumpAndSettle();
      expect(find.text('ثور ۱۴۰۵'), findsOneWidget);
      expect(find.byKey(const ValueKey('day-31')), findsOneWidget);
      await t.tap(find.byTooltip('مخکنۍ میاشت'));
      await t.pumpAndSettle();
      expect(find.text('حمل ۱۴۰۵'), findsOneWidget);
    });

    testWidgets('د رخصتۍ موده د ښوونځي په کلیز ټاکل کېږي', (t) async {
      await open(t, 'parent');
      await t.tap(find.text('د اجازې غوښتنه').last);
      await t.pumpAndSettle();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      expect(find.text(dateLong(today, ps)), findsOneWidget);

      await t.tap(find.byIcon(Icons.date_range_rounded));
      await t.pumpAndSettle();
      // راتلونکې میاشت: له ۳مې تر ۵مې.
      await t.tap(find.byTooltip('راتلونکې میاشت'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('day-3')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('day-5')));
      await t.pumpAndSettle();
      final m = CalMonth.of(today).shift(1);
      final label = dateRange(m.day(3), m.day(5), ps);
      expect(find.text(label), findsOneWidget);
      await t.tap(find.text('وټاکه'));
      await t.pumpAndSettle();
      expect(find.text(label), findsOneWidget);

      await t.tap(find.text('غوښتنه ولېږه'));
      await t.pumpAndSettle();
      String iso(DateTime d) => d.toIso8601String().substring(0, 10);
      expect(server.leaveSent!['fromDate'], iso(m.day(3)));
      expect(server.leaveSent!['toDate'], iso(m.day(5)));
    });
  });
}
