import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:school_link/school_link.dart';

import '../data/db/database.dart';
import 'commands.dart';
import 'link_store.dart';
import 'mailbox.dart';

/// ولې پوست‌بکس ته نه شو رسېدلی.
enum RelayProblem {
  /// انټرنټ نشته.
  offline,

  /// د کمپیوټر نېټه یا ساعت غلط دی — خوندي اړیکه نه جوړېږي.
  clock,

  /// دا پته د ښوونځي پوست‌بکس نه دی.
  strange,

  /// پوست‌بکس دا ښوونځی نه مني (د ثبت کلي ناسم دی).
  refused,

  /// همدا ډیټابیس پر بل کمپیوټر هم کار کوي.
  otherComputer,

  /// د پوست‌بکس ځای ډک دی، یا بوخت دی.
  busy,
}

class RelayFailure implements Exception {
  final RelayProblem problem;
  final String? detail;

  /// بل کمپیوټر وروستی ځل کله وصل و.
  final DateTime? seen;
  const RelayFailure(this.problem, {this.detail, this.seen});
  @override
  String toString() => 'RelayFailure(${problem.name}, $detail)';
}

/// **له پوست‌بکس سره یوه لنډه خبره**: نوي پاکټونه پرېږدي، غوښتنې او نوي
/// تلیفونونه اخلي. تل کمپیوټر زنګ وهي — هېڅوک کمپیوټر ته نه راننوځي، نو نه
/// د روټر تنظیم ته اړتیا شته او نه ثابتې پتې ته.
class RelaySync {
  final LinkStore store;
  final Mailbox mailbox;
  final CommandDesk desk;
  final http.Client _http;

  /// د دې کمپیوټر نښه — په ډیټابیس کې نه، ځکه چې کاپي به هم درلوده.
  final String instance;
  final DateTime Function() now;

  RelaySync({
    required this.store,
    required this.mailbox,
    required this.desk,
    required this.instance,
    required this.now,
    http.Client? client,
  }) : _http = client ?? http.Client();

  void close() => _http.close();

  static const _chunk = 260 * 1024;
  static const _timeout = Duration(seconds: 40);

  /// هغه تلیفونونه چې ثبت شول — بل ځل پوست‌بکس ته ویل کېږي.
  final _told = <String>{};
  bool _resync = false;

  /// د پتې وروستی `#…` د ثبت کلي دی، که پوست‌بکس يې غواړي.
  static ({Uri base, String? key}) split(Uri relay) => (
    base: relay.removeFragment(),
    key: relay.fragment.isEmpty ? null : relay.fragment,
  );

  /// یو ګام. `true` = نور کار پاتې دی، همدا اوس بیا.
  Future<bool> step(
    Uri relay, {
    required Set<String> wake,
    bool takeover = false,
  }) async {
    final (:base, :key) = split(relay);
    final me = await store.identity();
    if (await store.get('registered') != '$base') {
      // نوی پوست‌بکس: هر څه له سره.
      final r = await _post(base, '/v1/schools', {
        'id': me.id,
        'secret': Secret.hash(me.secret),
        'instance': instance,
        'key': ?key,
      });
      if (r.status == 403) {
        throw const RelayFailure(RelayProblem.refused);
      }
      if (r.status != 200) {
        throw RelayFailure(RelayProblem.strange, detail: 'HTTP ${r.status}');
      }
      await store.set('cursor', 0);
      await store.set('pending', null);
      await store.set('seen_since', null);
      await store.set('registered', base);
    }

    final cursor = await store.getInt('cursor');
    final c = await _collect(cursor);
    final replies =
        await (store.db.select(store.db.linkCommands)
              ..where((r) => r.told.equals(false))
              ..limit(60))
            .get();
    final told = _told.toList();
    final ring = c.complete ? wake.toList() : const <String>[];
    // که ځواب په لار کې ورک شي، بل ځل پوهېږو چې دا ټوټه رسېدلې وه.
    if (c.top != cursor) await store.set('pending', c.top);

    final r = await _post(base, '/v1/sync', {
      'instance': instance,
      'from': cursor,
      'top': c.top,
      'puts': c.puts,
      if (c.invites.isNotEmpty) 'invites': c.invites,
      if (c.phones.isNotEmpty) 'phones': c.phones,
      if (told.isNotEmpty) 'told': told,
      if (replies.isNotEmpty)
        'replies': [
          for (final x in replies) {'id': x.id, 'd': x.reply},
        ],
      if (ring.isNotEmpty) 'wake': ring,
      if (_resync) 'resync': true,
      if (takeover) 'takeover': true,
      'seenSince': await store.getInt('seen_since'),
    }, bearer: '${me.id}.${me.secret}');
    final j = r.json;

    if (r.status == 401) {
      await store.set('registered', null);
      return true;
    }
    if (r.status == 409 && j['error'] == 'instance') {
      throw RelayFailure(
        RelayProblem.otherComputer,
        seen: j['seen'] is num
            ? DateTime.fromMillisecondsSinceEpoch((j['seen'] as num).toInt())
            : null,
      );
    }
    if (r.status == 409) {
      await _realign(cursor, (j['top'] as num).toInt());
      return true;
    }
    if (r.status == 413 || r.status == 429 || r.status >= 500) {
      throw RelayFailure(RelayProblem.busy, detail: 'HTTP ${r.status}');
    }
    if (r.status != 200) {
      throw RelayFailure(RelayProblem.strange, detail: 'HTTP ${r.status}');
    }

    await store.set('cursor', c.top);
    await store.set('pending', null);
    _resync = false;
    _told.removeAll(told);
    wake.removeAll(ring);
    final rest = (j['wake'] as Map?)?['rest'];
    if (rest is List) wake.addAll(rest.cast<String>());
    if (replies.isNotEmpty) {
      await (store.db.update(store.db.linkCommands)
            ..where((x) => x.id.isIn([for (final r in replies) r.id])))
          .write(const LinkCommandsCompanion(told: Value(true)));
    }
    await _seen(j['seen'] as List? ?? const []);
    final claims = await _claims(j['claims'] as List? ?? const []);
    final asked = await _commands(j['commands'] as List? ?? const []);
    return !c.complete || claims || asked || wake.isNotEmpty;
  }

  /// د `after` وروسته هر څه، د نسخې په ترتیب، تر یوې ټوټې پورې.
  Future<_Chunk> _collect(int after) async {
    const limit = 500;
    final rows = await store.db
        .customSelect(
          "SELECT 'p' AS k, box_id AS b, part AS i, v, data AS d, 0 AS x, 0 AS m "
          'FROM link_parts WHERE v > ?1 '
          "UNION ALL SELECT 'i', box_id, id, v, data, expires_at, max_uses "
          'FROM link_invites WHERE v > ?1 '
          "UNION ALL SELECT 'd', box_id, token_hash, link_v, platform, "
          'revoked_at IS NOT NULL, 0 FROM devices '
          'WHERE link_v > ?1 AND box_id IS NOT NULL '
          'ORDER BY v LIMIT $limit',
          variables: [Variable<int>(after)],
        )
        .get();
    final out = _Chunk(after);
    var bytes = 0;
    for (final (n, r) in rows.indexed) {
      final d = r.data['d'] as String?;
      if (n > 0 && bytes + (d?.length ?? 0) > _chunk) {
        out.complete = false;
        return out;
      }
      bytes += (d?.length ?? 0) + 160;
      final (b, i, v) = (r.data['b'], r.data['i'], r.read<int>('v'));
      switch (r.data['k']) {
        case 'p':
          // نوی پوست‌بکس د ړنګو برخو له نښو سره کار نه لري.
          if (d != null || after > 0) {
            out.puts.add({'b': b, 'p': i, 'v': v, 'd': d});
          }
        case 'i':
          out.invites.add({
            'id': i,
            'b': b,
            'd': d,
            'ttl': r.read<int>('x') * 1000 - now().millisecondsSinceEpoch,
            'max': r.data['m'],
          });
        case 'd':
          out.phones.add({'t': i, 'b': b, 'os': d, 'off': r.data['x']});
      }
      out.top = v;
    }
    out.complete = rows.length < limit;
    return out;
  }

  /// پوست‌بکس بله شمېره یادوي: یا د تېر ځل ځواب ورک شوی و، یا پوست‌بکس
  /// زوړ دی، یا **زموږ** ډیټابیس له زوړ بیک‌اپه راغلی.
  Future<void> _realign(int cursor, int top) async {
    final pending = await store.getInt('pending');
    if (top == pending || top < cursor) {
      await store.set('cursor', top);
    } else {
      await mailbox.restamp(after: top);
      await store.set('cursor', top);
      await store.set('seen_since', null);
      _resync = true;
      _restamped = true;
    }
    await store.set('pending', null);
  }

  /// پاکټونه باید مخکې له بل ګامه بیا جوړ شي.
  bool _restamped = false;
  bool takeRestamped() {
    final r = _restamped;
    _restamped = false;
    return r;
  }

  Future<void> _seen(List<Object?> list) async {
    var last = await store.getInt('seen_since');
    for (final s in list.cast<Map<String, dynamic>>()) {
      final at = (s['at'] as num).toInt();
      if (at > last) last = at;
      final d = await store.byHash(s['t'] as String);
      if (d == null) continue;
      if (s['off'] == 1) {
        if (d.revokedAt == null) await store.revoke(d.id, now: now());
      } else {
        await store.touch(d, at: DateTime.fromMillisecondsSinceEpoch(at));
      }
    }
    if (list.isNotEmpty) await store.set('seen_since', last);
  }

  Future<bool> _claims(List<Object?> list) async {
    for (final c in list.cast<Map<String, dynamic>>()) {
      final token = c['t'] as String;
      _told.add(token);
      if (await store.byHash(token) != null) continue;
      final r = await store.claim(
        inviteId: c['i'] as String? ?? '',
        tokenHash: token,
        sealedName: c['n'] as String?,
        platform: c['os'] as String? ?? 'android',
        now: now(),
        checked: true,
      );
      // د هغه بکس کلي نور نه لرو (له زوړ بیک‌اپه وروسته) — تلیفون دې
      // پوه شي چې نوی کوډ ته اړتیا لري.
      if (r is! ClaimOk) await _orphan(token, c['b'] as String);
    }
    return list.isNotEmpty;
  }

  Future<void> _orphan(String token, String box) async {
    final v = await store.nextV();
    await store.db
        .into(store.db.devices)
        .insert(
          DevicesCompanion.insert(
            name: '—',
            role: 'parent',
            tokenHash: token,
            revokedAt: Value(now()),
            boxId: Value(box),
            linkV: Value(v),
          ),
        );
  }

  Future<bool> _commands(List<Object?> list) async {
    for (final c in list.cast<Map<String, dynamic>>()) {
      final id = c['id'] as String;
      final box = c['b'] as String;
      final reply = await desk.handle(
        boxId: box,
        id: id,
        data: c['d'] as String,
        device: await store.byHash(c['t'] as String),
      );
      if (reply != null) continue;
      // نه پرانیستل کېږي — که ځواب ورنه کړو، تل به بیا راځي.
      await store.db
          .into(store.db.linkCommands)
          .insert(
            LinkCommandsCompanion.insert(
              id: id,
              boxId: box,
              kind: '?',
              reply: '',
              at: Value(now()),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
    return list.isNotEmpty;
  }

  // ── د شبکې یوه غوښتنه ───────────────────────────────────

  Future<({int status, Map<String, dynamic> json})> _post(
    Uri base,
    String path,
    Object body, {
    String? bearer,
  }) => _call('POST', base, path, body: body, bearer: bearer);

  /// د پتې ازموینه: په رښتیا د ښوونځي پوست‌بکس دی؟
  Future<void> check(Uri relay) async {
    final r = await _call('GET', split(relay).base, '/v1/ping');
    if (r.status != 200 || r.json['relay'] != true) {
      throw const RelayFailure(RelayProblem.strange);
    }
  }

  Future<({int status, Map<String, dynamic> json})> _call(
    String method,
    Uri base,
    String path, {
    Object? body,
    String? bearer,
  }) async {
    final http.Response r;
    try {
      final q =
          http.Request(method, Uri.parse('${InviteLink.trimBase(base)}$path'))
            ..followRedirects = false
            ..headers['accept'] = 'application/json';
      if (bearer != null) q.headers['authorization'] = 'Bearer $bearer';
      if (body != null) {
        q.headers['content-type'] = 'application/json; charset=utf-8';
        q.body = jsonEncode(body);
      }
      r = await http.Response.fromStream(
        await _http.send(q).timeout(_timeout),
      ).timeout(_timeout);
    } on TimeoutException {
      throw const RelayFailure(RelayProblem.offline, detail: 'timeout');
    } on HandshakeException catch (e) {
      throw RelayFailure(
        '$e'.contains('CERTIFICATE')
            ? RelayProblem.clock
            : RelayProblem.offline,
        detail: e.message,
      );
    } on SocketException catch (e) {
      throw RelayFailure(RelayProblem.offline, detail: e.message);
    } on http.ClientException catch (e) {
      throw RelayFailure(RelayProblem.offline, detail: e.message);
    }
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (j['link'] == linkVersion) return (status: r.statusCode, json: j);
    } on Object {
      // لاندې.
    }
    throw RelayFailure(
      r.statusCode >= 500 ? RelayProblem.busy : RelayProblem.strange,
      detail: 'HTTP ${r.statusCode}',
    );
  }
}

class _Chunk {
  int top;
  bool complete = true;
  final puts = <Map<String, Object?>>[];
  final invites = <Map<String, Object?>>[];
  final phones = <Map<String, Object?>>[];
  _Chunk(this.top);
}
