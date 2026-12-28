import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:school_link/school_link.dart';

import '../data/db/database.dart';
import '../server/local_server.dart';
import 'commands.dart';
import 'link_store.dart';
import 'mailbox.dart';
import 'relay_sync.dart';

/// هغه پوست‌بکس چې د پروګرام جوړوونکي ټاکلی (`--dart-define=RELAY_URL=…`).
/// ښوونځی يې نه لیکي او نه ويني؛ په خپله کار کوي.
const builtInRelay = String.fromEnvironment('RELAY_URL');

/// **د تلیفونونو اړیکه — یو ځای.** Wi‑Fi پوست‌بکس، انټرنټ پوست‌بکس، او هغه
/// ګړیال چې بدلونونه يې پخپله وړي. پاڼه يې یوازې حالت ښیي.
class LinkHub extends ChangeNotifier {
  final AppDatabase db;
  final String instance;
  final DateTime Function() now;
  final int port;

  /// د خپلو پتو لټون — په ازموینه کې بدلېږي.
  final Future<List<LanEndpoint>> Function(int port) lanLookup;

  late final LinkStore store = LinkStore(db, random: random);
  late final Mailbox mailbox = Mailbox(store);
  late final CommandDesk desk = CommandDesk(store, now: now);
  late final RelaySync _relaySync;
  late final LocalServer server = LocalServer(
    store: store,
    desk: desk,
    refresh: refresh,
    now: now,
    appFile: appFile,
  );

  LinkHub({
    required this.db,
    required this.instance,
    required this.now,
    this.port = LocalServer.defaultPort,
    this.discovery = true,
    this.random,
    http.Client? client,
    Future<List<LanEndpoint>> Function(int port)? lanLookup,
  }) : lanLookup = lanLookup ?? ((p) => LocalServer.lanEndpoints(port: p)) {
    _relaySync = RelaySync(
      store: store,
      mailbox: mailbox,
      desk: desk,
      instance: instance,
      now: now,
      client: client,
    );
  }

  final bool discovery;
  final math.Random? random;

  // ── حالت ────────────────────────────────────────────────

  bool _on = false;
  bool get isOn => _on;

  LinkRoutes _routes = const LinkRoutes();
  LinkRoutes get routes => _routes;
  bool get hasRelay => routes.relay != null;

  /// د Wi‑Fi دروازه ولې پرانیستل نه شوه.
  String? lanError;
  RelayFailure? relayError;
  DateTime? lastSync;
  bool get syncing => _busy;

  /// پوست‌بکس ته رسېدلي یو او هېڅ ستونزه نشته.
  bool get online => isOn && hasRelay && lastSync != null && relayError == null;

  Timer? _timer, _soon;
  StreamSubscription<void>? _changes;
  bool _busy = false, _again = false, _dead = false;
  int _fails = 0;
  final _wake = <String>{};

  static const _poll = Duration(seconds: 60);
  static const _debounce = Duration(seconds: 6);

  // ── چالان او بند ────────────────────────────────────────

  Future<void> start({bool restored = false}) async {
    if (_on || _dead) return;
    _on = true;
    if (restored) await mailbox.restamp();
    try {
      await server.start(port: port, discovery: discovery);
      lanError = null;
    } on SocketException catch (e) {
      // بل پروګرام دروازه نیولې. انټرنټ پوست‌بکس بیا هم کار کوي.
      lanError = e.osError?.message ?? e.message;
    }
    await _findRoutes();
    _changes = db.tableUpdates().listen((u) {
      if (u.any((t) => !t.table.startsWith('link_'))) _nudge();
    });
    notifyListeners();
    unawaited(sync());
  }

  Future<void> stop() async {
    _on = false;
    _timer?.cancel();
    _soon?.cancel();
    await _changes?.cancel();
    _changes = null;
    await server.stop();
    // روان ګام دې پای ته ورسېږي — ډیټابیس ښايي ډېر ژر وتړل شي.
    for (var i = 0; _busy && i < 100; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!_dead) notifyListeners();
  }

  @override
  void dispose() {
    _dead = true;
    _on = false;
    _timer?.cancel();
    _soon?.cancel();
    unawaited(_changes?.cancel());
    unawaited(server.stop());
    _relaySync.close();
    super.dispose();
  }

  // ── پتې ─────────────────────────────────────────────────

  static Uri? parseRelay(String? text) {
    var t = text?.trim() ?? '';
    if (t.isEmpty) return null;
    if (!t.contains('://')) t = 'https://$t';
    final u = Uri.tryParse(t);
    if (u == null || u.host.isEmpty) return null;
    // رمز شوې پاڼې هم HTTPS غواړي، چې څوک د تلیفون نښه ونه لوستلی شي؛
    // یوازې پر همدې کمپیوټر ازموینه له دې بهر ده.
    final local = u.host == 'localhost' || u.host == '127.0.0.1';
    if (u.scheme != 'https' && !(u.scheme == 'http' && local)) return null;
    return u;
  }

  Future<void> _findRoutes() async {
    final saved = await store.get('relay');
    final relay = parseRelay(saved ?? builtInRelay);
    final port = server.port;
    final lan = port == null
        ? const <Uri>[]
        : [for (final e in await lanLookup(port)) Uri.parse(e.url)];
    _routes = LinkRoutes(relay: relay, lan: lan);
    final base = '${shared.relay ?? ''}';
    final sig = '$base ${lan.join(',')}';
    final old = await store.get('routes');
    if (old == sig) return;
    if ((old ?? '').split(' ').first != base) {
      // خلاصې بلنې او هر پاکټ نوي پوست‌بکس ته.
      await store.set('registered', null);
      await store.resealInvites(shared, now: now());
    }
    await store.set('routes', sig);
    await mailbox.mark('net');
  }

  /// هغه پتې چې تلیفون يې ویني — د پوست‌بکس د ثبت کلي پکې **نشته**.
  LinkRoutes get shared => LinkRoutes(
    relay: routes.relay == null ? null : RelaySync.split(routes.relay!).base,
    lan: routes.lan,
  );

  /// د پوست‌بکس پته بدلول. لومړی ازمویل کېږي؛ ناسمه پته نه ثبتېږي.
  Future<void> setRelay(String? text) async {
    final uri = parseRelay(text);
    if (uri != null) await _relaySync.check(uri);
    await store.set('relay', uri ?? '');
    relayError = null;
    lastSync = null;
    _fails = 0;
    await _findRoutes();
    if (!_dead) notifyListeners();
    unawaited(sync());
  }

  /// د اپ فایل: د پروګرام یا ډیټابیس تر څنګ.
  File? appFile() {
    for (final dir in [
      File(Platform.resolvedExecutable).parent.path,
      ?databaseFolder,
    ]) {
      final f = File('$dir${Platform.pathSeparator}school-app.apk');
      if (f.existsSync()) return f;
    }
    return null;
  }

  String? databaseFolder;

  // ── روانه خبره ──────────────────────────────────────────

  /// ډیټابیس بدل شو — څو ثانیې انتظار (چې ډېر سکینونه یوځای شي).
  void _nudge() {
    if (!_on || (_soon?.isActive ?? false)) return;
    _soon = Timer(_debounce, () => unawaited(sync()));
  }

  Future<void>? _building;

  /// بدلې شوې برخې پاکټ کوي؛ که همدا اوس روان وي، هماغه ته انتظار.
  Future<void> refresh() async {
    while (_building != null) {
      await _building;
    }
    final c = Completer<void>();
    _building = c.future;
    try {
      final r = await mailbox.build(now: now(), routes: shared);
      if (hasRelay) _wake.addAll(r.wake);
    } finally {
      _building = null;
      c.complete();
    }
  }

  /// بشپړ ګام: جوړول، بیا له پوست‌بکس سره خبره. هېڅکله تېروتنه نه غورځوي.
  Future<void> sync({bool takeover = false}) async {
    if (!_on) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    _soon?.cancel();
    _timer?.cancel();
    if (!_dead) notifyListeners();
    try {
      await _findRoutes();
      await refresh();
      final relay = _routes.relay;
      if (relay != null) {
        for (var i = 0; _on && i < 2000; i++) {
          final more = await _relaySync.step(
            relay,
            wake: _wake,
            takeover: takeover,
          );
          if (_relaySync.takeRestamped() || more) {
            await refresh();
            continue;
          }
          break;
        }
        relayError = null;
        lastSync = now();
      }
      _fails = 0;
    } on RelayFailure catch (e) {
      relayError = e;
      _fails++;
    } on Object catch (e, t) {
      // ډیټابیس د بندېدو پر مهال تړل کېدی شي — پروګرام دې ونه غورځي.
      if (_on) debugPrint('link: $e\n$t');
      _fails++;
    } finally {
      _busy = false;
    }
    if (!_on || _dead) return;
    final wait = _fails == 0
        ? _poll
        : Duration(seconds: math.min(600, 30 << math.min(_fails - 1, 5)));
    _timer = Timer(wait, () => unawaited(sync()));
    if (_again) {
      _again = false;
      _nudge();
    }
    notifyListeners();
  }

  /// د کړکۍ یا شبکې بېرته راتلل: ژر بیا وګوره.
  Future<void> wakeUp() async {
    if (!_on) return;
    if (server.isRunning && !await server.isAlive()) {
      await server.stop();
      try {
        await server.start(port: port, discovery: discovery);
        lanError = null;
      } on SocketException catch (e) {
        lanError = e.osError?.message ?? e.message;
      }
    }
    _fails = 0;
    await sync();
  }

  // ── بلنې ────────────────────────────────────────────────

  Future<List<Ticket>> inviteParents(
    List<int> guardianIds, {
    int? byUserId,
    bool fresh = false,
  }) async {
    final t = await store.invite(
      await store.parentBoxes(guardianIds),
      now: now(),
      routes: shared,
      byUserId: byUserId,
      fresh: fresh,
    );
    await _afterInvite();
    return t;
  }

  Future<Ticket> inviteManager(int userId, {int? byUserId}) async {
    final t = await store.invite(
      [await store.managerBox(userId)],
      now: now(),
      routes: shared,
      byUserId: byUserId,
      fresh: true,
    );
    await _afterInvite();
    return t.single;
  }

  /// نوی بکس باید مخکې له دې ډک وي چې کور يې پرانیزي.
  Future<void> _afterInvite() async {
    await mailbox.mark('new');
    unawaited(sync());
  }

  /// د بلنې لینک؛ `null` = نه انټرنټ پوست‌بکس شته او نه Wi‑Fi.
  String? linkOf(Ticket t) {
    final base = shared.base;
    return base == null ? null : InviteLink(t.code, base: base).url;
  }
}
