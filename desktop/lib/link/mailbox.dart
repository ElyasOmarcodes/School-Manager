import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:school_link/school_link.dart';

import '../data/db/database.dart';
import '../data/repositories/attendance_repository.dart' show dateOnly;
import 'link_store.dart';
import 'parcels.dart';

class BuildReport {
  /// څو پاکټونه په رښتیا بدل شول.
  final int changed;

  /// هغه بکسونه چې تلیفون يې باید راویښ شي: پیغام، حاضري، نمره، اجازه.
  final Set<String> wake;
  const BuildReport(this.changed, this.wake);
}

/// **د پاکټونو جوړوونکی.**
///
/// ډیټابیس پخپله لیکي چې څه بدل شول (`link_dirty`)؛ دلته یوازې هماغه برخې
/// بیا جوړېږي. که منځپانګه يې هماغه وي، نه تړل کېږي او نه لېږل کېږي.
class Mailbox {
  final LinkStore store;
  Mailbox(this.store);
  AppDatabase get db => store.db;

  static const _wakeParent = {'msg', 'att', 'res', 'leave'};
  static const _wakeManager = {'noti'};

  Future<BuildReport> build({
    required DateTime now,
    required LinkRoutes routes,
    bool full = false,
  }) async {
    // `~` = «همدا اوس يې جوړوو». که پروګرام په منځ کې بند شي، نښه پاتې
    // کېږي او بل ځل بیا جوړېږي؛ که په همدې شېبه کې بیا بدل شي، نوې نښه.
    final dirty = await db.transaction(() async {
      await db.customUpdate(
        "UPDATE OR REPLACE link_dirty SET kind = '~' || kind "
        "WHERE kind NOT LIKE '~%'",
        updates: const {},
      );
      return db.select(db.linkDirty).get();
    });
    final day = _dayKey(now);
    if (await store.get('full_day') != day) full = true;
    if (dirty.isEmpty && !full) return const BuildReport(0, {});

    final maker = ParcelMaker(db, now: now);
    final boxes = await store.liveBoxes(now);
    final plan = await _plan(boxes, dirty, full: full, maker: maker);
    final users = {for (final u in await db.select(db.appUsers).get()) u.id: u};

    var changed = 0;
    final wake = <String>{};
    for (final b in boxes) {
      final want = plan[b.id];
      if (want == null) continue;
      final parent = b.role == 'parent';
      final all = want.contains('*');
      final parts = !all
          ? want
          : parent
          ? {...await maker.parentParts(b.guardianId!), 'net'}
          : {...ParcelMaker.managerParts, 'net'};
      final made = <String, Object?>{};
      for (final part in parts) {
        made[part] = part == 'net'
            ? {
                'relay': routes.relay == null ? null : '${routes.relay}',
                'lan': [for (final u in routes.lan) '$u'],
              }
            : parent
            ? await maker.parentPart(b.guardianId!, part)
            : await maker.managerPart(users[b.userId!]!, part);
      }
      final done = await _put(b, made, only: all);
      changed += done.length;
      if (done.any(
        (p) =>
            (parent ? _wakeParent : _wakeManager).contains(p.split(':').first),
      )) {
        wake.add(b.id);
      }
      // د سکین کولو پر مهال پرده باید روانه پاتې شي.
      await Future<void>.delayed(Duration.zero);
    }

    if (full) {
      await _sweep(boxes);
      await store.set('full_day', day);
    }
    await db.customUpdate(
      "DELETE FROM link_dirty WHERE kind LIKE '~%'",
      updates: const {},
    );
    return BuildReport(changed, wake);
  }

  /// د ډیټابیس له بدلون پرته نښه: `net` (پتې بدلې شوې)، `new` (نوې بلنه).
  Future<void> mark(String kind) => db.customUpdate(
    'INSERT INTO link_dirty(kind, ref) SELECT ?1, 0 WHERE NOT EXISTS '
    '(SELECT 1 FROM link_dirty WHERE kind = ?1)',
    variables: [Variable<String>(kind)],
    updates: const {},
  );

  static String _dayKey(DateTime now) => '${dateOnly(now)}'.substring(0, 10);

  /// بکس ← برخې (`*` = ټولې).
  Future<Map<String, Set<String>>> _plan(
    List<LinkBox> boxes,
    List<LinkDirtyRow> dirty, {
    required bool full,
    required ParcelMaker maker,
  }) async {
    final out = <String, Set<String>>{};
    void add(String box, String part) => (out[box] ??= {}).add(part);
    if (full) {
      for (final b in boxes) {
        add(b.id, '*');
      }
      return out;
    }

    final byGuardian = <int, String>{};
    final managers = <String>[];
    for (final b in boxes) {
      b.guardianId == null
          ? managers.add(b.id)
          : byGuardian[b.guardianId!] = b.id;
    }
    void bosses(List<String> parts) {
      for (final m in managers) {
        (out[m] ??= {}).addAll(parts);
      }
    }

    // هغه بکسونه چې نوې بلنه يې اخیستې او لا تش دي.
    final filled = {
      for (final r
          in await db
              .customSelect(
                'SELECT DISTINCT box_id AS b FROM link_parts '
                'WHERE data IS NOT NULL',
              )
              .get())
        r.read<String>('b'),
    };
    for (final b in boxes) {
      if (!filled.contains(b.id)) add(b.id, '*');
    }

    final kinds = <String, Set<int>>{};
    for (final d in dirty) {
      final kind = d.kind.replaceFirst('~', '');
      (kinds[kind] ??= {}).add(d.ref);
    }
    if (kinds.containsKey('all')) {
      return _plan(boxes, const [], full: true, maker: maker);
    }

    // د یوه نمره بدله شوه → د ټول ټولګي مقامونه بدلېږي.
    final marks = kinds['res'];
    if (marks != null) {
      kinds['res'] = {...marks, ...await _classmates(marks)};
    }
    final students = {
      for (final k in ['att', 'res', 'fee', 'leave', 'hifz', 'child'])
        ...?kinds[k],
    };
    final parents = await _guardiansOf(students, byGuardian);
    for (final k in ['att', 'res', 'fee', 'leave', 'hifz', 'child']) {
      for (final s in kinds[k] ?? const <int>{}) {
        for (final box in parents[s] ?? const <String>[]) {
          add(box, switch (k) {
            'leave' => 'leave',
            'child' => '*',
            _ => '$k:$s',
          });
        }
      }
    }
    for (final g in kinds['msg'] ?? const <int>{}) {
      if (byGuardian[g] case final box?) add(box, 'msg');
    }
    for (final g in kinds['guard'] ?? const <int>{}) {
      if (byGuardian[g] case final box?) add(box, '*');
    }
    for (final (k, part) in [
      ('all-res', 'res'),
      ('all-tt', 'tt'),
      ('all-cal', 'cal'),
    ]) {
      if (!kinds.containsKey(k)) continue;
      if (part == 'cal') {
        for (final b in boxes) {
          add(b.id, 'cal');
        }
        continue;
      }
      for (final e in byGuardian.entries) {
        for (final id in await maker.childrenOf(e.key)) {
          add(e.value, '$part:$id');
        }
      }
    }

    if (kinds.containsKey('net')) {
      for (final b in boxes) {
        add(b.id, 'net');
      }
    }

    if (managers.isNotEmpty) {
      if (kinds.containsKey('att')) bosses(['day', 'abs', 'trend']);
      if (kinds.containsKey('leave')) bosses(['leave']);
      if (kinds.containsKey('fee')) bosses(['cash']);
      if (kinds.containsKey('msg')) bosses(['sent', 'abs']);
      if (kinds.containsKey('all-cal')) bosses(['day']);
      if (kinds.containsKey('guard')) bosses(['dir', 'abs']);
      if (kinds.containsKey('child')) bosses(['dir', 'day']);
      if (kinds.containsKey('boss')) bosses(['head', 'noti', 'cash', 'day']);
    }
    return out;
  }

  Future<Set<int>> _classmates(Set<int> students) async => {
    for (final r
        in await db
            .customSelect(
              'SELECT DISTINCT e2.student_id AS id FROM enrollments e '
              'JOIN enrollments e2 ON e2.section_id = e.section_id '
              'WHERE e.student_id IN (${students.join(',')})',
            )
            .get())
      r.read<int>('id'),
  };

  Future<Map<int, List<String>>> _guardiansOf(
    Set<int> students,
    Map<int, String> boxes,
  ) async {
    if (students.isEmpty || boxes.isEmpty) return const {};
    final out = <int, List<String>>{};
    for (final r
        in await db
            .customSelect(
              'SELECT student_id AS s, guardian_id AS g FROM student_guardians '
              'WHERE student_id IN (${students.join(',')})',
            )
            .get()) {
      final box = boxes[r.read<int>('g')];
      if (box != null) (out[r.read<int>('s')] ??= []).add(box);
    }
    return out;
  }

  /// بدلې شوې برخې تړي او لیکي؛ د هغو نومونه راګرځوي چې مخکې هم وې.
  Future<List<String>> _put(
    LinkBox box,
    Map<String, Object?> made, {
    required bool only,
  }) async {
    final old = {
      for (final p
          in await (db.selectOnly(db.linkParts)
                ..addColumns([db.linkParts.part, db.linkParts.hash])
                ..where(db.linkParts.boxId.equals(box.id)))
              .get())
        p.read(db.linkParts.part)!: p.read(db.linkParts.hash)!,
    };
    // هغه ماشوم چې نور د دې کور نه دی.
    if (only) {
      for (final p in old.keys) {
        if (!made.containsKey(p)) made[p] = null;
      }
    }
    final next = <String, ({String hash, Object? json})>{};
    made.forEach((part, json) {
      final hash = json == null
          ? _gone
          : sha256.convert(utf8.encode(jsonEncode(json))).toString();
      if (json == null && !old.containsKey(part)) return;
      if (old[part] != hash) next[part] = (hash: hash, json: json);
    });
    if (next.isEmpty) return const [];

    final key = LinkStore.keyOf(box);
    var v = await store.nextV(next.length) - next.length;
    await db.batch((b) {
      for (final MapEntry(key: part, value: x) in next.entries) {
        v++;
        b.insert(
          db.linkParts,
          LinkPartsCompanion.insert(
            boxId: box.id,
            part: part,
            v: v,
            hash: x.hash,
            data: Value(
              x.json == null
                  ? null
                  : Seal.close(x.json, key, label: Seal.part(box.id, part, v)),
            ),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
    return [
      for (final p in next.keys)
        if ((old[p] ?? '').isNotEmpty) p,
    ];
  }

  static const _gone = '-';

  /// هغه بکسونه چې نور يې څوک نه لولي — پاکټونه يې له هر ځایه ړنګېږي.
  Future<void> _sweep(List<LinkBox> live) async {
    final ids = {for (final b in live) b.id};
    final dead = [
      for (final r
          in await db
              .customSelect(
                'SELECT box_id AS b, part AS p FROM link_parts '
                'WHERE data IS NOT NULL',
              )
              .get())
        if (!ids.contains(r.read<String>('b')))
          (r.read<String>('b'), r.read<String>('p')),
    ];
    if (dead.isEmpty) return;
    var v = await store.nextV(dead.length) - dead.length;
    await db.batch((b) {
      for (final (box, part) in dead) {
        b.update(
          db.linkParts,
          LinkPartsCompanion(
            v: Value(++v),
            hash: const Value(_gone),
            data: const Value(null),
          ),
          where: (t) => t.boxId.equals(box) & t.part.equals(part),
        );
      }
    });
  }

  /// ډیټابیس له بیک‌اپه راغی یا بل ځای ته ولاړ: هر پاکټ بیا تړو، تر [after]
  /// لوړې نسخې سره، چې هر تلیفون يې واخلي.
  Future<void> restamp({int after = 0}) => db.transaction(() async {
    final last = await store.getInt('v');
    if (after > last) await store.set('v', after);
    await db.customUpdate("UPDATE link_parts SET hash = ''", updates: const {});
    for (final (table, column) in [
      ('link_invites', 'v'),
      ('devices', 'link_v'),
    ]) {
      final n =
          (await db
                  .customSelect('SELECT COUNT(*) AS n FROM $table')
                  .getSingle())
              .read<int>('n');
      if (n == 0) continue;
      final top = await store.nextV(n);
      await db.customUpdate(
        'UPDATE $table SET $column = ? - (SELECT COUNT(*) FROM $table x '
        'WHERE x.rowid > $table.rowid)',
        variables: [Variable<int>(top)],
        updates: const {},
      );
    }
    await store.set('full_day', null);
  });
}
