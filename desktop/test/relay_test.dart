import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:school_link/school_link.dart';
import 'package:school_manager/data/db/backup.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/message_repository.dart';
import 'package:school_manager/data/repositories/student_repository.dart';
import 'package:school_manager/link/link_hub.dart';
import 'package:school_manager/link/relay_sync.dart';

import 'support/phone.dart';

/// **له لرې کوره** — ریښتینی پوست‌بکس (`relay/server.mjs`)، ریښتینی
/// کمپیوټر، ریښتینی د تلیفون انجن، ریښتینې شبکه (127.0.0.1).
///
/// Node ته اړتیا لري (CI يې لري). که نه وي، ازموینه پرېښودل کېږي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final node = _hasNode();

  late Directory dir;
  late _Relay relay;
  late AppDatabase db;
  late LinkHub hub;
  final clock = DateTime(2026, 5, 12, 8, 30);

  /// تلیفون په کور کې: د ښوونځي Wi‑Fi نشته.
  LinkHub makeHub(AppDatabase db, [String pc = 'a']) => LinkHub(
    db: db,
    instance: Secret.hash(pc).substring(0, 32),
    now: () => clock,
    port: 0,
    discovery: false,
    lanLookup: (_) async => const [],
  );

  setUp(() async {
    if (!node) return;
    dir = await Directory.systemTemp.createTemp('relay');
    relay = await _Relay.start(p.join(dir.path, 'postbox.db'));
    db = AppDatabase.atPath(p.join(dir.path, 'school.db'));
    await db
        .into(db.schools)
        .insert(SchoolsCompanion.insert(name: 'د نور لیسه'));
    await MessageRepository(db).ensureDefaultTemplates();
    await db
        .into(db.appUsers)
        .insert(
          AppUsersCompanion.insert(
            username: 'admin',
            fullName: 'مدیر',
            passwordHash: 'x',
            passwordSalt: 'x',
            role: 'admin',
          ),
        );
    hub = makeHub(db);
    await hub.start();
    await hub.setRelay(relay.url);
    await _settle(hub);
  });

  tearDown(() async {
    if (!node) return;
    await hub.stop();
    hub.dispose();
    await db.close();
    await relay.stop();
    await dir.delete(recursive: true);
  });

  void run(String name, Future<void> Function() body) =>
      test(name, body, skip: node ? false : 'Node نشته');

  Future<int> guardianOf(int student) async => (await (db.select(
    db.studentGuardians,
  )..where((g) => g.studentId.equals(student))).get()).first.guardianId;

  Future<PhoneLink> parent(int student) async {
    final t = await hub.inviteParents([await guardianOf(student)]);
    await _sync(hub);
    final link = hub.linkOf(t.single)!;
    expect(link, startsWith(relay.url));
    return joinPhone(link);
  }

  Future<void> absent(int id) => db
      .into(db.attendances)
      .insert(
        AttendancesCompanion.insert(
          studentId: id,
          date: DateTime(2026, 5, 12),
          status: 'absent',
        ),
      );

  // ═════════════════════════════════════════════════════════

  run('له کوره: نښلول، حاضري، غوښتنه او ځواب — بې له Wi‑Fi', () async {
    expect(hub.online, isTrue);
    final a = await _admit(db, 'زرمینه');
    final phone = await parent(a);
    expect(phone.relay.toString(), relay.url);

    // د ښوونځي کمپیوټر **بند** دی، او کور بیا هم خپل معلومات اخلي.
    await hub.stop();
    var r = await phone.sync();
    expect(r.lan, isFalse);
    expect(phone.part('head')['children'], hasLength(1));
    expect(phone.schoolSeen, isNotNull);

    // غوښتنه په پوست‌بکس کې انتظار کوي.
    phone.ask('leave.new', {'child': a, 'from': '2026-05-13', 'type': 'sick'});
    r = await phone.sync();
    expect(r.answers, isEmpty);
    expect(phone.queue.single.sent, isTrue);

    // کمپیوټر چالان شو.
    await hub.start();
    await _settle(hub);
    r = await phone.sync();
    expect(r.answers.single.ok, isTrue);
    expect(phone.items('leave').single['status'], 'pending');
    expect((await hub.store.devices()).single.name, 'Samsung A14');

    await absent(a);
    await _sync(hub);
    r = await phone.sync();
    expect(r.changed, {'att:$a'});
  });

  run('پوست‌بکس هېڅ نوم، پیغام، کوډ یا کلي نه ویني', () async {
    final a = await _admit(db, 'زرمینه');
    await absent(a);
    final phone = await parent(a);
    await _sync(hub);
    await MessageRepository(db).notifyAbsentees(
      date: DateTime(2026, 5, 12),
      studentIds: [a],
      byUserId: 1,
      schoolName: 'د نور لیسه',
    );
    phone.ask('leave.new', {
      'child': a,
      'from': '2026-05-13',
      'text': 'ناروغي',
    });
    await phone.sync();
    await _sync(hub);
    await phone.sync();
    expect(phone.items('msg').single['body'], contains('زرمینه'));

    final box = (await db.select(db.linkBoxes).get()).single;
    final invite = (await db.select(db.linkInvites).get()).single;
    final bytes = [
      for (final f in dir.listSync().whereType<File>())
        if (p.basename(f.path).startsWith('postbox')) ...await f.readAsBytes(),
    ];
    expect(bytes.length, greaterThan(4000));
    final text = latin1.decode(bytes);
    for (final secret in [
      'زرمینه',
      'نور لیسه',
      'ناروغي',
      'absent',
      'Samsung',
      box.key,
      invite.code,
      phone.token,
      (await hub.store.identity()).secret,
    ]) {
      expect(
        text.contains(latin1.decode(utf8.encode(secret))),
        isFalse,
        reason: secret,
      );
    }
  });

  run('ځواب په لار کې ورک شو → هېڅ نه ورکېږي، هېڅ دوه ځله نه', () async {
    final a = await _admit(db, 'احمد');
    final phone = await parent(a);
    await phone.sync();
    await absent(a);
    relay.dropNext = true;
    await _sync(hub);
    expect(hub.relayError?.problem, RelayProblem.offline);
    await _sync(hub);
    expect(hub.relayError, isNull);
    expect((await phone.sync()).changed, {'att:$a'});
    // ډیټابیس روغ دی — «زوړ بیک‌اپ» مه ګڼه.
    expect(
      await db.select(db.linkParts).get(),
      everyElement(isA<LinkPart>().having((x) => x.hash, 'hash', isNotEmpty)),
    );
  });

  run('زوړ بیک‌اپ بېرته راغی: زاړه او نوي تلیفونونه دواړه روغ', () async {
    final a = await _admit(db, 'احمد');
    final old = await parent(a);
    await _sync(hub);
    await old.sync();

    final path = p.join(dir.path, 'school.db');
    final backups = Directory(p.join(dir.path, 'backups'))..createSync();
    final saved = await DatabaseBackup.create(
      db: db,
      databasePath: path,
      targetDir: backups.path,
    );
    expect(saved, isA<BackupOk>());

    // له بیک‌اپ وروسته: بل تلیفون، او یوه حاضري.
    final late = await joinPhone(
      hub.linkOf((await hub.inviteParents([await guardianOf(a)])).single)!,
      device: 'Nokia',
    );
    await absent(a);
    await _sync(hub);
    await _sync(hub);
    await late.sync();
    await old.sync();
    expect(late.part('att:$a')['days'], hasLength(1));

    await hub.stop();
    hub.dispose();
    await db.close();
    final r = await DatabaseBackup.restore(
      backupPath: (saved as BackupOk).file.path,
      databasePath: path,
    );
    expect(r, isA<RestoreOk>(), reason: r is RestoreFailed ? r.reason : null);
    db = AppDatabase.atPath(path);
    hub = makeHub(db);
    await hub.start(restored: true);
    await _settle(hub);
    await _sync(hub);
    expect(hub.relayError, isNull);

    // دواړه د بیک‌اپ حالت اخلي، او دواړه د ښوونځي په لیست کې دي.
    for (final phone in [old, late]) {
      await phone.sync();
      expect(phone.part('att:$a')['days'], isEmpty, reason: phone.token);
    }
    expect([
      for (final d in await hub.store.devices()) d.name,
    ], unorderedEquals(['Samsung A14', 'Nokia']));
  });

  run('همدا ډیټابیس پر بل کمپیوټر: یوازې یو يې رسمي دی', () async {
    final a = await _admit(db, 'احمد');
    final phone = await parent(a);
    await phone.sync();
    await hub.stop();
    hub.dispose();
    hub = makeHub(db, 'b');
    await hub.start();
    await _settle(hub);
    expect(hub.relayError?.problem, RelayProblem.otherComputer);
    expect(hub.relayError?.seen, isNotNull);
    expect(hub.online, isFalse);

    await absent(a);
    await hub.sync(takeover: true);
    await _settle(hub);
    expect(hub.online, isTrue);
    expect((await phone.sync()).changed, contains('att:$a'));
  });

  run('پوست‌بکس له منځه ولاړ، نوی راغی: تلیفون نوی کوډ نه غواړي', () async {
    final a = await _admit(db, 'احمد');
    final phone = await parent(a);
    await _sync(hub);
    await phone.sync();
    final port = relay.port;
    await relay.stop();
    for (final f in dir.listSync().whereType<File>()) {
      if (p.basename(f.path).startsWith('postbox')) f.deleteSync();
    }
    relay = await _Relay.start(p.join(dir.path, 'postbox.db'), port: port);
    // ښوونځی لا نه دی راغلی: تلیفون دې ځان «لرې شوی» ونه ګڼي.
    await expectLater(phone.sync(), throwsA(isA<LinkFailure>()));
    expect(phone.revoked, isFalse);
    await absent(a);
    await _sync(hub);
    await _sync(hub);
    expect((await phone.sync()).changed, contains('att:$a'));
  });

  run('ښوونځی تلیفون لرې کوي → له لرې هم پرې کېږي', () async {
    final a = await _admit(db, 'احمد');
    final phone = await parent(a);
    await _sync(hub);
    await hub.store.revoke((await hub.store.devices()).single.id, now: clock);
    await _sync(hub);
    await expectLater(phone.sync(), throwsA(isA<LinkFailure>()));
    expect(phone.revoked, isTrue);
  });

  run('کور پخپله ووت → د ښوونځي له لیسته هم وځي', () async {
    final a = await _admit(db, 'احمد');
    final phone = await parent(a);
    await _sync(hub);
    await phone.leave();
    await _sync(hub);
    expect(await hub.store.devices(), isEmpty);
  });

  run('انټرنټ بند، بیا راغی: هر څه پخپله رسېږي', () async {
    final a = await _admit(db, 'احمد');
    final phone = await parent(a);
    await _sync(hub);
    await phone.sync();
    final port = relay.port;
    await relay.stop();
    await absent(a);
    await _sync(hub);
    expect(hub.relayError?.problem, RelayProblem.offline);
    await expectLater(phone.sync(), throwsA(isA<LinkFailure>()));
    // زاړه معلومات پاتې دي.
    expect(phone.part('head')['children'], hasLength(1));
    relay = await _Relay.start(p.join(dir.path, 'postbox.db'), port: port);
    await _sync(hub);
    expect(hub.online, isTrue);
    expect((await phone.sync()).changed, {'att:$a'});
  });

  run('ناسمه پته نه ثبتېږي', () async {
    final before = hub.routes.relay;
    await expectLater(
      hub.setRelay('http://127.0.0.1:1'),
      throwsA(isA<RelayFailure>()),
    );
    expect(hub.routes.relay, before);
    expect(LinkHub.parseRelay('http://example.com'), isNull);
    expect(
      '${LinkHub.parseRelay('post.example.com')}',
      'https://post.example.com',
    );
  });

  run('ټول ښوونځی: ۳۰۰ کورونه یوځای بلل کېږي', () async {
    final ids = <int>[];
    for (var i = 0; i < 300; i++) {
      ids.add(await guardianOf(await _admit(db, 'شاګرد $i')));
    }
    final w = Stopwatch()..start();
    final tickets = await hub.inviteParents(ids);
    await _sync(hub);
    // ignore: avoid_print
    print('۳۰۰ کورونه: ${w.elapsedMilliseconds} ms');
    expect(hub.relayError, isNull);
    expect({for (final t in tickets) t.code}, hasLength(300));
    final phone = await joinPhone(hub.linkOf(tickets[217])!);
    await phone.sync();
    expect(
      ((phone.part('head')['children'] as List).single as Map)['name'],
      'شاګرد 217',
    );
  });
}

bool _hasNode() {
  try {
    final r = Process.runSync('node', ['--version']);
    final major = int.tryParse(
      '${r.stdout}'.replaceFirst('v', '').split('.')[0],
    );
    return r.exitCode == 0 && (major ?? 0) >= 22;
  } on ProcessException {
    return false;
  }
}

/// ریښتینی پوست‌بکس په بله پروسه کې. مخې ته يې یوه نرۍ دروازه ده چې
/// ازموینه د «ځواب ورک شو» حالت جوړولی شي.
class _Relay {
  final Process process;
  final HttpServer front;
  bool dropNext = false;
  _Relay(this.process, this.front, this._back);
  final int _back;

  int get port => front.port;
  String get url => 'http://127.0.0.1:$port';

  static Future<_Relay> start(String file, {int port = 0}) async {
    final p = await Process.start(
      'node',
      ['--no-warnings', '../relay/server.mjs'],
      environment: {'PORT': '0', 'DB': file},
    );
    final lines = p.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    unawaited(p.stderr.transform(utf8.decoder).forEach(stderr.write));
    final ready = Completer<int>();
    lines.listen((l) {
      if (l.startsWith('postbox') && !ready.isCompleted) {
        ready.complete(int.parse(l.split(':').last));
      }
    });
    final back = await ready.future.timeout(const Duration(seconds: 30));
    final front = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    final r = _Relay(p, front, back);
    front.listen(r._pass);
    return r;
  }

  Future<void> _pass(HttpRequest q) async {
    final body = await q.fold(<int>[], (a, b) => a..addAll(b));
    final c = HttpClient();
    try {
      final out = await c.openUrl(
        q.method,
        Uri.parse('http://127.0.0.1:$_back${q.uri}'),
      );
      q.headers.forEach((k, v) {
        if (k != 'host' && k != 'content-length') out.headers.set(k, v);
      });
      out
        ..contentLength = body.length
        ..add(body);
      final r = await out.close();
      final bytes = await r.fold(<int>[], (a, b) => a..addAll(b));
      if (dropNext && q.uri.path == '/v1/sync') {
        dropNext = false;
        (await q.response.detachSocket(writeHeaders: false)).destroy();
        return;
      }
      q.response
        ..statusCode = r.statusCode
        ..headers.contentType = r.headers.contentType
        ..add(bytes);
      await q.response.close();
    } finally {
      c.close();
    }
  }

  Future<void> stop() async {
    await front.close(force: true);
    process.kill();
    await process.exitCode;
  }
}

Future<void> _settle(LinkHub hub) async {
  for (var i = 0; i < 6000; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (!hub.syncing) return;
  }
}

Future<void> _sync(LinkHub hub) async {
  await _settle(hub);
  await hub.sync();
  await _settle(hub);
}

var _no = 0;
Future<int> _admit(AppDatabase db, String name) => StudentRepository(db).admit(
  student: StudentsCompanion.insert(
    admissionNo: '1405-${++_no}',
    firstName: name,
    fatherName: 'پلار',
    gender: 'male',
  ),
  guardians: [
    GuardiansCompanion.insert(
      fullName: 'د $name پلار',
      relation: 'father',
      phone: const Value('0700123456'),
    ),
  ],
  byUserId: 1,
  byUserName: 'admin',
);
