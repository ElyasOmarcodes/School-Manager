import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_link/school_link.dart';
import 'package:test/test.dart';

/// یو دروغین ښوونځی: هماغه ژبه وايي، خو په حافظه کې.
class _School {
  final school = '1' * 32, box = '2' * 32;
  final key = Uint8List.fromList(List.filled(32, 9));
  final items = <String, (int, Object?)>{};
  final got = <Map<String, dynamic>>[];
  final replies = <String, String>{};
  final tokens = <String>{};
  int top = 0;

  /// د هر کوربه لپاره: `null` = ځواب نه ورکوي، شمېره = تېروتنه.
  final down = <String>{};
  final fail = <String, int>{};
  final asked = <String>[];

  void put(String part, Object? value) => items[part] = (++top, value);

  http.Client get client => MockClient((q) async {
    final host = q.url.host;
    asked.add('$host${q.url.path}');
    if (down.contains(host)) throw const SocketException('down');
    final f = fail[host];
    if (f != null) return _json({'error': 'x'}, f);
    final lan = host != 'post.example';
    switch (q.url.path) {
      case '/v1/ping':
        return _json({'school': school, 'lan': lan, 'relay': !lan});
      case '/v1/claim':
        final b = jsonDecode(q.body) as Map<String, dynamic>;
        final k = InviteKeys(b['id'] as String, _inviteKey);
        tokens.add(b['token'] as String);
        return _json({
          'd': Seal.close(
            InvitePayload(
              school: school,
              schoolName: 'نور',
              box: box,
              key: key,
              role: 'parent',
              person: 'احمد',
              relay: Uri.parse('https://post.example'),
              lan: [Uri.parse('http://192.168.1.20:8787')],
            ).toJson(),
            k.key,
            label: Seal.invite(k.id),
          ),
        });
      case '/v1/commands':
        final list = (jsonDecode(q.body) as Map)['items'] as List;
        for (final c in list.cast<Map<String, dynamic>>()) {
          final id = c['id'] as String;
          if (got.any((g) => g['id'] == id)) continue;
          got.add({
            'id': id,
            ...Seal.openMap(
              c['d'] as String,
              key,
              label: Seal.command(box, id),
            )!,
          });
          if (lan) reply(id, {'ok': true});
        }
        return _json({'ok': true});
      case '/v1/box':
        final since = int.parse(q.url.queryParameters['since']!);
        final want = (q.url.queryParameters['r'] ?? '').split(',');
        return _json({
          'v': top,
          'items': [
            for (final e in items.entries)
              if (e.value.$1 > since)
                {
                  'p': e.key,
                  'v': e.value.$1,
                  'd': e.value.$2 == null
                      ? null
                      : Seal.close(
                          e.value.$2!,
                          key,
                          label: Seal.part(box, e.key, e.value.$1),
                        ),
                },
          ],
          'replies': [
            for (final r in replies.entries)
              if (want.contains(r.key)) {'id': r.key, 'd': r.value},
          ],
        });
    }
    return _json({'error': 'x'}, 404);
  });

  void reply(String id, Map<String, Object?> r) =>
      replies[id] = Seal.close(r, key, label: Seal.reply(box, id));

  static final _inviteKey = Uint8List.fromList(List.filled(32, 4));
  static final keys = InviteKeys('3' * 32, _inviteKey);
  static http.Response _json(Map<String, Object?> m, [int code = 200]) =>
      http.Response.bytes(
        utf8.encode(jsonEncode({'link': linkVersion, ...m})),
        code,
        headers: {'content-type': 'application/json'},
      );
}

void main() {
  late _School s;
  setUp(() => s = _School());

  Future<PhoneLink> join({String base = 'https://post.example'}) =>
      PhoneLink.join(
        InviteLink('4821903511726600', base: Uri.parse(base)),
        token: 'T' * 43,
        device: 'Nokia',
        keys: _School.keys,
        client: s.client,
      );

  test('یو ځل نښلول: ښوونځی، کور، کلي او دواړه لارې', () async {
    final l = await join();
    expect(l.school, s.school);
    expect(l.schoolName, 'نور');
    expect(l.person, 'احمد');
    expect('${l.relay}', 'https://post.example');
    expect('${l.lan.single}', 'http://192.168.1.20:8787');
    expect(s.tokens.single, Secret.hash('T' * 43));
  });

  test('لومړی Wi‑Fi، او چې کور ته ولاړ شي پخپله انټرنټ', () async {
    final l = await join();
    s.put('head', {
      'school': {'name': 'نوی نوم'},
    });
    var r = await l.sync(client: s.client);
    expect(r.lan, isTrue);
    expect(l.schoolName, 'نوی نوم');

    s.down.add('192.168.1.20');
    s.put('news', {
      'items': [
        {'t': 'رخصتي'},
      ],
    });
    r = await l.sync(client: s.client);
    expect(r.lan, isFalse);
    expect(r.changed, {'news'});
    expect(l.items('news').single['t'], 'رخصتي');
    expect(r.before.containsKey('news'), isFalse);
  });

  test('هر څه پاتې کېږي — له بندېدو او بیا پرانیستلو وروسته هم', () async {
    final l = await join();
    s.put('head', {'x': 1});
    await l.sync(client: s.client);
    l.ask('leave', {'why': 'ناروغي'});
    final again = PhoneLink.parse(
      jsonDecode(jsonEncode(l.toJson())) as Map<String, dynamic>,
    )!;
    expect(again.part('head'), {'x': 1});
    expect(again.queue.single.kind, 'leave');
    expect(again.since, l.since);
    expect(again.toJson(), l.toJson());
    expect(PhoneLink.parse({'school': 5}), isNull);
    expect(PhoneLink.parse('خراب'), isNull);
  });

  test('غوښتنه بې انټرنټه انتظار کوي، او ځواب يې یو ځل راځي', () async {
    final l = await join();
    s.down.addAll(['192.168.1.20', 'post.example']);
    final q = l.ask('leave', {'why': 'سفر'});
    await expectLater(
      l.sync(client: s.client),
      throwsA(
        isA<LinkFailure>().having(
          (e) => e.problem,
          'problem',
          LinkProblem.offline,
        ),
      ),
    );
    expect(l.queue.single.sent, isFalse);

    s.down.remove('post.example');
    var r = await l.sync(client: s.client);
    expect(l.queue.single.sent, isTrue);
    expect(r.answers, isEmpty);
    expect(s.got.single['why'], 'سفر');

    // دویم ځل نه لېږل کېږي؛ یوازې ځواب ته ګوري.
    s.asked.clear();
    await l.sync(client: s.client);
    expect(s.asked.where((a) => a.endsWith('commands')), isEmpty);

    s.reply(q.id, {'ok': false, 'why': 'late'});
    r = await l.sync(client: s.client);
    expect(r.answers.single.ok, isFalse);
    expect(r.answers.single.why, 'late');
    expect(l.queue, isEmpty);
  });

  test('لرې شوی تلیفون پوهېږي؛ «نه پېژنم» پرې کول نه دي', () async {
    final l = await join();
    s.down.add('192.168.1.20');
    s.fail['post.example'] = 401;
    await expectLater(l.sync(client: s.client), throwsA(isA<LinkFailure>()));
    expect(l.revoked, isFalse);

    s.fail['post.example'] = 410;
    await expectLater(l.sync(client: s.client), throwsA(isA<LinkFailure>()));
    expect(l.revoked, isTrue);
  });

  test('د کمپیوټر پته بدله شوه — په شبکه کې پخپله موندل کېږي', () async {
    final l = await join();
    s.down.add('192.168.1.20');
    s.put('net', {
      'relay': 'https://post.example',
      'lan': ['http://192.168.1.77:8787'],
    });
    final r = await l.sync(
      client: s.client,
      discover: (school) async => [Uri.parse('http://192.168.1.77:8787')],
    );
    expect(r.lan, isTrue);
    expect('${l.lan.single}', 'http://192.168.1.77:8787');
  });

  test('هغه برخه چې ښوونځي لرې کړې، له تلیفونه هم ځي', () async {
    final l = await join();
    s.put('kid:1', {'n': 'احمد'});
    await l.sync(client: s.client);
    s.put('kid:1', null);
    final r = await l.sync(client: s.client);
    expect(r.changed, {'kid:1'});
    expect(l.parts.containsKey('kid:1'), isFalse);
  });

  test('د ځایي شبکې پتې', () {
    for (final (u, lan) in [
      ('http://192.168.1.5:8787', true),
      ('http://10.0.0.2', true),
      ('http://172.20.1.1', true),
      ('http://172.40.1.1', false),
      ('https://post.example', false),
      ('http://localhost:80', true),
    ]) {
      expect(PhoneLink.isLan(Uri.parse(u)), lan, reason: u);
    }
  });
}
