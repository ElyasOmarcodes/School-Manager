import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_link/school_link.dart';
import 'package:school_manager_mobile/core/engine.dart';
import 'package:school_manager_mobile/core/store.dart';

/// د `desktop/tool/make_phone_fixture.dart` ریښتیني پاکټونه.
final _saved =
    jsonDecode(File('test/fixtures/school.json').readAsStringSync())
        as Map<String, dynamic>;
final fixtureNow = DateTime.parse(_saved['now'] as String);
PhoneLink savedLink(String role) => PhoneLink.parse(
  jsonDecode(jsonEncode(_saved[role])) as Map<String, dynamic>,
)!;

/// د تلیفون پوښۍ، بې دیسکه (د ویجیټ ازموینه کې دیسک نه ځوابوي).
class MemoryBook extends LinkBook {
  final Map<String, String> files = {};
  String? prefsText;
  MemoryBook() : super(Directory('/nowhere'));

  @override
  Future<List<PhoneLink>> load() async => [
    for (final f in files.values)
      PhoneLink.parse(jsonDecode(f) as Map<String, dynamic>)!,
  ];
  @override
  Future<PhoneLink?> one(String id) async =>
      files[id] == null ? null : PhoneLink.parse(jsonDecode(files[id]!));
  @override
  Future<void> save(PhoneLink l) async => files[l.id] = jsonEncode(l.toJson());
  @override
  Future<void> remove(String id) async => files.remove(id);
  @override
  Future<Prefs> prefs() async =>
      Prefs.parse(prefsText == null ? null : jsonDecode(prefsText!));
  @override
  Future<void> savePrefs(Prefs p) async => prefsText = jsonEncode(p.toJson());
}

/// یو کوچنی ښوونځی چې د اړیکې ژبه پوهېږي: بلنه، پاکټونه، غوښتنې.
class FakeSchool {
  final PhoneLink like;
  static final _keys = InviteKeys.of(code);

  /// د بلنې کوډ (خپله کتنه تېروي).
  static final code = InviteCode.create();

  /// انټرنټ شته؟
  bool online = true;

  /// ښوونځي تلیفون لرې کړ؟
  bool revoked = false;

  /// د ښوونځي کمپیوټر چالان دی — غوښتنې سمدلاسه ځوابوي.
  bool awake = true;
  Map<String, Object?> Function(String kind, Map<String, dynamic> body) answer =
      (_, _) => {'ok': true};

  final asked = <(String, Map<String, dynamic>)>[];
  final _parts = <String, (int, Object?)>{};
  final _replies = <String, String>{};
  final _pending = <String, Map<String, dynamic>>{};
  int _v;
  int calls = 0;

  FakeSchool(this.like) : _v = like.since;

  /// یوه برخه بدله شوه؛ په راتلونکي ګام کې تلیفون ته ځي.
  void put(String part, Object? value) => _parts[part] = (++_v, value);

  void wake() {
    awake = true;
    _pending.forEach(_reply);
    _pending.clear();
  }

  void _reply(String id, Map<String, dynamic> m) {
    final kind = m.remove('k') as String;
    _replies[id] = Seal.close(
      answer(kind, m),
      like.key,
      label: Seal.reply(like.box, id),
    );
  }

  late final http.Client client = MockClient((q) async {
    calls++;
    if (!online) throw http.ClientException('no route');
    http.Response ok(Map<String, Object?> j, [int status = 200]) =>
        http.Response.bytes(
          utf8.encode(jsonEncode({'link': linkVersion, ...j})),
          status,
        );
    if (q.url.path == '/v1/ping') {
      return ok({'school': like.school, 'lan': PhoneLink.isLan(q.url)});
    }
    if (q.url.path == '/v1/claim') {
      final j = jsonDecode(q.body) as Map;
      if (j['id'] != _keys.id) return ok({}, 404);
      return ok({
        'd': Seal.close(
          InvitePayload(
            school: like.school,
            schoolName: like.schoolName,
            box: like.box,
            key: like.key,
            role: like.role,
            person: like.person,
            relay: Uri.parse('https://post.example'),
            lan: like.lan,
          ).toJson(),
          _keys.key,
          label: Seal.invite(_keys.id),
        ),
      });
    }
    if (revoked) return ok({}, 410);
    if (q.url.path == '/v1/commands') {
      for (final c in (jsonDecode(q.body) as Map)['items'] as List) {
        final id = c['id'] as String;
        final m = Seal.openMap(
          c['d'] as String,
          like.key,
          label: Seal.command(like.box, id),
        )!;
        asked.add((m['k'] as String, {...m}..remove('k')));
        awake ? _reply(id, m) : _pending[id] = m;
      }
      return ok({});
    }
    if (q.url.path == '/v1/box') {
      final since = int.parse(q.url.queryParameters['since']!);
      final wait = (q.url.queryParameters['r'] ?? '').split(',');
      return ok({
        'v': _v,
        'items': [
          for (final p in _parts.entries)
            if (p.value.$1 > since)
              {
                'p': p.key,
                'v': p.value.$1,
                'd': p.value.$2 == null
                    ? null
                    : Seal.close(
                        p.value.$2,
                        like.key,
                        label: Seal.part(like.box, p.key, p.value.$1),
                      ),
              },
        ],
        'replies': [
          for (final id in wait)
            if (_replies[id] != null) {'id': id, 'd': _replies[id]},
        ],
        'seen': fixtureNow.millisecondsSinceEpoch,
      });
    }
    return ok({});
  });
}

/// یو چمتو انجن: تړاوونه، د ښوونځي ځواب، او ولاړ ساعت.
Future<LinkEngine> engineWith(
  List<PhoneLink> links, {
  FakeSchool? school,
  MemoryBook? book,
  void Function(Prefs)? prefs,
  DateTime Function()? now,
}) async {
  final b = book ?? MemoryBook();
  for (final l in links) {
    await b.save(l);
  }
  final p = await b.prefs();
  p.askedAlerts = true;
  prefs?.call(p);
  await b.savePrefs(p);
  final e =
      LinkEngine(
          book: b,
          client:
              school?.client ??
              MockClient((_) async => throw http.ClientException('x')),
          discover: (_) async => const [],
          now: now ?? () => fixtureNow,
        )
        ..localAddresses = (() async => const ['192.168.1.77'])
        ..keysOf = (c) async => InviteKeys.of(c);
  await e.open();
  return e;
}
