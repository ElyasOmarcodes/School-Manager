import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:school_link/school_link.dart';
import 'package:school_manager_mobile/core/calendar.dart';
import 'package:school_manager_mobile/core/engine.dart';
import 'package:school_manager_mobile/core/model.dart';
import 'package:school_manager_mobile/core/notices.dart';
import 'package:school_manager_mobile/core/store.dart';
import 'package:school_manager_mobile/core/tr.dart';

import 'support/school.dart';

void main() {
  setUp(() => appLang.value = AppLang.ps);

  group('نښلول', () {
    Future<PhoneLink> join(LinkEngine e, {String? address}) => e.join(
      InviteLink(FakeSchool.code, base: Uri.parse('https://post.example')),
      device: 'A14',
      address: address,
    );

    test('یو ځل — بیا د اپ له بیا پرانیستلو سره هم نښلول شوی پاتې', () async {
      final school = FakeSchool(savedLink('parent'));
      final book = MemoryBook();
      final e = await engineWith([], school: school, book: book);
      await join(e);
      expect(e.current!.schoolName, 'د دارالعلوم نور مدرسه');
      expect(e.prefs.joinToken, isNull, reason: 'د بلنې نښه پاکه شوه');

      final again = await engineWith([], school: school, book: book);
      expect(again.links, hasLength(1));
      expect(await again.refresh(again.current!), isTrue);
    });

    test('ځواب په لار کې ورک شو → بله هڅه هماغه تلیفون دی', () async {
      final school = FakeSchool(savedLink('parent'))..online = false;
      final book = MemoryBook();
      final e = await engineWith([], school: school, book: book);
      await expectLater(join(e), throwsA(isA<LinkFailure>()));
      final first = (await book.prefs()).joinToken;
      expect(first, isNotNull);
      school.online = true;
      final l = await join(e);
      expect(l.token, first);
    });

    test('هماغه کور دویم ځل → یو تړاو، نه دوه', () async {
      final school = FakeSchool(savedLink('parent'));
      final e = await engineWith([], school: school);
      await join(e);
      await join(e);
      expect(e.links, hasLength(1));
    });

    test('یوازې کود، بې پتې → وايي چې پته پکار ده', () async {
      final e = await engineWith([], school: FakeSchool(savedLink('parent')));
      await expectLater(
        e.join(InviteLink(FakeSchool.code), device: 'x'),
        throwsA(
          isA<LinkFailure>().having(
            (f) => f.problem,
            'problem',
            LinkProblem.offline,
          ),
        ),
      );
    });

    test('پته په هره بڼه', () {
      expect(
        '${LinkEngine.relayAddress(' post.example.com ')}',
        'https://post.example.com',
      );
      expect(
        LinkEngine.relayAddress('http://post.example.com'),
        isNull,
        reason: 'خلاص انټرنټ نه منل کېږي',
      );
      expect(
        '${LinkEngine.relayAddress('http://192.168.1.5:8787')}',
        'http://192.168.1.5:8787',
      );
      expect(LinkEngine.relayAddress('سلام'), isNull);
    });
  });

  group('تازه کول', () {
    test('Wi‑Fi پرې شو، بېرته راغی — هېڅ بیا نښلول نه', () async {
      final l = savedLink('parent')..relay = Uri.parse('https://post.example');
      final school = FakeSchool(savedLink('parent'));
      final e = await engineWith([l], school: school);
      expect(await e.refresh(e.current!), isTrue);
      expect(e.viaLan(e.current!), isTrue);
      school.online = false;
      expect(await e.refresh(e.current!), isFalse);
      expect(e.trouble(e.current!)!.problem, LinkProblem.offline);
      expect(e.current!.children, hasLength(2), reason: 'زوړ معلومات پاتې دي');
      school.online = true;
      expect(await e.refresh(e.current!), isTrue);
      expect(e.trouble(e.current!), isNull);
    });

    test('غوښتنه بې انټرنټه ثبت، د انټرنټ له راتلو سره ځي', () async {
      final school = FakeSchool(savedLink('parent'))..online = false;
      final book = MemoryBook();
      final e = await engineWith(
        [savedLink('parent')],
        school: school,
        book: book,
      );
      await e.ask(e.current!, 'leave.cancel', {'id': 54});
      expect(e.waiting(e.current!, 'leave.cancel'), hasLength(1));

      // اپ وتړل شو او بیا پرانیستل شو.
      final again = await engineWith([], school: school, book: book);
      expect(again.current!.queue, hasLength(1));
      school.online = true;
      final got = <Answer>[];
      again.onAnswer = (_, a) => got.add(a);
      await again.refresh(again.current!);
      expect(school.asked.single.$1, 'leave.cancel');
      expect(got.single.ok, isTrue);
      expect(again.current!.queue, isEmpty);
    });

    test('لرې شوی تلیفون: معلومات پاتې، بیا پوښتنه نه کوي', () async {
      final school = FakeSchool(savedLink('parent'))..revoked = true;
      final e = await engineWith([savedLink('parent')], school: school);
      await e.refresh(e.current!);
      expect(e.current!.revoked, isTrue);
      final n = school.calls;
      await e.refresh(e.current!);
      expect(school.calls, n);
      expect(e.current!.children, isNotEmpty);
    });

    test('د شا پروسې تازه معلومات په هماغه توکي کې راځي', () async {
      final book = MemoryBook();
      final e = await engineWith([savedLink('parent')], book: book);
      final held = e.current!;
      final other = PhoneLink.parse(held.toJson())!
        ..since = held.since + 5
        ..parts['msg'] = {'items': <Object?>[]};
      await book.save(other);
      await e.reload();
      expect(identical(e.current, held), isTrue);
      expect(held.messages, isEmpty);
    });

    test('پیغام لوستل شو — یو ځل خبر ورکوي', () async {
      final school = FakeSchool(savedLink('parent'));
      final e = await engineWith([savedLink('parent')], school: school);
      final l = e.current!;
      expect(e.unread(l), 1);
      await e.markRead(l, [l.messages.first.id]);
      await e.markRead(l, [l.messages.first.id]);
      expect(e.unread(l), 0);
      expect(school.asked.where((a) => a.$1 == 'msg.read'), hasLength(1));
    });
  });

  group('خبرتیاوې', () {
    Future<List<Notice>> after(
      String role,
      void Function(FakeSchool s, PhoneLink l) change,
    ) async {
      final l = savedLink(role);
      final school = FakeSchool(savedLink(role));
      final e = await engineWith([l], school: school);
      change(school, e.current!);
      final out = <Notice>[];
      e.onReport = (l, r) async => out.addAll(noticesOf(l, r, fixtureNow));
      await e.refresh(e.current!);
      return out;
    }

    List<List<Object?>> days(PhoneLink l, int child) => [
      for (final d in l.part('att:$child')['days'] as List) [...d as List],
    ];

    test('غیرحاضر — سمدلاسه، د ماشوم په نوم', () async {
      final n = await after('parent', (s, l) {
        final d = days(l, 25);
        final today = isoOf(fixtureNow);
        d.removeWhere((x) => x.first == today);
        s.put('att:25', {
          ...l.part('att:25'),
          'days': [
            ...d,
            [today, 'absent', null, null],
          ],
        });
      });
      expect(n, hasLength(1));
      expect(n.single.kind, NoticeKind.absent);
      expect(n.single.title, contains('یوسف'));
      expect(n.single.child, 25);
    });

    test('زوړه غیرحاضري (د پرون سمون) خبرتیا نه جوړوي', () async {
      final n = await after('parent', (s, l) {
        final d = days(l, 25);
        d.last[1] = 'absent';
        d.last[0] = isoOf(fixtureNow.subtract(const Duration(days: 9)));
        s.put('att:25', {...l.part('att:25'), 'days': d});
      });
      expect(n, isEmpty);
    });

    test('نوی پیغام، منل شوې رخصتي او د فیس رسید', () async {
      final n = await after('parent', (s, l) {
        s
          ..put('msg', {
            'items': [
              {
                'id': 900,
                'kind': 'announcement',
                'body': 'سبا رخصتي ده.',
                'at': fixtureNow.toUtc().toIso8601String(),
                'read': false,
                'child': null,
              },
              ...l.items('msg'),
            ],
          })
          ..put('leave', {
            'items': [
              for (final x in l.items('leave'))
                {...x, if (x['status'] == 'pending') 'status': 'approved'},
            ],
          });
      });
      expect(
        {for (final x in n) x.kind},
        {NoticeKind.message, NoticeKind.leave},
      );
      expect(
        n.firstWhere((x) => x.kind == NoticeKind.message).body,
        'سبا رخصتي ده.',
      );
    });

    test('لومړی ځل معلومات (نوی نښلول) د خبرتیاوو باران نه دی', () async {
      final full = savedLink('parent');
      final e = await engineWith(
        [
          savedLink('parent')
            ..parts.clear()
            ..since = 0,
        ],
        school: () {
          final s = FakeSchool(savedLink('parent'));
          full.parts.forEach(s.put);
          return s;
        }(),
      );
      final out = <Notice>[];
      e.onReport = (l, r) async => out.addAll(noticesOf(l, r, fixtureNow));
      await e.refresh(e.current!);
      expect(e.current!.children, hasLength(2));
      expect(out, isEmpty);
    });
  });

  group('پوښۍ', () {
    test('خراب فایل اپ نه ماتوي؛ روغ تړاو پاتې کېږي', () async {
      final dir = await Directory.systemTemp.createTemp('book');
      addTearDown(() => dir.delete(recursive: true));
      final b = LinkBook(dir);
      final l = savedLink('parent');
      await Future.wait([for (var i = 0; i < 20; i++) b.save(l)]);
      await File('${dir.path}/links/bad.json').writeAsString('{"half');
      await File('${dir.path}/prefs.json').writeAsString('');
      expect(await b.load(), hasLength(1));
      expect((await b.prefs()).lang, isNull);
      expect(
        Directory(
          '${dir.path}/links',
        ).listSync().whereType<File>().where((f) => f.path.endsWith('.part')),
        isEmpty,
      );
      await b.remove(l.id);
      expect((await b.load()), isEmpty);
    });
  });

  group('کلیز او شمېرې', () {
    test('نېټه د ښوونځي په کلیز، شمېرې د ژبې', () {
      setSchoolCalendar('jalali');
      expect(dateLong(DateTime(2026, 5, 9)), '۱۹ ثور ۱۴۰۵');
      appLang.value = AppLang.en;
      expect(dateLong(DateTime(2026, 5, 9)), '19 Sawr 1405');
      setSchoolCalendar('gregorian');
      expect(dateLong(DateTime(2026, 5, 9)), '9 May 2026');
      setSchoolCalendar('jalali');
      expect(money(1234567), '1,234,567');
      appLang.value = AppLang.ps;
      expect(money(1234567), '۱٬۲۳۴٬۵۶۷');
    });

    test('د میاشتې سرحد: د کلیز میاشت، نه میلادي', () {
      setSchoolCalendar('jalali');
      final m = CalMonth.of(DateTime(2026, 5, 9));
      expect(m.label, 'ثور ۱۴۰۵');
      expect(m.contains(DateTime(2026, 4, 21)), isTrue);
      expect(m.contains(DateTime(2026, 5, 22)), isFalse);
    });

    test('جمع: ۱ ورځ، ۲ ورځې؛ عربي درې بڼې', () {
      expect(tr('{0} {0|ورځ|ورځې}', [1]), '۱ ورځ');
      expect(tr('{0} {0|ورځ|ورځې}', [3]), '۳ ورځې');
      appLang.value = AppLang.ar;
      expect(tr('{0} {0|ورځ|ورځې}', [3]), '٣ أيام');
      expect(tr('{0} {0|ورځ|ورځې}', [12]), '١٢ يومًا');
    });
  });
}
