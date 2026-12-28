import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_link/school_link.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/leave_repository.dart';
import 'package:school_manager/data/repositories/message_repository.dart';
import 'package:school_manager/link/link_hub.dart';
import 'package:school_manager/link/link_store.dart';
import 'package:school_manager/server/link_api.dart';

import '../test/support/phone.dart';

/// د موبایل اپ د ازموینو ډیټا — **د پروګرام له ریښتینو پاکټونو**، نه په
/// لاس لیکل شوې. که د پاکټ بڼه بدله شي: دا بیا وځغلوه.
///   flutter test tool/make_demo_db.dart && flutter test tool/make_phone_fixture.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('د تلیفون ډیټا', () async {
    final copy = File('build/demo/phone.db');
    // د تېر ځل WAL پاتې وي، نوې کاپي يې بیا راښکلې شي.
    for (final end in ['', '-wal', '-shm']) {
      final f = File('${copy.path}$end');
      if (f.existsSync()) f.deleteSync();
    }
    File('build/demo/school.db').copySync(copy.path);
    final db = AppDatabase(NativeDatabase(copy));
    activeCalendarSystem = CalendarSystem.jalali;

    // وروستۍ ورځ چې حاضري لري = «نن».
    final last = await db
        .customSelect('SELECT MAX(date) AS d FROM attendances')
        .getSingle();
    final day = DateTime.fromMillisecondsSinceEpoch(last.read<int>('d') * 1000);
    final now = DateTime(day.year, day.month, day.day, 10, 20);

    // یو کور، دوه ماشومان: یو په حفظ کې، بل د فیس پور لري.
    const first = 4, second = 25;
    final g =
        (await db
                .customSelect(
                  'SELECT guardian_id AS g FROM student_guardians WHERE student_id = ?',
                  variables: [Variable.withInt(first)],
                )
                .getSingle())
            .read<int>('g');
    await db.customStatement(
      'UPDATE student_guardians SET guardian_id = ? WHERE student_id = ?',
      [g, second],
    );
    await db.customStatement(
      "UPDATE students SET first_name = 'یوسف', last_name = 'لوګري', father_name = 'گل احمد' WHERE id = ?",
      [second],
    );
    await db.customStatement(
      "UPDATE attendances SET status = 'present' WHERE student_id = ? AND date = ?",
      [first, last.read<int>('d')],
    );
    final leaves = LeaveRepository(db);
    final done = await leaves.request(
      studentId: first,
      reasonType: 'sick',
      reasonText: 'تبه لري، ډاکټر ورته د دوو ورځو آرام ویلی.',
      fromDate: day.subtract(const Duration(days: 12)),
      toDate: day.subtract(const Duration(days: 11)),
      requestedVia: 'parent_app',
    );
    await db.customStatement(
      "UPDATE leave_requests SET status = 'approved', decision_note = ? WHERE id = ?",
      ['روغ دې شي. سبقونه به ورسره بیا ووایو.', done],
    );
    await leaves.request(
      studentId: second,
      reasonType: 'travel',
      reasonText: 'د تره واده ته ځو.',
      fromDate: day.add(const Duration(days: 2)),
      toDate: day.add(const Duration(days: 4)),
      requestedVia: 'parent_app',
    );
    final hub = _Hub(db: db, instance: 'a' * 32, now: () => now, port: 0);
    await hub.start();
    final net = clientFor(buildLinkApi(hub.server));
    Future<PhoneLink> join(Ticket t, String name) async {
      final l = await joinPhone(hub.linkOf(t)!, client: net, device: name);
      await l.sync(client: net, now: now);
      return l;
    }

    final parent = await join((await hub.inviteParents([g])).single, 'A14');
    await MessageRepository(db).announce(
      body:
          'درنو والدینو! د پنجشنبې په ورځ سهار ۹ بجې د ښوونځي په تالار کې د والدینو غونډه ده.',
      byUserId: 1,
      now: now.subtract(const Duration(hours: 1)),
    );
    await hub.refresh();
    await parent.sync(client: net, now: now);
    final boss = await join(await hub.inviteManager(1), 'Pixel');

    final out = File('../mobile/test/fixtures/school.json')
      ..parent.createSync(recursive: true);
    out.writeAsStringSync(
      jsonEncode({
        'now': now.toIso8601String(),
        'parent': parent.toJson(),
        'manager': boss.toJson(),
      }),
    );
    printOnFailure('$g');
    expect(parent.part('head')['children'], hasLength(2));
    await hub.stop();
    hub.dispose();
    await db.close();
  });
}

/// پته ثابته ده — د دې کمپیوټر شبکه فایل ته نه ځي.
class _Hub extends LinkHub {
  _Hub({
    required super.db,
    required super.instance,
    required super.now,
    required super.port,
  }) : super(discovery: false, lanLookup: (_) async => const []);

  @override
  LinkRoutes get routes =>
      LinkRoutes(relay: null, lan: [Uri.parse('http://192.168.1.20:8787')]);
}
