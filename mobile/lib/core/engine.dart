import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:school_link/school_link.dart';

import 'model.dart';
import 'store.dart';

/// که بلنه یوازې کوډ وي (پرته له لینکه) او تلیفون د ښوونځي په Wi‑Fi کې نه
/// وي. د ښوونځي خپل APK يې په `--dart-define=RELAY_URL=` ټاکلی شي.
const builtInRelay = String.fromEnvironment('RELAY_URL');

typedef Discover = Future<List<Uri>> Function(String? school);
typedef OnReport = Future<void> Function(PhoneLink link, SyncReport report);

/// **د اپ زړه.** تړاوونه ساتي، پخپله يې تازه کوي، او د کارن هر کار سمدلاسه
/// ښیي — که انټرنټ هم نه وي؛ بیا يې پخپله لېږي.
///
/// کارن هېڅکله «بیا ونښلوه» نه ویني: د Wi‑Fi پرېښودل، د کمپیوټر د پتې
/// بدلېدل، او څو ورځې بې انټرنټه — ټول همدلته هوارېږي.
class LinkEngine extends ChangeNotifier {
  final LinkBook book;
  final http.Client? client;
  final Discover discover;
  final DateTime Function() now;

  /// نوي معلومات راورسېدل — د خبرتیاوو لپاره.
  OnReport? onReport;

  /// ښوونځي یوې غوښتنې ته ځواب ورکړ.
  void Function(PhoneLink link, Answer answer)? onAnswer;

  List<PhoneLink> links = [];
  Prefs prefs = Prefs();
  final Map<String, LinkFailure?> _trouble = {};
  final Map<String, bool> _lan = {};
  final Map<String, Set<int>> _seen = {};
  final Map<String, DateTime> _lookedNear = {};

  LinkEngine({
    required this.book,
    this.client,
    Discover? discover,
    DateTime Function()? now,
  }) : discover = discover ?? ((school) => findSchools(school: school)),
       now = now ?? DateTime.now;

  Future<void> open() async {
    links = await book.load();
    prefs = await book.prefs();
    notifyListeners();
  }

  // ── روان تړاو او ماشوم ──────────────────────────────────

  PhoneLink? get current =>
      links.where((l) => l.id == prefs.link).firstOrNull ?? links.firstOrNull;

  Child? get child {
    final l = current;
    if (l == null) return null;
    final all = l.children;
    return all.where((c) => c.id == prefs.child[l.id]).firstOrNull ??
        all.firstOrNull;
  }

  void select(PhoneLink l, [int? child]) {
    prefs.link = l.id;
    if (child != null) prefs.child[l.id] = child;
    unawaited(book.savePrefs(prefs));
    notifyListeners();
  }

  Future<void> edit(void Function(Prefs p) f) async {
    f(prefs);
    notifyListeners();
    await book.savePrefs(prefs);
  }

  LinkFailure? trouble(PhoneLink l) => _trouble[l.id];

  /// وروستی ځل د ښوونځي په Wi‑Fi کې نېغ وصل و.
  bool viaLan(PhoneLink l) => _lan[l.id] ?? false;

  // ── نښلول ───────────────────────────────────────────────

  /// بلنه مني. تلیفون خپله نښه **دمخه** ساتي: که انټرنټ د ځواب په نیمایي کې
  /// پرې شي، بله هڅه هماغه تلیفون دی، نه نوی.
  Future<PhoneLink> join(
    InviteLink invite, {
    required String device,
    String? address,
  }) async {
    final mark = Secret.hash(invite.code);
    if (prefs.joinCode != mark || prefs.joinToken == null) {
      prefs
        ..joinCode = mark
        ..joinToken = Secret.id(32);
      await book.savePrefs(prefs);
    }
    final typed = address == null ? null : relayAddress(address);
    final also = <Uri>[
      ?typed,
      if (invite.base == null) ...[
        ...await discover(null),
        if (builtInRelay.isNotEmpty) Uri.parse(builtInRelay),
        for (final l in links) ?l.relay,
      ],
    ];
    if (invite.base == null && also.isEmpty) {
      throw const LinkFailure(LinkProblem.offline, 'no address');
    }
    final l = await PhoneLink.join(
      invite,
      token: prefs.joinToken!,
      device: device,
      keys: await keysOf(invite.code),
      also: also,
      client: client,
    );
    // هماغه کور بیا نښلول شو: زوړ تړاو يې ځای پرېږدي.
    links = [
      for (final x in links)
        if (x.id != l.id) x,
      l,
    ];
    prefs
      ..link = l.id
      ..joinCode = null
      ..joinToken = null;
    await book.save(l);
    await book.savePrefs(prefs);
    notifyListeners();
    await refresh(l);
    return l;
  }

  /// `post.example.com` ← د پاڼې پر مخ لیکل شوې پته.
  static Uri? relayAddress(String text) {
    var t = text.trim();
    if (t.isEmpty) return null;
    if (!t.contains('://')) t = 'https://$t';
    final u = Uri.tryParse(t);
    if (u == null || !u.host.contains('.')) return null;
    return u.scheme == 'https' || PhoneLink.isLan(u) ? u : null;
  }

  /// کارن وځي: ښوونځی هم خبرېږي، تلیفون هر څه هېروي.
  Future<void> remove(PhoneLink l) async {
    links = [
      for (final x in links)
        if (x.id != l.id) x,
    ];
    if (prefs.link == l.id) prefs.link = null;
    prefs.child.remove(l.id);
    await book.remove(l.id);
    await book.savePrefs(prefs);
    notifyListeners();
    unawaited(l.leave(client: client).catchError((Object _) {}));
  }

  // ── تازه کول ────────────────────────────────────────────

  final Map<String, Future<bool>> _running = {};
  bool busy(PhoneLink l) => _running.containsKey(l.id);

  Future<void> refreshAll() => Future.wait([for (final l in links) refresh(l)]);

  /// یو وخت یوازې یو ګام؛ دویم غوښتونکی د هماغه پای ته په تمه وي.
  Future<bool> refresh(PhoneLink l) =>
      _running[l.id] ??= _refresh(l).whenComplete(() {
        _running.remove(l.id);
        if (!_dead) notifyListeners();
      });

  Future<bool> _refresh(PhoneLink l) async {
    if (l.revoked) return false;
    if (!_dead) scheduleMicrotask(() => _dead ? null : notifyListeners());
    try {
      SyncReport r;
      final near = await _maybeNear(l);
      try {
        r = await l.sync(
          client: client,
          tryLan: near || l.relay == null,
          discover: near || l.relay == null ? discover : null,
          now: now(),
        );
      } on LinkFailure catch (e) {
        // انټرنټ نشته — ښايي کمپیوټر په همدې Wi‑Fi کې وي.
        if (e.problem != LinkProblem.offline || near || l.relay == null) {
          rethrow;
        }
        r = await l.sync(client: client, discover: discover, now: now());
      }
      _trouble[l.id] = null;
      _lan[l.id] = r.lan;
      await book.save(l);
      if (r.changed.isNotEmpty) await onReport?.call(l, r);
      for (final a in r.answers) {
        onAnswer?.call(l, a);
      }
      return true;
    } on LinkFailure catch (e) {
      _trouble[l.id] = e;
      await book.save(l);
      return false;
    }
  }

  /// د ښوونځي په Wi‑Fi کې یو؟ له کوره هر ځل د کمپیوټر پوښتل دوه ثانیې
  /// ضایع کوي — نو یوازې هغه مهال چې د تلیفون پته د ښوونځي په شبکه کې وي،
  /// یا هر لس دقیقې یو ځل (د ښوونځي شبکه ښايي بدله شوې وي).
  Future<bool> _maybeNear(PhoneLink l) async {
    if (l.lan.isEmpty) return false;
    if (l.lan.any((u) => u.host == '127.0.0.1')) return true;
    final mine = await localAddresses();
    if (mine.isEmpty) return false;
    String net(String ip) => ip.substring(0, ip.lastIndexOf('.') + 1);
    final nets = {for (final ip in mine) net(ip)};
    if (l.lan.any((u) => u.host.contains('.') && nets.contains(net(u.host)))) {
      return true;
    }
    final last = _lookedNear[l.id];
    if (last != null && now().difference(last).inMinutes.abs() < 10) {
      return false;
    }
    _lookedNear[l.id] = now();
    return true;
  }

  /// د کوډ کلي — درنه محاسبه، په بله پروسه کې (په ازموینه کې بدلېږي).
  Future<InviteKeys> Function(String code) keysOf = (c) =>
      compute(InviteKeys.of, c);

  /// د دې تلیفون پتې (په ازموینه کې بدلېږي).
  Future<List<String>> Function() localAddresses = _localAddresses;
  static Future<List<String>> _localAddresses() async {
    try {
      return [
        for (final i in await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        ))
          for (final a in i.addresses)
            if (PhoneLink.isLan(Uri(scheme: 'http', host: a.address)))
              a.address,
      ];
    } on Object {
      return const [];
    }
  }

  // ── د کارن کارونه ───────────────────────────────────────

  /// غوښتنه ثبتوي او سمدلاسه يې لېږي؛ که انټرنټ نه وي، پخپله بیا ځي.
  Future<void> ask(PhoneLink l, String kind, Json body) async {
    l.ask(kind, body, now: now());
    await book.save(l);
    notifyListeners();
    // که همدا اوس بل ګام روان وي، هغه دا نوې غوښتنه ښايي ونه لري.
    await _running[l.id];
    await refresh(l);
  }

  Iterable<Outgoing> waiting(PhoneLink l, String kind) =>
      l.queue.where((q) => q.kind == kind);

  /// پیغام/خبرتیا لوستل شوه — سمدلاسه، پرته له ښوونځي.
  bool seen(PhoneLink l, int id) => _seen[l.id]?.contains(id) ?? false;

  Future<void> markRead(PhoneLink l, Iterable<int> ids) async {
    final mine = _seen[l.id] ??= {};
    final fresh = [
      for (final id in ids)
        if (mine.add(id)) id,
    ];
    if (fresh.isEmpty) return;
    await ask(l, l.isManager ? 'noti.read' : 'msg.read', {'ids': fresh});
  }

  int unread(PhoneLink l) => l.isManager
      ? l.alerts.where((a) => !a.read && !seen(l, a.id)).length
      : l.messages.where((m) => !m.read && !seen(l, m.id)).length;

  // ── د اپ د خلاصېدو پر مهال ──────────────────────────────

  Timer? _tick;

  /// اپ پرانیستی دی: ژر ژر تازه کېږي؛ که ځواب ته په تمه یو، لا ژر.
  void watch() {
    _tick?.cancel();
    final l = current;
    final waiting = l != null && l.queue.isNotEmpty;
    final wait = waiting
        ? 4
        : l == null
        ? 60
        : _trouble[l.id] != null
        ? 30
        : viaLan(l)
        ? 15
        : 45;
    _tick = Timer(Duration(seconds: wait), () async {
      final l = current;
      if (l != null) await refresh(l);
      if (_tick != null) watch();
    });
  }

  void rest() {
    _tick?.cancel();
    _tick = null;
  }

  /// بېرته راغلو: ښايي په شا کې یوه بله پروسه تازه معلومات راوړي وي.
  Future<void> reload() async {
    for (final l in [...links]) {
      final disk = await book.one(l.id);
      if (disk == null || disk.since <= l.since || busy(l)) continue;
      // هماغه توکی ډکوو، نه نوی — پرانیستې پاڼې يې په لاس کې لري.
      l
        ..since = disk.since
        ..schoolName = disk.schoolName
        ..person = disk.person
        ..relay = disk.relay
        ..lan = disk.lan
        ..revoked = disk.revoked
        ..syncedAt = disk.syncedAt
        ..schoolSeen = disk.schoolSeen
        ..push = disk.push
        ..pushToken = disk.pushToken;
      l.parts
        ..clear()
        ..addAll(disk.parts);
      l.queue
        ..clear()
        ..addAll(disk.queue);
    }
    if (!_dead) notifyListeners();
  }

  bool _dead = false;
  @override
  void dispose() {
    _dead = true;
    rest();
    super.dispose();
  }
}
