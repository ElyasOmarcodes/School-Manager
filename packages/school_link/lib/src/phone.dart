import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'client.dart';
import 'code.dart';
import 'link.dart';
import 'seal.dart';
import 'wire.dart';

/// هغه غوښتنه چې تلیفون استولې، یا لا په تمه ده.
class Outgoing {
  final String id;
  final String kind;
  final Map<String, dynamic> body;
  final DateTime at;

  /// پوست‌بکس ته رسېدلې؛ اوس د ښوونځي ځواب ته په تمه.
  bool sent;
  Outgoing({
    required this.id,
    required this.kind,
    required this.body,
    required this.at,
    this.sent = false,
  });

  Map<String, Object?> toJson() => {
    'id': id,
    'k': kind,
    'b': body,
    'at': at.toIso8601String(),
    'sent': sent,
  };
  static Outgoing parse(Map<String, dynamic> j) => Outgoing(
    id: j['id'] as String,
    kind: j['k'] as String,
    body: j['b'] as Map<String, dynamic>,
    at: DateTime.parse(j['at'] as String),
    sent: j['sent'] == true,
  );
}

/// د ښوونځي ځواب: `ok`، یا `why` (یو نوم، نه جمله).
class Answer {
  final Outgoing to;
  final Map<String, dynamic> reply;
  const Answer(this.to, this.reply);
  bool get ok => reply['ok'] == true;
  String? get why => reply['why'] as String?;
}

/// څه نوي راغلل — زوړ او نوی حالت، چې خبرتیا ترې جوړه شي.
class SyncReport {
  final Map<String, Object?> before;
  final Set<String> changed;
  final List<Answer> answers;

  /// له کومې لارې: `true` = د ښوونځي Wi‑Fi.
  final bool lan;
  const SyncReport({
    this.before = const {},
    this.changed = const {},
    this.answers = const [],
    this.lan = false,
  });
}

/// **د تلیفون یو تړاو** — یو ښوونځی، یو کور (یا مدیر).
///
/// ټول معلومات دلته پاتې کېږي، نو اپ بې انټرنټه هم پرانیستل کېږي او
/// هماغه وروستي معلومات ښیي. یو ځل چې ونښلي، بیا هېڅکله کوډ نه غواړي: نه
/// د Wi‑Fi په پرېښودو، نه د کمپیوټر د پتې په بدلېدو.
class PhoneLink {
  final String school;
  final String box;
  final Uint8List key;
  final String token;
  final String role;
  String schoolName;
  String person;
  Uri? relay;
  List<Uri> lan;

  /// وروستۍ نسخه چې دا تلیفون يې لري.
  int since;

  /// `نوم → منځپانګه` (پرانیستل شوې).
  final Map<String, Object?> parts;
  final List<Outgoing> queue;

  /// ښوونځي دا تلیفون لرې کړی.
  bool revoked;

  /// وروستی بریالی ګام، او ښوونځی وروستی ځل کله وصل و.
  DateTime? syncedAt;
  DateTime? schoolSeen;

  /// د چټکې خبرتیا تنظیم چې پوست‌بکس ورکړی، او وروستی ثبت شوی توکن.
  Map<String, dynamic>? push;
  String? pushToken;

  PhoneLink({
    required this.school,
    required this.box,
    required this.key,
    required this.token,
    required this.role,
    this.schoolName = '',
    this.person = '',
    this.relay,
    this.lan = const [],
    this.since = 0,
    Map<String, Object?>? parts,
    List<Outgoing>? queue,
    this.revoked = false,
    this.syncedAt,
    this.schoolSeen,
    this.push,
    this.pushToken,
  }) : parts = parts ?? {},
       queue = queue ?? [];

  bool get isManager => role == 'manager';
  String get id => box;

  /// یوه برخه د `Map` په بڼه؛ که نه وي، تشه.
  Map<String, dynamic> part(String name) =>
      parts[name] is Map ? (parts[name]! as Map).cast<String, dynamic>() : {};
  List<Map<String, dynamic>> items(String name) => [
    for (final x in part(name)['items'] as List? ?? const [])
      if (x is Map) x.cast<String, dynamic>(),
  ];

  Map<String, Object?> toJson() => {
    'version': 1,
    'school': school,
    'schoolName': schoolName,
    'box': box,
    'key': base64.encode(key),
    'token': token,
    'role': role,
    'person': person,
    'relay': relay == null ? null : '$relay',
    'lan': [for (final u in lan) '$u'],
    'since': since,
    'parts': parts,
    'queue': [for (final q in queue) q.toJson()],
    'revoked': revoked,
    'syncedAt': syncedAt?.toIso8601String(),
    'schoolSeen': schoolSeen?.toIso8601String(),
    'push': push,
    'pushToken': pushToken,
  };

  static PhoneLink? parse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return PhoneLink(
        school: json['school'] as String,
        schoolName: json['schoolName'] as String? ?? '',
        box: json['box'] as String,
        key: base64.decode(json['key'] as String),
        token: json['token'] as String,
        role: json['role'] as String? ?? 'parent',
        person: json['person'] as String? ?? '',
        relay: json['relay'] == null
            ? null
            : Uri.parse(json['relay'] as String),
        lan: [
          for (final u in json['lan'] as List? ?? const [])
            Uri.parse(u as String),
        ],
        since: (json['since'] as num?)?.toInt() ?? 0,
        parts: (json['parts'] as Map?)?.cast<String, Object?>(),
        queue: [
          for (final q in json['queue'] as List? ?? const [])
            Outgoing.parse(q as Map<String, dynamic>),
        ],
        revoked: json['revoked'] == true,
        syncedAt: DateTime.tryParse('${json['syncedAt']}'),
        schoolSeen: DateTime.tryParse('${json['schoolSeen']}'),
        push: json['push'] as Map<String, dynamic>?,
        pushToken: json['pushToken'] as String?,
      );
    } on Object {
      return null;
    }
  }

  // ── نښلول ───────────────────────────────────────────────

  /// بلنه مني او تړاو جوړوي. [token] دمخه جوړ او ساتل شوی وي، چې که ځواب
  /// په لار کې ورک شي، دویم ځل هماغه تلیفون وي.
  static Future<PhoneLink> join(
    InviteLink invite, {
    required String token,
    required String device,
    required InviteKeys keys,
    Iterable<Uri> also = const [],
    String platform = 'android',
    http.Client? client,
  }) async {
    LinkFailure? last;
    final bases = <String, Uri>{
      for (final u in [?invite.base, ...also]) InviteLink.trimBase(u): u,
    };
    for (final base in bases.values) {
      final c = LinkClient(
        base,
        client: client,
        timeout: Duration(seconds: isLan(base) ? 6 : 25),
      );
      try {
        final sealed = await c.claim(
          invite: keys.id,
          tokenHash: Secret.hash(token),
          device: Seal.close(device, keys.key, label: Seal.device(keys.id)),
          platform: platform,
        );
        final p = InvitePayload.parse(
          Seal.openMap(sealed, keys.key, label: Seal.invite(keys.id)),
        );
        if (p == null) throw const LinkFailure(LinkProblem.strange, 'invite');
        return PhoneLink(
          school: p.school,
          schoolName: p.schoolName,
          box: p.box,
          key: p.key,
          token: token,
          role: p.role,
          person: p.person,
          relay: p.relay ?? (isLan(base) ? null : base),
          // هغه پته چې همدا اوس يې ځواب راکړ تر ټولو باوري ده.
          lan: {if (isLan(base)) base, ...p.lan}.toList(),
        );
      } on LinkFailure catch (e) {
        // «نه پېژنم» له «انټرنټ نشته» مهمه خبره ده.
        if (last == null || last.problem == LinkProblem.offline) last = e;
      } finally {
        if (client == null) c.close();
      }
    }
    throw last ?? const LinkFailure(LinkProblem.offline, 'no address');
  }

  static bool isLan(Uri u) {
    final a = InternetAddress.tryParse(u.host);
    if (a == null) return u.host == 'localhost';
    final b = a.rawAddress;
    return a.isLoopback ||
        (b.length == 4 &&
            (b[0] == 10 ||
                (b[0] == 192 && b[1] == 168) ||
                (b[0] == 172 && b[1] >= 16 && b[1] < 32)));
  }

  // ── تازه کول ────────────────────────────────────────────

  /// یوه غوښتنه لیکي؛ په راتلونکي [sync] کې ځي.
  Outgoing ask(String kind, Map<String, dynamic> body, {DateTime? now}) {
    final o = Outgoing(
      id: Secret.id(),
      kind: kind,
      body: body,
      at: now ?? DateTime.now(),
    );
    queue.add(o);
    return o;
  }

  /// لومړی د ښوونځي کمپیوټر (که په هماغه Wi‑Fi کې یو)، بیا انټرنټ.
  ///
  /// [discover] هغه کمپیوټرونه راوړي چې په شبکه کې يې ځواب ورکړ — که د
  /// کمپیوټر پته بدله شوې وي.
  Future<SyncReport> sync({
    http.Client? client,
    Future<List<Uri>> Function(String school)? discover,
    bool tryLan = true,
    DateTime? now,
  }) async {
    if (revoked) throw const LinkFailure(LinkProblem.revoked);
    final before = {...parts};
    final near = tryLan ? await _findNear(client, discover) : null;
    final bases = [?near, ?relay];
    if (bases.isEmpty) {
      throw const LinkFailure(LinkProblem.offline, 'no address');
    }
    LinkFailure? last;
    for (final base in bases) {
      final c = LinkClient(base, client: client);
      try {
        final r = await _with(c, before, lan: base == near);
        syncedAt = now ?? DateTime.now();
        return r;
      } on LinkFailure catch (e) {
        last = e;
        if (e.problem == LinkProblem.revoked) {
          revoked = true;
          rethrow;
        }
      } finally {
        if (client == null) c.close();
      }
    }
    throw last!;
  }

  Future<Uri?> _findNear(
    http.Client? client,
    Future<List<Uri>> Function(String school)? discover,
  ) async {
    Future<Uri?> ask(Iterable<Uri> list) async {
      final found = Completer<Uri?>();
      var left = list.length;
      if (left == 0) return null;
      for (final u in list) {
        final c = LinkClient(
          u,
          client: client,
          timeout: const Duration(milliseconds: 1800),
        );
        unawaited(
          c
              .ping()
              .then((p) {
                if (p.lan && p.school == school && !found.isCompleted) {
                  found.complete(u);
                }
              })
              .catchError((Object _) {})
              .whenComplete(() {
                if (client == null) c.close();
                if (--left == 0 && !found.isCompleted) found.complete(null);
              }),
        );
      }
      return found.future;
    }

    final known = await ask(lan);
    if (known != null || discover == null) return known;
    final seen = {for (final u in lan) '$u'};
    return ask([
      for (final u in await discover(school))
        if (!seen.contains('$u')) u,
    ]);
  }

  Future<SyncReport> _with(
    LinkClient c,
    Map<String, Object?> before, {
    required bool lan,
  }) async {
    final fresh = [
      for (final q in queue)
        // په Wi‑Fi کې هغه هم بیا ورکوو چې پوست‌بکس ته تللې وې: کمپیوټر يې
        // یوازې یو ځل اجرا کوي، او ځواب سمدلاسه راځي.
        if (!q.sent || lan) q,
    ];
    if (fresh.isNotEmpty) {
      await c.send(token, [
        for (final q in fresh)
          SealedCommand(
            q.id,
            Seal.close(
              {'k': q.kind, ...q.body},
              key,
              label: Seal.command(box, q.id),
            ),
          ),
      ]);
      for (final q in fresh) {
        q.sent = true;
      }
    }

    final changed = <String>{};
    final answers = <Answer>[];
    for (var i = 0; i < 200; i++) {
      final d = await c.box(
        token,
        since: since,
        waiting: [for (final q in queue) q.id],
      );
      for (final u in d.parts) {
        final sealed = u.data;
        if (sealed == null) {
          if (parts.remove(u.part) != null) changed.add(u.part);
          continue;
        }
        final v = Seal.open(sealed, key, label: Seal.part(box, u.part, u.v));
        if (v == null) continue;
        parts[u.part] = v;
        changed.add(u.part);
      }
      since = d.v;
      for (final r in d.replies.entries) {
        final q = queue.where((q) => q.id == r.key).firstOrNull;
        if (q == null) continue;
        queue.remove(q);
        answers.add(
          Answer(
            q,
            Seal.openMap(r.value, key, label: Seal.reply(box, q.id)) ??
                const {'ok': false, 'why': 'failed'},
          ),
        );
      }
      if (d.schoolSeen != null) schoolSeen = d.schoolSeen;
      if (d.push != null) push = d.push;
      if (!d.more) break;
    }
    _applyRoutes();
    return SyncReport(
      before: before,
      changed: changed,
      answers: answers,
      lan: lan,
    );
  }

  /// ښوونځی نوې پتې وايي (`net`)، نوم یې بدل شوی…
  void _applyRoutes() {
    final net = part('net');
    if (net.isNotEmpty) {
      final r = net['relay'];
      if (r is String) relay = Uri.tryParse(r) ?? relay;
      lan = [
        for (final u in net['lan'] as List? ?? const []) ?Uri.tryParse('$u'),
      ];
    }
    final head = part('head');
    final name = (head['school'] as Map?)?['name'];
    if (name is String && name.isNotEmpty) schoolName = name;
    final me = (head['me'] as Map?)?['name'];
    if (me is String && me.isNotEmpty) person = me;
  }

  /// د کارن په خوښه وتل: ښوونځی هم پوه شي، که لار وي.
  Future<void> leave({http.Client? client}) async {
    for (final base in [?relay, ...lan]) {
      final c = LinkClient(
        base,
        client: client,
        timeout: const Duration(seconds: 6),
      );
      try {
        await c.unlink(token);
        return;
      } on LinkFailure catch (e) {
        if (e.problem == LinkProblem.revoked) return;
      } finally {
        if (client == null) c.close();
      }
    }
  }
}

/// په Wi‑Fi کې غږ: «ښوونځی چېرته دی؟» — هغه پتې چې ځواب يې ورکړ.
///
/// د روټر ډېر وخت هر سهار کمپیوټر ته بله پته ورکوي؛ دا هغه ستونزه حلوي
/// پرته له دې چې څوک پته په لاس ولیکي.
Future<List<Uri>> findSchools({
  String? school,
  Duration wait = const Duration(milliseconds: 1200),
  InternetAddress? to,
  int port = discoveryPort,
}) async {
  final found = <String, Uri>{};
  RawDatagramSocket? s;
  try {
    s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    s.broadcastEnabled = true;
    final done = Completer<void>();
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = s!.receive();
      if (d == null) return;
      try {
        final j = jsonDecode(utf8.decode(d.data)) as Map<String, dynamic>;
        if (j['link'] != linkVersion) return;
        if (school != null && j['school'] != school) return;
        final u = Uri(
          scheme: 'http',
          host: d.address.address,
          port: (j['port'] as num).toInt(),
        );
        found['$u'] = u;
        if (school != null && !done.isCompleted) done.complete();
      } on Object {
        // د بل پروګرام غږ.
      }
    }, onError: (Object _) {});
    final ask = utf8.encode(discoveryAsk);
    final target = to ?? InternetAddress('255.255.255.255');
    // UDP ورکېدی شي — درې ځله.
    for (var i = 0; i < 3 && !done.isCompleted; i++) {
      s.send(ask, target, port);
      await Future.any([done.future, Future<void>.delayed(wait ~/ 3)]);
    }
  } on Object {
    // شبکه نشته یا اجازه نه لرو.
  } finally {
    s?.close();
  }
  return found.values.toList();
}
