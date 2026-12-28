import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:school_link/school_link.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/academic_repository.dart';
import 'package:school_manager/data/repositories/exam_repository.dart';
import 'package:school_manager/data/repositories/fee_repository.dart';
import 'package:school_manager/data/repositories/message_repository.dart';
import 'package:school_manager/data/repositories/student_repository.dart';
import 'package:school_manager/link/link_hub.dart';
import 'package:school_manager/link/link_store.dart';
import 'package:school_manager/server/link_api.dart';
import 'package:school_manager/server/local_server.dart';

import 'support/phone.dart';

/// **د ښوونځي کمپیوټر او د کور تلیفون** — له کوډه تر ځوابه.
///
/// د تلیفون خوا هماغه ریښتینی کوډ دی چې د موبایل اپ يې کاروي
/// (`PhoneLink`)، یوازې د شبکې پر ځای مستقیم `Handler` ته ځي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // ریښتینې شبکه (127.0.0.1) — د ویجیټ ازموینو تلواله يې بندوي.
  HttpOverrides.global = null;
  late AppDatabase db;
  late LinkHub hub;
  late http.Client net;
  final clock = DateTime(2026, 5, 12, 8, 30);
  final today = DateTime(2026, 5, 12);

  LinkHub makeHub(AppDatabase db, {String instance = 'a'}) => LinkHub(
    db: db,
    instance: Secret.hash(instance).substring(0, 32),
    now: () => clock,
    port: 0,
    discovery: false,
    lanLookup: (port) async => [
      const LanEndpoint(
        interfaceName: 'wlan',
        address: '192.168.1.20',
        port: 8787,
      ),
    ],
  );

  setUp(() async {
    activeCalendarSystem = CalendarSystem.jalali;
    db = AppDatabase.memory();
    await db
        .into(db.schools)
        .insert(SchoolsCompanion.insert(name: 'د نور لیسه'));
    await MessageRepository(db).ensureDefaultTemplates();
    await AcademicRepository(db).seedDefaults(
      yearLabel: '1405',
      startsOn: DateTime(2026, 1, 1),
      endsOn: DateTime(2026, 12, 31),
    );
    hub = makeHub(db);
    await hub.start();
    await _settle(hub);
    net = clientFor(buildLinkApi(hub.server));
  });

  tearDown(() async {
    await hub.stop();
    hub.dispose();
    await db.close();
    activeCalendarSystem = null;
  });

  Future<int> guardianOf(int student) async => (await (db.select(
    db.studentGuardians,
  )..where((g) => g.studentId.equals(student))).get()).first.guardianId;

  Future<PhoneLink> parent(int student, {String device = 'A14'}) async {
    final t = await hub.inviteParents([await guardianOf(student)]);
    await _settle(hub);
    return joinPhone(hub.linkOf(t.single)!, client: net, device: device);
  }

  Future<PhoneLink> manager([int user = 1]) async {
    final t = await hub.inviteManager(user);
    await _settle(hub);
    return joinPhone(hub.linkOf(t)!, client: net, device: 'Pixel');
  }

  Future<void> absent(List<int> ids) async {
    for (final id in ids) {
      await db
          .into(db.attendances)
          .insert(
            AttendancesCompanion.insert(
              studentId: id,
              date: today,
              status: 'absent',
            ),
          );
    }
  }

  // ═════════════════════════════════════════════════════════

  group('بلنه', () {
    test('کوډ، بیا د کور معلومات — نوم، ټولګی، د ښوونځي نوم', () async {
      final id = await _admit(db, 'احمد');
      final phone = await parent(id);
      expect(phone.role, 'parent');
      expect(phone.schoolName, 'د نور لیسه');
      expect(phone.person, 'د احمد پلار');
      expect(phone.since, 0);

      final r = await phone.sync(client: net);
      expect(r.lan, isTrue);
      final child = (phone.part('head')['children'] as List).single as Map;
      expect(child['name'], 'احمد');
      expect(child['class'], isNotEmpty);
      expect(phone.part('head')['school'], containsPair('cal', 'jalali'));
      expect(phone.part('net')['lan'], ['http://192.168.1.20:8787']);
    });

    test('ناسم، نه‌پېژندل شوی، او تر حده زیات کوډ', () async {
      final id = await _admit(db, 'احمد');
      expect(
        () => joinPhone(
          'http://192.168.1.20:8787/j#${InviteCode.create()}',
          client: net,
        ),
        throwsA(_problem(LinkProblem.unknownCode)),
      );
      final t = (await hub.inviteParents([await guardianOf(id)])).single;
      final link = hub.linkOf(t)!;
      for (var i = 0; i < LinkStore.parentPhones; i++) {
        await joinPhone(link, client: net);
      }
      await expectLater(
        joinPhone(link, client: net),
        throwsA(_problem(LinkProblem.usedUp)),
      );
      // د بل کور بلنه لا کار کوي، او نوې بلنه د هماغه کور لپاره هم.
      final again = (await hub.inviteParents([await guardianOf(id)])).single;
      expect(again.code, isNot(t.code));
    });

    test(
      'ځواب په لار کې ورک شو: هماغه تلیفون بیا راځي، یو ځل ثبتېږي',
      () async {
        final id = await _admit(db, 'احمد');
        final t = (await hub.inviteParents([await guardianOf(id)])).single;
        final token = Secret.id(32);
        await joinPhone(hub.linkOf(t)!, client: net, token: token);
        await joinPhone(hub.linkOf(t)!, client: net, token: token);
        expect(await hub.store.devices(), hasLength(1));
      },
    );

    test('بیا چاپ شوې پاڼه هماغه کوډ لري؛ «نوی کوډ» زوړ تړي', () async {
      final id = await _admit(db, 'احمد');
      final g = await guardianOf(id);
      final a = (await hub.inviteParents([g])).single;
      final b = (await hub.inviteParents([g])).single;
      expect(b.code, a.code);
      final c = (await hub.inviteParents([g], fresh: true)).single;
      expect(c.code, isNot(a.code));
      await expectLater(
        joinPhone(hub.linkOf(a)!, client: net),
        throwsA(_problem(LinkProblem.usedUp)),
      );
      await joinPhone(hub.linkOf(c)!, client: net);
    });

    test('د مدیر کوډ یوازې یو تلیفون مني', () async {
      await _user(db);
      final t = await hub.inviteManager(1);
      await joinPhone(hub.linkOf(t)!, client: net);
      await expectLater(
        joinPhone(hub.linkOf(t)!, client: net),
        throwsA(_problem(LinkProblem.usedUp)),
      );
    });

    test('توکن په ډیټابیس کې نه ساتل کېږي؛ د تلیفون نوم لوستل کېږي', () async {
      final id = await _admit(db, 'احمد');
      final phone = await parent(id, device: 'Redmi Note 12');
      final d = (await hub.store.devices()).single;
      expect(d.name, 'Redmi Note 12');
      expect(d.tokenHash, Secret.hash(phone.token));
      expect(jsonEncode(d.toJson()), isNot(contains(phone.token)));
    });
  });

  group('تازه معلومات', () {
    test('یوازې بدله شوې برخه راځي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await phone.sync(client: net);
      expect((await phone.sync(client: net)).changed, isEmpty);

      await absent([a]);
      final r = await phone.sync(client: net);
      expect(r.changed, {'att:$a'});
      expect((phone.part('att:$a')['days'] as List).last, [
        '2026-05-12',
        'absent',
        null,
        null,
      ]);
    });

    test('یو کور د بل کور ماشوم هېڅکله نه ویني', () async {
      final a = await _admit(db, 'احمد');
      final b = await _admit(db, 'بلال');
      final phone = await parent(a);
      await absent([a, b]);
      await phone.sync(client: net);
      expect(jsonEncode(phone.parts), isNot(contains('بلال')));
      expect(phone.parts.keys.where((k) => k.endsWith(':$b')), isEmpty);
    });

    test('خپره شوې پایله راځي، نه‌خپره شوې نه', () async {
      final a = await _admit(db, 'احمد');
      final b = await _admit(db, 'بلال');
      final phone = await parent(a);
      final exam = await _exam(db, {a: 80, b: 90});
      await phone.sync(client: net);
      expect(phone.items('res:$a'), isEmpty);

      await ExamRepository(db).publish(exam, published: true);
      await phone.sync(client: net);
      final x = phone.items('res:$a').single;
      expect((x['rank'], x['of'], x['outcome']), (2, 2, 'passed'));
      expect((x['subjects'] as List).single, contains(80));

      // د **بل** شاګرد نمره بدله شي → زما مقام هم بدلېږي.
      await db.customUpdate(
        'UPDATE marks SET obtained = 40 WHERE student_id = ?',
        variables: [Variable<int>(b)],
        updates: {db.marks},
      );
      await phone.sync(client: net);
      expect(phone.items('res:$a').single['rank'], 1);
    });

    test('فیس او تادیه', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await FeeRepository(db).seedDefaultTypes();
      final type = (await db.select(db.feeTypes).get()).first;
      final bill = await db
          .into(db.feeInvoices)
          .insert(
            FeeInvoicesCompanion.insert(
              studentId: a,
              feeTypeId: type.id,
              academicYearId: (await AcademicRepository(db).currentYear())!.id,
              period: '1405-02',
              amount: 1000,
              dueDate: today,
            ),
          );
      await phone.sync(client: net);
      expect(_first(phone, 'fee:$a')['paid'], 0);
      await db
          .into(db.feePayments)
          .insert(
            FeePaymentsCompanion.insert(
              invoiceId: bill,
              amount: 400,
              receiptNo: 'R-1',
              paidOn: Value(today),
            ),
          );
      await phone.sync(client: net);
      expect(_first(phone, 'fee:$a')['paid'], 400);
    });

    test('ماشوم له کوره بېل شو → معلومات يې له تلیفونه هم ځي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await phone.sync(client: net);
      expect(phone.parts, contains('att:$a'));
      await (db.delete(
        db.studentGuardians,
      )..where((g) => g.studentId.equals(a))).go();
      await phone.sync(client: net);
      expect(phone.part('head')['children'], isEmpty);
      expect(phone.parts.keys.where((k) => k.endsWith(':$a')), isEmpty);
    });

    test('د تلیفون فایل ساتل او بیا لوستل هر څه ساتي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await phone.sync(client: net);
      final back = PhoneLink.parse(jsonDecode(jsonEncode(phone.toJson())))!;
      expect(back.toJson(), phone.toJson());
      expect((await back.sync(client: net)).changed, isEmpty);
    });
  });

  group('د کور غوښتنې', () {
    test('اجازه: غوښتل، د مدیر خبرتیا، منل، ځواب', () async {
      await _user(db);
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      final boss = await manager();
      phone.ask('leave.new', {
        'child': a,
        'type': 'sick',
        'text': 'تبه لري',
        'from': '2026-05-13',
        'to': '2026-05-14',
      });
      final r = await phone.sync(client: net);
      expect(r.answers.single.ok, isTrue);
      expect(phone.queue, isEmpty);
      expect(phone.items('leave').single['status'], 'pending');

      await boss.sync(client: net);
      final asked = boss.items('leave').single;
      expect((asked['name'], asked['text']), ('احمد', 'تبه لري'));
      expect(boss.items('noti').single['kind'], 'leave_request');

      boss.ask('leave.decide', {'id': asked['id'], 'yes': true, 'note': 'ښه'});
      expect((await boss.sync(client: net)).answers.single.ok, isTrue);
      await phone.sync(client: net);
      expect(phone.items('leave').single['status'], 'approved');
      expect(phone.items('leave').single['note'], 'ښه');

      // دویم مدیر ناوخته شو: پرېکړه لا شوې.
      boss.ask('leave.decide', {'id': asked['id'], 'yes': false});
      final late = await boss.sync(client: net);
      expect(late.answers.single.why, 'decided');
    });

    test('د بل ماشوم، ناسمې نېټې، او لا نه منل شوې غوښتنې لغوه', () async {
      final a = await _admit(db, 'احمد');
      final b = await _admit(db, 'بلال');
      final phone = await parent(a);
      phone
        ..ask('leave.new', {'child': b, 'type': 'sick', 'from': '2026-05-13'})
        ..ask('leave.new', {'child': a, 'type': 'x', 'from': '2020-01-01'})
        ..ask('leave.new', {
          'child': a,
          'from': '2026-05-15',
          'to': '2026-05-13',
        })
        ..ask('nonsense', {});
      final r = await phone.sync(client: net);
      expect([
        for (final x in r.answers) x.why,
      ], unorderedEquals(['child', 'dates', 'dates', 'unknown']));
      expect(await db.select(db.leaveRequests).get(), isEmpty);

      phone.ask('leave.new', {'child': a, 'from': '2026-05-13'});
      await phone.sync(client: net);
      phone.ask('leave.cancel', {'id': phone.items('leave').single['id']});
      expect((await phone.sync(client: net)).answers.single.ok, isTrue);
      expect(phone.items('leave'), isEmpty);
      expect(await db.select(db.appNotifications).get(), isEmpty);
    });

    test('هماغه غوښتنه دوه ځله ورسېږي → یو ځل اجرا کېږي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      phone.ask('leave.new', {'child': a, 'from': '2026-05-13'});
      final copy = PhoneLink.parse(jsonDecode(jsonEncode(phone.toJson())))!;
      await phone.sync(client: net);
      expect((await copy.sync(client: net)).answers.single.ok, isTrue);
      expect(await db.select(db.leaveRequests).get(), hasLength(1));
    });
  });

  group('مدیر', () {
    test('نن، غیرحاضران، «ټولو ته خبر ورکړه» → د کور تلیفون', () async {
      await _user(db);
      final a = await _admit(db, 'احمد');
      final b = await _admit(db, 'بلال');
      final phone = await parent(a);
      final boss = await manager();
      await absent([a, b]);
      await boss.sync(client: net);
      expect(boss.part('day')['absent'], 2);
      expect(boss.items('abs'), hasLength(2));

      boss.ask('absent.notify', {'on': '2026-05-12'});
      final r = await boss.sync(client: net);
      // د بلال کور اپ نه لري او د SMS دروازه نشته — رښتیا وايي.
      expect(r.answers.single.reply, containsPair('sent', 1));
      expect(r.answers.single.reply, containsPair('failed', 1));
      expect(boss.items('abs').where((x) => x['told'] == true), hasLength(1));

      final news = await phone.sync(client: net);
      expect(news.changed, contains('msg'));
      expect(phone.items('msg').single['body'], contains('احمد'));

      // لوستل د مدیر په تاریخچه کې ښکاري.
      phone.ask('msg.read', {
        'ids': [phone.items('msg').single['id']],
      });
      await phone.sync(client: net);
      expect(
        (await db.select(db.messages).get()).where((m) => m.status == 'read'),
        hasLength(1),
      );
    });

    test('اعلان: هر کور یو ځل، که څه هم دوه ماشومان ولري', () async {
      await _user(db);
      final a = await _admit(db, 'احمد');
      final b = await _admit(db, 'بلال');
      final g = await guardianOf(a);
      await db.customUpdate(
        'UPDATE student_guardians SET guardian_id = ? WHERE student_id = ?',
        variables: [Variable<int>(g), Variable<int>(b)],
        updates: {db.studentGuardians},
      );
      final phone = await parent(a);
      await phone.sync(client: net);
      expect(phone.part('head')['children'], hasLength(2));
      final boss = await manager();
      boss.ask('msg.send', {'body': 'سبا رخصتي ده'});
      expect(
        (await boss.sync(client: net)).answers.single.reply,
        containsPair('sent', 1),
      );
      await phone.sync(client: net);
      expect(phone.items('msg').single['kind'], 'announcement');
      expect(boss.items('sent').single['body'], 'سبا رخصتي ده');
    });

    test('اجازې د پروګرام هماغه دي: استاد پیغام نه شي لېږلی', () async {
      await _user(db);
      await _user(db, name: 'teacher', role: 'teacher');
      final t = await manager(2);
      await t.sync(client: net);
      expect(t.part('head')['can'], isNot(contains('messages.send')));
      expect(t.parts, isNot(contains('cash')));
      t.ask('msg.send', {'body': 'x'});
      expect((await t.sync(client: net)).answers.single.why, 'permission');
    });

    test('حساب بند شو → تلیفون يې نور څه نه اخلي', () async {
      await _user(db);
      final boss = await manager();
      await boss.sync(client: net);
      await (db.update(db.appUsers)..where((u) => u.id.equals(1))).write(
        const AppUsersCompanion(isActive: Value(false)),
      );
      boss.ask('absent.notify', {});
      expect((await boss.sync(client: net)).answers.single.why, 'revoked');
      final before = {...boss.parts};
      await absent([await _admit(db, 'احمد')]);
      await boss.sync(client: net);
      expect(boss.parts['day'], before['day']);
    });
  });

  group('تلیفون لرې کول', () {
    test('ښوونځی يې لرې کوي → تلیفون پوهېږي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await hub.store.revoke((await hub.store.devices()).single.id, now: clock);
      await expectLater(
        phone.sync(client: net),
        throwsA(_problem(LinkProblem.revoked)),
      );
      expect(phone.revoked, isTrue);
    });

    test('نا اشنا تلیفون «لرې شوی» نه دی — یوازې نه پېژندل کېږي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await db.delete(db.devices).go();
      await expectLater(
        phone.sync(client: net),
        throwsA(_problem(LinkProblem.unknownPhone)),
      );
      expect(phone.revoked, isFalse);
    });

    test('کور پخپله وځي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await phone.leave(client: net);
      expect(await hub.store.devices(), isEmpty);
    });
  });

  group('بیک‌اپ', () {
    test('زوړ حالت بېرته راغی → تلیفون بیا هر څه اخلي', () async {
      final a = await _admit(db, 'احمد');
      final phone = await parent(a);
      await absent([a]);
      await phone.sync(client: net);
      expect(phone.part('att:$a')['days'], hasLength(1));
      // «بیک‌اپ»: حاضري نشته، او نسخې هماغه زړې.
      await db.delete(db.attendances).go();
      await db.delete(db.linkDirty).go();
      await hub.mailbox.restamp();
      final r = await phone.sync(client: net);
      expect(r.changed, contains('att:$a'));
      expect(phone.part('att:$a')['days'], isEmpty);
    });
  });

  group('ریښتینی پورټ', () {
    test('ping، د اپ پاڼه، او نه‌پېژندل شوې لاره', () async {
      final base = Uri.parse('http://127.0.0.1:${hub.server.port}');
      final c = LinkClient(base);
      final p = await c.ping();
      expect(p.lan, isTrue);
      expect(p.school, (await hub.store.identity()).id);
      final page = await http.get(base.resolve('/j'));
      expect(page.body, contains('schoollink://join'));
      expect((await http.get(base.resolve('/x'))).statusCode, 404);
      expect(await hub.server.isAlive(), isTrue);
      c.close();
    });

    test('تلیفون د Wi‑Fi له لارې نښلي او معلومات اخلي', () async {
      final id = await _admit(db, 'احمد');
      final t = (await hub.inviteParents([await guardianOf(id)])).single;
      final phone = await joinPhone(
        'http://127.0.0.1:${hub.server.port}/j#${t.code}',
      );
      await phone.sync();
      expect(phone.part('head')['children'], hasLength(1));
    });

    test('پخپله موندل: تلیفون غږ کوي، کمپیوټر ځواب ورکوي', () async {
      final s = LocalServer(
        store: hub.store,
        desk: hub.desk,
        refresh: hub.refresh,
        now: () => clock,
      );
      await s.start(port: 0);
      final id = (await hub.store.identity()).id;
      final found = await findSchools(
        school: id,
        to: InternetAddress.loopbackIPv4,
      );
      expect(found.single.port, s.port);
      expect(
        await findSchools(
          school: 'x',
          to: InternetAddress.loopbackIPv4,
          wait: const Duration(milliseconds: 200),
        ),
        isEmpty,
      );
      await s.stop();
    });
  });
}

/// روان کار دې پای ته ورسېږي.
Future<void> _settle(LinkHub hub) async {
  for (var i = 0; i < 200; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (!hub.syncing) return;
  }
}

Matcher _problem(LinkProblem p) =>
    isA<LinkFailure>().having((e) => e.problem, 'problem', p);

Map<String, dynamic> _first(PhoneLink l, String part) =>
    ((l.part(part)['bills'] as List).single as Map).cast<String, dynamic>();

var _no = 0;
Future<int> _admit(AppDatabase db, String name) async {
  final id = await StudentRepository(db).admit(
    student: StudentsCompanion.insert(
      admissionNo: '1405-${++_no}',
      firstName: name,
      fatherName: 'پلار',
      gender: 'male',
    ),
    guardians: [
      GuardiansCompanion.insert(fullName: 'د $name پلار', relation: 'father'),
    ],
    byUserId: 1,
    byUserName: 'admin',
  );
  final academic = AcademicRepository(db);
  await db
      .into(db.enrollments)
      .insert(
        EnrollmentsCompanion.insert(
          studentId: id,
          sectionId: (await academic.sections()).first.sectionId,
          academicYearId: (await academic.currentYear())!.id,
        ),
      );
  return id;
}

Future<int> _user(
  AppDatabase db, {
  String name = 'admin',
  String role = 'admin',
}) => db
    .into(db.appUsers)
    .insert(
      AppUsersCompanion.insert(
        username: name,
        fullName: 'ښاغلی $name',
        passwordHash: 'x',
        passwordSalt: 'x',
        role: role,
      ),
    );

/// یوه ازموینه، یو مضمون، د هر شاګرد نمره.
Future<int> _exam(AppDatabase db, Map<int, double> marks) async {
  final academic = AcademicRepository(db);
  final section = (await academic.sections()).first;
  final gradeId = (await (db.select(
    db.sections,
  )..where((s) => s.id.equals(section.sectionId))).getSingle()).gradeId;
  final subject = await db
      .into(db.subjects)
      .insert(SubjectsCompanion.insert(name: 'ریاضي'));
  final exam = await db
      .into(db.exams)
      .insert(
        ExamsCompanion.insert(
          name: 'کلنۍ',
          examType: const Value('final'),
          academicYearId: (await academic.currentYear())!.id,
          startsOn: DateTime(2026, 5, 1),
          endsOn: DateTime(2026, 5, 5),
        ),
      );
  final es = await db
      .into(db.examSubjects)
      .insert(
        ExamSubjectsCompanion.insert(
          examId: exam,
          gradeId: gradeId,
          subjectId: subject,
          fullMark: const Value(100),
          passMark: const Value(40),
        ),
      );
  for (final m in marks.entries) {
    await db
        .into(db.marks)
        .insert(
          MarksCompanion.insert(
            examSubjectId: es,
            studentId: m.key,
            obtained: Value(m.value),
          ),
        );
  }
  return exam;
}
