import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:school_link/school_link.dart';
import 'package:shelf/shelf.dart';

import '../data/db/database.dart';
import '../link/link_store.dart';
import 'local_server.dart';

/// د Wi‑Fi پوست‌بکس لارې — کټ مټ لکه `relay/core.js`، نو تلیفون یوازې یوه
/// ژبه زده لري. (د ازموینې لپاره `Handler` دی، نه پرانیستی پورټ.)
Handler buildLinkApi(LocalServer s) {
  final store = s.store;

  Future<Response> claim(Request q) async {
    final b = await _body(q, 4000);
    final (id, token) = (b?['id'], b?['token']);
    if (id is! String || token is! String || !_hash.hasMatch(token)) {
      return _json({'error': 'bad'}, 400);
    }
    final r = await store.claim(
      inviteId: id,
      tokenHash: token,
      sealedName: b!['n'] as String?,
      platform: b['os'] as String? ?? 'android',
      ip: _ip(q),
      now: s.now(),
    );
    return switch (r) {
      ClaimOk(:final data) => _json({'d': data}),
      ClaimUnknown() => _json({'error': 'unknown'}, 404),
      ClaimUsed() => _json({'error': 'used'}, 410),
    };
  }

  Future<Response> box(Request q, Device d) async {
    final since = int.tryParse(q.url.queryParameters['since'] ?? '0');
    if (since == null || since < 0) return _json({'error': 'since'}, 400);
    await s.refresh();
    final x = await store.delta(
      d.boxId!,
      since: since,
      waiting: [
        for (final id in (q.url.queryParameters['r'] ?? '').split(','))
          if (id.isNotEmpty) id,
      ],
    );
    return _json({
      'v': x.v,
      'items': [
        for (final p in x.parts) {'p': p.part, 'v': p.v, 'd': p.data},
      ],
      'more': x.more,
      'replies': [
        for (final r in x.replies.entries) {'id': r.key, 'd': r.value},
      ],
      'seen': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<Response> commands(Request q, Device d) async {
    final items = (await _body(q, 64000))?['items'];
    if (items is! List || items.length > 50) {
      return _json({'error': 'bad'}, 400);
    }
    for (final c in items) {
      if (c is! Map || c['id'] is! String || c['d'] is! String) {
        return _json({'error': 'bad'}, 400);
      }
      await s.desk.handle(
        boxId: d.boxId!,
        id: c['id'] as String,
        data: c['d'] as String,
        device: d,
        told: true,
      );
    }
    return _json({'ok': true});
  }

  Future<Response> phone(
    Request q,
    Future<Response> Function(Request, Device) then,
  ) async {
    final h = q.headers['authorization'] ?? '';
    final d = h.startsWith('Bearer ')
        ? await store.byHash(Secret.hash(h.substring(7).trim()))
        : null;
    if (d == null) return _json({'error': 'token'}, 401);
    if (d.revokedAt != null || d.boxId == null) {
      return _json({'error': 'off'}, 410);
    }
    await store.touch(d, at: s.now(), ip: _ip(q));
    return then(q, d);
  }

  Future<Response> route(Request q) async {
    switch ('${q.method} /${q.url.path}') {
      case 'GET /v1/ping':
        return _json({
          'ok': true,
          'lan': true,
          'school': (await store.identity()).id,
        });
      case 'POST /v1/claim':
        return claim(q);
      case 'GET /v1/box':
        return phone(q, box);
      case 'POST /v1/commands':
        return phone(q, commands);
      case 'POST /v1/push':
        // د چټکې خبرتیا نښه یوازې د انټرنټ پوست‌بکس ته په کار ده.
        return phone(q, (_, _) async => _json({'ok': true}));
      case 'POST /v1/unlink':
        return phone(q, (_, d) async {
          await store.revoke(d.id, now: s.now());
          return _json({'ok': true});
        });
      case 'GET /' || 'GET /j':
        final page = q.url.path == 'j'
            ? (s.appFile() == null ? 'join-noapp' : 'join')
            : 'home';
        return Response.ok(
          await rootBundle.loadString('assets/link/$page.html'),
          headers: {
            'content-type': 'text/html; charset=utf-8',
            'cache-control': 'no-store',
          },
        );
      case 'GET /app':
        final f = s.appFile();
        if (f == null) return _json({'error': 'path'}, 404);
        return Response.ok(
          f.openRead(),
          headers: {
            'content-type': 'application/vnd.android.package-archive',
            'content-length': '${await f.length()}',
            'content-disposition': 'attachment; filename="school-app.apk"',
          },
        );
    }
    return _json({'error': 'path'}, 404);
  }

  return (q) async {
    // د loopback غوښتنې زموږ خپله کتنه ده، نه د چا تلیفون.
    final ip = _ip(q);
    if (ip != null && !ip.startsWith('127.')) s.stats.record(ip);
    try {
      return await route(q);
    } on Object catch (e, t) {
      stderr.writeln('link-api /${q.url.path}: $e\n$t');
      return _json({'error': 'busy'}, 503);
    }
  };
}

final _hash = RegExp(r'^[0-9a-f]{64}$');

Response _json(Map<String, Object?> body, [int status = 200]) => Response(
  status,
  body: jsonEncode({'link': linkVersion, ...body}),
  headers: {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
  },
);

Future<Map<String, dynamic>?> _body(Request q, int max) async {
  final b = BytesBuilder(copy: false);
  await for (final part in q.read()) {
    b.add(part);
    if (b.length > max) return null;
  }
  try {
    final v = jsonDecode(utf8.decode(b.takeBytes()));
    return v is Map<String, dynamic> ? v : null;
  } on FormatException {
    return null;
  }
}

String? _ip(Request q) {
  final i = q.context['shelf.io.connection_info'];
  return i is HttpConnectionInfo ? i.remoteAddress.address : null;
}
