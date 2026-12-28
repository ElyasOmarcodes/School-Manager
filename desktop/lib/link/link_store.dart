import 'dart:convert';
import 'dart:math' show Random;

import 'package:drift/drift.dart';
import 'package:school_link/school_link.dart';

import '../data/db/database.dart';
import '../data/repositories/actor.dart';

/// هغه پتې چې تلیفون پرې ښوونځی مومي.
class LinkRoutes {
  /// د انټرنټ پوست‌بکس؛ `null` = یوازې د ښوونځي Wi‑Fi.
  final Uri? relay;
  final List<Uri> lan;
  const LinkRoutes({this.relay, this.lan = const []});

  /// هغه پته چې په QR کې راځي: پوست‌بکس له هر ځایه پرانیستل کېږي.
  Uri? get base => relay ?? lan.firstOrNull;
}

sealed class ClaimResult {
  const ClaimResult();
}

class ClaimOk extends ClaimResult {
  /// تړلې بلنه — تلیفون يې د کوډ په کلي پرانیزي.
  final String data;
  final Device device;
  final bool isNew;
  const ClaimOk(this.data, this.device, {required this.isNew});
}

/// دا کوډ نشته.
class ClaimUnknown extends ClaimResult {
  const ClaimUnknown();
}

/// وخت يې تېر دی یا تر حده زیات کارول شوی.
class ClaimUsed extends ClaimResult {
  const ClaimUsed();
}

/// یوه بلنه د خپل خاوند سره.
class Ticket {
  final LinkInvite invite;
  final LinkBox box;
  const Ticket(this.invite, this.box);

  String get code => invite.code;
  String get pretty => InviteCode.pretty(invite.code);
  bool isOpen(DateTime now) =>
      invite.expiresAt.isAfter(now) && invite.uses < invite.maxUses;
}

/// **د اړیکې ذخیره** — بکسونه، بلنې، تلیفونونه، او د هر پاکټ نسخه.
class LinkStore {
  final AppDatabase db;

  /// یوازې د ازموینې لپاره — چې عکسونه هر ځل یو شان وي.
  final Random? random;
  LinkStore(this.db, {this.random});

  static const parentDays = 60, parentPhones = 5;
  static const managerDays = 2, managerPhones = 1;

  // ── ساده ارزښتونه ───────────────────────────────────────

  Future<String?> get(String key) async => (await (db.select(
    db.linkState,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<int> getInt(String key) async =>
      int.tryParse(await get(key) ?? '') ?? 0;

  Future<void> set(String key, Object? value) => value == null
      ? (db.delete(db.linkState)..where((s) => s.key.equals(key))).go()
      : db
            .into(db.linkState)
            .insertOnConflictUpdate(
              LinkStateCompanion.insert(key: key, value: '$value'),
            );

  /// `n` نوې نسخې؛ وروستۍ يې راګرځوي. تل مخکې ځي، حتی که د کمپیوټر ساعت
  /// بېرته شي — که نه، تلیفون به نوی پاکټ «زوړ» ګڼلی و.
  Future<int> nextV([int n = 1]) async {
    final row = await db.customWriteReturning(
      "INSERT INTO link_state(key, value) VALUES('v', ?1) "
      'ON CONFLICT(key) DO UPDATE SET value = '
      'MAX(CAST(value AS INTEGER) + ?2, CAST(?1 AS INTEGER)) '
      'RETURNING CAST(value AS INTEGER) AS v',
      variables: [
        Variable<int>(DateTime.now().millisecondsSinceEpoch + n - 1),
        Variable<int>(n),
      ],
    );
    return row.single.read<int>('v');
  }

  /// د ښوونځي پېژندګلو پر پوست‌بکس — یو ځل جوړېږي، له ډیټابیس سره ځي.
  Future<({String id, String secret})> identity() => db.transaction(() async {
    var id = await get('school');
    var secret = await get('secret');
    if (id == null || secret == null) {
      id = Secret.id();
      secret = Secret.id(32);
      await set('school', id);
      await set('secret', secret);
    }
    return (id: id, secret: secret);
  });

  // ── بکسونه ──────────────────────────────────────────────

  Future<LinkBox?> box(String id) => (db.select(
    db.linkBoxes,
  )..where((b) => b.id.equals(id))).getSingleOrNull();

  Future<List<LinkBox>> parentBoxes(List<int> guardianIds) =>
      _boxesFor('parent', guardianIds);
  Future<LinkBox> managerBox(int userId) async =>
      (await _boxesFor('manager', [userId])).single;

  Future<List<LinkBox>> _boxesFor(String role, List<int> ids) => db.transaction(
    () async {
      final parent = role == 'parent';
      final q = db.select(db.linkBoxes)
        ..where((b) => (parent ? b.guardianId : b.userId).isIn(ids));
      final have = {
        for (final b in await q.get()) (parent ? b.guardianId! : b.userId!): b,
      };
      for (final id in ids) {
        if (have.containsKey(id)) continue;
        have[id] = await db
            .into(db.linkBoxes)
            .insertReturning(
              LinkBoxesCompanion.insert(
                id: Secret.id(),
                key: base64.encode(Secret.bytes(32)),
                role: role,
                guardianId: Value(parent ? id : null),
                userId: Value(parent ? null : id),
              ),
            );
      }
      return [for (final id in ids) have[id]!];
    },
  );

  /// هغه بکسونه چې یو څوک يې لولي یا به يې ډېر ژر ولولي (خلاصه بلنه).
  Future<List<LinkBox>> liveBoxes(DateTime now) async => [
    for (final r
        in await db
            .customSelect(
              'SELECT b.* FROM link_boxes b WHERE '
              '(EXISTS (SELECT 1 FROM devices d WHERE d.box_id = b.id '
              'AND d.revoked_at IS NULL) OR EXISTS (SELECT 1 FROM link_invites i '
              'WHERE i.box_id = b.id AND i.expires_at > ? AND i.uses < i.max_uses)) '
              'AND (b.user_id IS NULL OR EXISTS (SELECT 1 FROM app_users u '
              'WHERE u.id = b.user_id AND u.is_active = 1))',
              variables: [Variable<DateTime>(now)],
            )
            .get())
      db.linkBoxes.map(r.data),
  ];

  // ── بلنې ────────────────────────────────────────────────

  /// هر بکس ته یوه خلاصه بلنه. هغه چې لا ښه وخت لري، هماغه پاتې کېږي —
  /// بیا چاپ شوې پاڼه مخکنۍ نه باطلوي؛ [fresh] نوې غواړي او زړې تړي.
  Future<List<Ticket>> invite(
    List<LinkBox> boxes, {
    required DateTime now,
    required LinkRoutes routes,
    int? byUserId,
    bool fresh = false,
  }) async {
    if (boxes.isEmpty) return const [];
    final have = <String, LinkInvite>{};
    for (final i
        in await (db.select(db.linkInvites)
              ..where((i) => i.boxId.isIn([for (final b in boxes) b.id]))
              ..where((i) => i.expiresAt.isBiggerThanValue(now))
              ..orderBy([(i) => OrderingTerm.asc(i.expiresAt)]))
            .get()) {
      if (i.uses < i.maxUses) have[i.boxId] = i;
    }
    if (fresh && have.isNotEmpty) {
      await closeInvites(have.keys.toList(), now: now);
      have.clear();
    }
    have.removeWhere(
      (id, i) =>
          boxes.firstWhere((b) => b.id == id).role == 'parent' &&
          i.expiresAt.difference(now).inDays < 7,
    );
    final need = [
      for (final b in boxes)
        if (!have.containsKey(b.id)) b,
    ];
    if (need.isNotEmpty) {
      final codes = [for (final _ in need) InviteCode.create(random)];
      final keys = need.length == 1
          ? [InviteKeys.of(codes.single)]
          : await InviteKeys.many(codes);
      final school = await _payloadBase();
      final names = await _people(need);
      final last = await nextV(need.length);
      await db.transaction(() async {
        for (final (i, b) in need.indexed) {
          final parent = b.role == 'parent';
          have[b.id] = await db
              .into(db.linkInvites)
              .insertReturning(
                LinkInvitesCompanion.insert(
                  id: keys[i].id,
                  boxId: b.id,
                  code: codes[i],
                  key: base64.encode(keys[i].key),
                  data: _sealInvite(keys[i], b, school, routes, names[b.id]),
                  v: last - need.length + 1 + i,
                  expiresAt: now.add(
                    Duration(days: parent ? parentDays : managerDays),
                  ),
                  maxUses: Value(parent ? parentPhones : managerPhones),
                  createdAt: Value(now),
                  createdByUserId: Value(byUserId),
                ),
              );
        }
      });
    }
    return [for (final b in boxes) Ticket(have[b.id]!, b)];
  }

  /// زړې بلنې نور کار نه کوي (پاڼه ورکه شوې، یا پردي ته رسېدلې).
  Future<void> closeInvites(
    List<String> boxIds, {
    required DateTime now,
  }) async {
    final open =
        await (db.select(db.linkInvites)
              ..where((i) => i.boxId.isIn(boxIds))
              ..where((i) => i.expiresAt.isBiggerThanValue(now)))
            .get();
    for (final i in open) {
      await (db.update(db.linkInvites)..where((x) => x.id.equals(i.id))).write(
        LinkInvitesCompanion(expiresAt: Value(now), v: Value(await nextV())),
      );
    }
  }

  /// د پوست‌بکس پته بدله شوه — خلاصې بلنې باید نوې پته ووايي.
  Future<void> resealInvites(LinkRoutes routes, {required DateTime now}) async {
    final open = await (db.select(
      db.linkInvites,
    )..where((i) => i.expiresAt.isBiggerThanValue(now))).get();
    if (open.isEmpty) return;
    final boxes = {
      for (final b in await db.select(db.linkBoxes).get()) b.id: b,
    };
    final school = await _payloadBase();
    final names = await _people(boxes.values.toList());
    var v = await nextV(open.length) - open.length;
    await db.batch((b) {
      for (final i in open) {
        final box = boxes[i.boxId];
        if (box == null) continue;
        final keys = InviteKeys(i.id, base64.decode(i.key));
        b.update(
          db.linkInvites,
          LinkInvitesCompanion(
            data: Value(_sealInvite(keys, box, school, routes, names[box.id])),
            v: Value(++v),
          ),
          where: (t) => t.id.equals(i.id),
        );
      }
    });
  }

  String _sealInvite(
    InviteKeys keys,
    LinkBox box,
    ({String id, String name}) school,
    LinkRoutes routes,
    String? person,
  ) => Seal.close(
    InvitePayload(
      school: school.id,
      schoolName: school.name,
      box: box.id,
      key: base64.decode(box.key),
      role: box.role,
      person: person ?? '',
      relay: routes.relay,
      lan: routes.lan,
    ).toJson(),
    keys.key,
    label: Seal.invite(keys.id),
  );

  Future<({String id, String name})> _payloadBase() async {
    final s = await db.select(db.schools).getSingleOrNull();
    return (id: (await identity()).id, name: s?.name ?? '');
  }

  Future<Map<String, String>> _people(List<LinkBox> boxes) async {
    final g = {
      for (final x in await (db.select(
        db.guardians,
      )..where((g) => g.id.isIn([for (final b in boxes) ?b.guardianId]))).get())
        x.id: x.fullName,
    };
    final u = {
      for (final x in await db.select(db.appUsers).get()) x.id: x.fullName,
    };
    return {
      for (final b in boxes)
        b.id: (b.guardianId != null ? g[b.guardianId] : u[b.userId]) ?? '',
    };
  }

  // ── تلیفونونه ───────────────────────────────────────────

  /// یو تلیفون بلنه منلې — یا همدلته په Wi‑Fi کې، یا د پوست‌بکس له لارې.
  ///
  /// هماغه تلیفون دوه ځله راتلی شي (ځواب په لار کې ورک شوی)؛ یو ځل
  /// ثبتېږي. [checked] = پوست‌بکس لا وخت او شمېر کتلی.
  Future<ClaimResult> claim({
    required String inviteId,
    required String tokenHash,
    String? sealedName,
    String platform = 'android',
    String? ip,
    required DateTime now,
    bool checked = false,
  }) => db.transaction(() async {
    final i = await (db.select(
      db.linkInvites,
    )..where((i) => i.id.equals(inviteId))).getSingleOrNull();
    final b = i == null ? null : await box(i.boxId);
    if (i == null || b == null) return const ClaimUnknown();
    final old = await byHash(tokenHash);
    if (old != null) {
      return old.inviteId == inviteId && old.revokedAt == null
          ? ClaimOk(i.data, old, isNew: false)
          : const ClaimUsed();
    }
    if (!checked && (!i.expiresAt.isAfter(now) || i.uses >= i.maxUses)) {
      return const ClaimUsed();
    }
    await (db.update(db.linkInvites)..where((x) => x.id.equals(i.id))).write(
      LinkInvitesCompanion(uses: Value(i.uses + 1)),
    );
    final name = sealedName == null
        ? null
        : Seal.open(
            sealedName,
            base64.decode(i.key),
            label: Seal.device(inviteId),
          );
    final device = await db
        .into(db.devices)
        .insertReturning(
          DevicesCompanion.insert(
            name: _short(name is String ? name : null) ?? platform,
            platform: Value(platform),
            role: b.role,
            userId: Value(b.userId),
            guardianId: Value(b.guardianId),
            tokenHash: tokenHash,
            pairedAt: Value(now),
            lastSeenAt: Value(now),
            lastIp: Value(ip),
            boxId: Value(b.id),
            inviteId: Value(inviteId),
            linkV: Value(await nextV()),
          ),
        );
    await logAudit(
      db,
      action: 'create',
      entity: 'devices',
      entityId: device.id,
      by: Actor(i.createdByUserId ?? 0, Actor.system.name),
      changes: {'role': b.role, 'name': device.name},
    );
    return ClaimOk(i.data, device, isNew: true);
  });

  static String? _short(String? s) {
    final t = s?.trim() ?? '';
    return t.isEmpty ? null : t.substring(0, t.length < 80 ? t.length : 80);
  }

  Future<Device?> byHash(String tokenHash) => (db.select(
    db.devices,
  )..where((d) => d.tokenHash.equals(tokenHash))).getSingleOrNull();

  /// د تلیفون هره غوښتنه یو لیکل نه دی — د لیدو وخت یوازې په هرو دوو
  /// دقیقو کې یو ځل ثبتېږي.
  Future<void> touch(Device d, {required DateTime at, String? ip}) async {
    final seen = d.lastSeenAt;
    if (seen != null && at.difference(seen).inSeconds < 120) return;
    await (db.update(db.devices)..where((x) => x.id.equals(d.id))).write(
      DevicesCompanion(
        lastSeenAt: Value(at),
        lastIp: ip == null ? const Value.absent() : Value(ip),
      ),
    );
  }

  Future<void> revoke(int deviceId, {required DateTime now, Actor? by}) async {
    await (db.update(db.devices)
          ..where((d) => d.id.equals(deviceId))
          ..where((d) => d.revokedAt.isNull()))
        .write(
          DevicesCompanion(revokedAt: Value(now), linkV: Value(await nextV())),
        );
    await logAudit(
      db,
      action: 'delete',
      entity: 'devices',
      entityId: deviceId,
      by: by ?? Actor.system,
    );
  }

  Future<List<Device>> devices() =>
      (db.select(db.devices)
            ..where((d) => d.revokedAt.isNull())
            ..orderBy([(d) => OrderingTerm.desc(d.pairedAt)]))
          .get();

  // ── د تلیفون د پوښتنې ځواب (په Wi‑Fi کې) ─────────────────

  static const _page = 400000;

  Future<BoxDelta> delta(
    String boxId, {
    required int since,
    List<String> waiting = const [],
  }) async {
    final rows =
        await (db.select(db.linkParts)
              ..where((p) => p.boxId.equals(boxId))
              ..where((p) => p.v.isBiggerThanValue(since))
              ..orderBy([(p) => OrderingTerm.asc(p.v)]))
            .get();
    var bytes = 0, n = 0;
    while (n < rows.length && (n == 0 || bytes < _page)) {
      bytes += rows[n++].data?.length ?? 0;
    }
    final replies = waiting.isEmpty
        ? const <LinkCommand>[]
        : await (db.select(db.linkCommands)
                ..where((c) => c.boxId.equals(boxId))
                ..where((c) => c.id.isIn(waiting)))
              .get();
    return BoxDelta(
      v: n == 0 ? since : rows[n - 1].v,
      parts: [
        for (final p in rows.take(n))
          if (p.data != null || since > 0) PartUpdate(p.part, p.v, p.data),
      ],
      replies: {for (final r in replies) r.id: r.reply},
      more: n < rows.length,
    );
  }

  static Uint8List keyOf(LinkBox b) => base64.decode(b.key);
}
