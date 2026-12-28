import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'link.dart';
import 'wire.dart';

/// ولې ونه شوه — تلیفون باید هر حالت ته بله خبره وکړي.
enum LinkProblem {
  /// هېڅ ځواب نه راځي: انټرنټ نشته یا کمپیوټر بند دی.
  offline,

  /// دا کوډ نه پېژندل کېږي.
  unknownCode,

  /// کوډ زوړ شوی یا تر حده زیات کارول شوی.
  usedUp,

  /// ښوونځي دا تلیفون لرې کړی.
  revoked,

  /// دا ځای تلیفون (لا) نه پېژني — ښايي پوست‌بکس نوی وي او ښوونځي لا نه
  /// وي ډک کړی. **پرې کول نه دي**؛ بل ځل بیا هڅه.
  unknownPhone,

  /// ځواب راغی خو د ښوونځي د پوست‌بکس نه دی (د هوټل Wi‑Fi پاڼه…).
  strange,

  /// پوست‌بکس بوخت دی — وروسته بیا.
  busy,
}

class LinkFailure implements Exception {
  final LinkProblem problem;
  final String? detail;
  const LinkFailure(this.problem, [this.detail]);
  @override
  String toString() =>
      'LinkFailure($problem${detail == null ? '' : ', $detail'})';
}

/// **د تلیفون خوا** — یوه ژبه، دوه ځایونه: په انټرنټ کې پوست‌بکس، او په
/// ښوونځي کې پخپله کمپیوټر. دواړه هماغه لارې او هماغه تړلي پاکټونه لري.
class LinkClient {
  final Uri base;
  final http.Client _http;
  final Duration timeout;

  LinkClient(
    this.base, {
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  }) : _http = client ?? http.Client();

  void close() => _http.close();

  /// د ښوونځي پېژندګلو — په Wi‑Fi کې د موندلو لپاره.
  Future<({String? school, bool lan})> ping() async {
    final j = await _call('GET', '/v1/ping');
    return (school: j['school'] as String?, lan: j['lan'] == true);
  }

  /// د بلنې منل؛ تړلی پاکټ راګرځوي (د کوډ کلي يې پرانیزي).
  Future<String> claim({
    required String invite,
    required String tokenHash,
    required String device,
    String platform = 'android',
  }) async {
    final j = await _call(
      'POST',
      '/v1/claim',
      body: {'id': invite, 'token': tokenHash, 'n': device, 'os': platform},
    );
    return j['d'] as String;
  }

  Future<BoxDelta> box(
    String token, {
    int since = 0,
    Iterable<String> waiting = const [],
  }) async {
    final q = {
      'since': '$since',
      if (waiting.isNotEmpty) 'r': waiting.join(','),
    };
    return BoxDelta.parse(
      await _call('GET', '/v1/box', token: token, query: q),
    );
  }

  Future<void> send(String token, List<SealedCommand> items) => _call(
    'POST',
    '/v1/commands',
    token: token,
    body: {
      'items': [for (final c in items) c.toJson()],
    },
  );

  Future<void> setPush(String token, String? pushToken) =>
      _call('POST', '/v1/push', token: token, body: {'token': pushToken});

  Future<void> unlink(String token) =>
      _call('POST', '/v1/unlink', token: token, body: const {});

  Future<Map<String, dynamic>> _call(
    String method,
    String path, {
    String? token,
    Map<String, String>? query,
    Object? body,
  }) async {
    final uri = Uri.parse(
      '${InviteLink.trimBase(base)}$path',
    ).replace(queryParameters: query);
    final http.Response r;
    try {
      final q = http.Request(method, uri)
        ..followRedirects = false
        ..headers['accept'] = 'application/json';
      if (token != null) q.headers['authorization'] = 'Bearer $token';
      if (body != null) {
        q.headers['content-type'] = 'application/json; charset=utf-8';
        q.body = jsonEncode(body);
      }
      r = await http.Response.fromStream(
        await _http.send(q).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const LinkFailure(LinkProblem.offline, 'timeout');
    } on SocketException catch (e) {
      throw LinkFailure(LinkProblem.offline, e.message);
    } on HandshakeException catch (e) {
      throw LinkFailure(LinkProblem.offline, e.message);
    } on http.ClientException catch (e) {
      throw LinkFailure(LinkProblem.offline, e.message);
    }
    Map<String, dynamic>? j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } on Object {
      j = null;
    }
    // د هوټل یا مخابراتي شرکت «لومړی ننوځئ» پاڼه JSON نه ده.
    if (j == null || j['link'] != linkVersion) {
      throw LinkFailure(
        r.statusCode >= 500 ? LinkProblem.busy : LinkProblem.strange,
        'HTTP ${r.statusCode}',
      );
    }
    return switch (r.statusCode) {
      200 => j,
      404 => throw const LinkFailure(LinkProblem.unknownCode),
      410 when path == '/v1/claim' => throw const LinkFailure(
        LinkProblem.usedUp,
      ),
      401 => throw const LinkFailure(LinkProblem.unknownPhone),
      410 => throw const LinkFailure(LinkProblem.revoked),
      429 || >= 500 => throw const LinkFailure(LinkProblem.busy),
      _ => throw LinkFailure(LinkProblem.strange, 'HTTP ${r.statusCode}'),
    };
  }
}
