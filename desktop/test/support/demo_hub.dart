import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:school_link/school_link.dart';
import 'package:school_manager/core/utils/clock.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/link/link_hub.dart';
import 'package:school_manager/link/link_store.dart';
import 'package:school_manager/link/relay_sync.dart';
import 'package:school_manager/server/local_server.dart';

/// د اړیکې هغه حالت چې پاڼه يې ښیي — بې له ریښتینې شبکې (د ویجیټ
/// ازموینه کې ساکټ نه ځواب کوي). بلنې، کوډونه او تلیفونونه ریښتیني دي.
class DemoHub extends LinkHub {
  bool on;
  final bool relay;
  final RelayFailure? failure;

  DemoHub(AppDatabase db, {this.on = true, this.relay = true, this.failure})
    : super(
        db: db,
        instance: '0' * 32,
        now: appNow,
        discovery: false,
        random: Random(7),
        lanLookup: (_) async => const [],
      ) {
    lastSync = failure == null && relay
        ? appNow().subtract(const Duration(minutes: 3))
        : null;
    relayError = failure;
  }

  @override
  bool get isOn => on;
  @override
  LinkRoutes get routes => LinkRoutes(
    relay: relay ? Uri.parse('https://post.maktab.example') : null,
    lan: on ? [Uri.parse('http://192.168.1.20:8787')] : const [],
  );
  @override
  LocalServer get server => _fake;
  late final _fake = _Server(this);

  @override
  Future<void> start({bool restored = false}) async {
    on = true;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    on = false;
    notifyListeners();
  }

  @override
  Future<void> sync({bool takeover = false}) async {}
}

class _Server extends LocalServer {
  final DemoHub hub;
  _Server(this.hub)
    : super(store: hub.store, desk: hub.desk, refresh: _none, now: appNow);
  static Future<void> _none() async {}

  @override
  bool get isRunning => hub.on;
  @override
  int? get port => hub.on ? LocalServer.defaultPort : null;
}

/// یو کور چې لا دمخه نښلول شوی.
Future<void> seedPhone(
  AppDatabase db, {
  int? guardianId,
  int? userId,
  required String name,
  required DateTime at,
  DateTime? seen,
}) async {
  final store = LinkStore(db);
  final box = guardianId == null
      ? await store.managerBox(userId!)
      : (await store.parentBoxes([guardianId])).single;
  await db
      .into(db.devices)
      .insert(
        DevicesCompanion.insert(
          name: name,
          role: box.role,
          guardianId: Value(guardianId),
          userId: Value(userId),
          tokenHash: Secret.hash('demo ${box.id} $name'),
          boxId: Value(box.id),
          pairedAt: Value(at),
          lastSeenAt: Value(seen),
        ),
      );
}
