import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_link/school_link.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/link/link_hub.dart';

/// **ټوله لاره، بې هېڅ دروغینې ټوټې:** د دې پروګرام اصلي کوډ + اصلي
/// SQLite ↔ اصلي پوست‌بکس (`node relay/server.mjs`) ↔ د موبایل د اپ اصلي
/// انجن (`mobile/test/live_test.dart`، په بله پروسه کې، د خپل ډیسک او
/// شبکې سره).
///
///   flutter test tool/make_demo_db.dart && flutter test tool/live_link.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  test('ښوونځی ↔ پوست‌بکس ↔ دوه تلیفونونه', () async {
    final work = Directory.systemTemp.createTempSync('live-');
    addTearDown(() => work.deleteSync(recursive: true));
    final copy = File('build/demo/school.db').copySync('${work.path}/s.db');
    AppDatabase open() => AppDatabase(NativeDatabase(copy));
    activeCalendarSystem = CalendarSystem.jalali;

    Process? post;
    var postPort = 0;
    Future<void> startPost() async {
      post = await Process.start(
        'node',
        ['../relay/server.mjs'],
        environment: {'PORT': '$postPort', 'DB': '${work.path}/post.db'},
      );
      final said = await post!.stdout.transform(utf8.decoder).first;
      postPort = int.parse(said.trim().split(':').last);
    }

    Future<void> stopPost() async {
      post?.kill();
      await post?.exitCode;
      post = null;
    }

    await startPost();
    addTearDown(stopPost);

    var db = open();
    LinkHub makeHub() => LinkHub(
      db: db,
      instance: Secret.hash('live').substring(0, 32),
      now: DateTime.now,
      port: 0,
      discovery: false,
    );
    LinkHub? hub = makeHub();
    await hub.start();
    await hub.setRelay('http://127.0.0.1:$postPort');
    Future<void> stopSchool() async {
      await hub?.stop();
      hub?.dispose();
      hub = null;
    }

    addTearDown(() async {
      await stopSchool();
      await db.close();
    });

    const child = 4;
    final g = await db
        .customSelect(
          'SELECT guardian_id AS g FROM student_guardians WHERE student_id = ?',
          variables: [Variable.withInt(child)],
        )
        .getSingle();
    final parent = await hub!.inviteParents([g.read<int>('g')]);
    final boss = await hub!.inviteManager(1);
    await hub!.sync();

    // د تلیفون ازموینه د ښوونځي «لاسونه» له دې ځایه خوځوي.
    final remote = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => remote.close(force: true));
    remote.listen((q) async {
      Object? out = true;
      try {
        final body = await utf8.decoder.bind(q).join();
        switch (q.uri.path) {
          case '/sql':
            final rows = await db.customSelect(body).get();
            out = [for (final r in rows) r.data];
          case '/do':
            await db.customStatement(body);
            // د پروګرام هر عادي بدلون همداسې خبر ورکوي.
            db.markTablesUpdated(db.allTables);
          case '/look':
            // پروګرام پخپله هره دقیقه پوست‌بکس ته ګوري؛ دلته تمه نه کوو.
            await hub?.sync();
          case '/revoke':
            await hub!.store.revoke(int.parse(body), now: DateTime.now());
            await hub!.sync();
          case '/post-off':
            await stopPost();
          case '/post-on':
            await startPost();
            // د ناکامو هڅو تر منځ وقفه تر لسو دقیقو رسېږي — دلته يې نه غواړو.
            await hub!.sync();
          case '/school-off':
            await stopSchool();
          case '/school-on':
            hub = makeHub();
            await hub!.start();
        }
      } on Object catch (e) {
        out = '$e';
      }
      q.response.write(jsonEncode(out));
      await q.response.close();
    });

    final phone = await Process.run(
      'flutter',
      ['test', '--no-pub', 'test/live_test.dart', '-r', 'expanded'],
      workingDirectory: '../mobile',
      environment: {
        'LIVE': jsonEncode({
          'parent': '${hub!.linkOf(parent.single)}',
          'boss': '${hub!.linkOf(boss)}',
          'remote': 'http://127.0.0.1:${remote.port}',
          'child': child,
        }),
      },
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    // ignore: avoid_print
    print(phone.stdout);
    expect(phone.exitCode, 0, reason: '${phone.stderr}');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
