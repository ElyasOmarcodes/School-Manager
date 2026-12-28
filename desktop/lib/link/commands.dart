import 'package:drift/drift.dart';
import 'package:school_link/school_link.dart';

import '../data/db/database.dart';
import '../data/repositories/actor.dart';
import '../data/repositories/attendance_repository.dart' show dateOnly;
import '../data/repositories/leave_repository.dart';
import '../data/repositories/message_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../data/repositories/user_repository.dart';
import 'link_store.dart';

/// **له تلیفونه راغلې غوښتنې.**
///
/// ځواب هېڅکله جمله نه ده — یوازې یو نوم (`why`)، چې تلیفون يې په خپله
/// ژبه وایي. هره غوښتنه یو ځل اجرا کېږي، که څه هم څو ځله راورسېږي.
class CommandDesk {
  final LinkStore store;
  final DateTime Function() now;
  CommandDesk(this.store, {required this.now});
  AppDatabase get db => store.db;

  /// که ښوونځی د SMS دروازه ولري، پیغامونه هغه ته هم ځي.
  late final MessageRepository messages = MessageRepository(db);

  /// تړلی ځواب راګرځوي؛ `null` = بکس یا کلي سره نه لګي.
  Future<String?> handle({
    required String boxId,
    required String id,
    required String data,
    Device? device,
    bool told = false,
  }) async {
    final done = await (db.select(
      db.linkCommands,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (done != null) {
      // پوست‌بکس بیا وپوښتل — ځواب يې نه و رسېدلی.
      if (!told && done.told) {
        await (db.update(db.linkCommands)..where((c) => c.id.equals(id))).write(
          const LinkCommandsCompanion(told: Value(false)),
        );
      }
      return done.reply;
    }
    final box = await store.box(boxId);
    if (box == null) return null;
    final key = LinkStore.keyOf(box);
    final body = Seal.openMap(data, key, label: Seal.command(boxId, id));
    if (body == null) return null;
    final kind = '${body['k']}';

    Map<String, Object?> reply;
    try {
      reply = await db.transaction(
        () => device?.revokedAt != null
            ? Future.value(_no('revoked'))
            : box.role == 'manager'
            ? _manager(box, kind, body)
            : _parent(box, kind, body),
      );
    } on Object {
      // یوه ناسمه غوښتنه دې د نورو تلیفونونو لار ونه تړي.
      reply = _no('failed');
    }
    final sealed = Seal.close(reply, key, label: Seal.reply(boxId, id));
    await db
        .into(db.linkCommands)
        .insert(
          LinkCommandsCompanion.insert(
            id: id,
            boxId: boxId,
            deviceId: Value(device?.id),
            kind: kind,
            reply: sealed,
            told: Value(told),
            at: Value(now()),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    return sealed;
  }

  static Map<String, Object?> _ok([Map<String, Object?> more = const {}]) => {
    'ok': true,
    ...more,
  };
  static Map<String, Object?> _no(String why) => {'ok': false, 'why': why};

  static List<int> _ints(Object? v) => [
    for (final x in v is List ? v : const [])
      if (x is num) x.toInt(),
  ];
  static DateTime? _date(Object? v) {
    final t = v is String ? DateTime.tryParse(v) : null;
    return t == null ? null : dateOnly(t);
  }

  static String? _text(Object? v, int max) {
    final t = v is String ? v.trim() : '';
    return t.isEmpty ? null : t.substring(0, t.length < max ? t.length : max);
  }

  // ── والدین ──────────────────────────────────────────────

  Future<Map<String, Object?>> _parent(
    LinkBox box,
    String kind,
    Map<String, dynamic> b,
  ) async {
    final guardian = box.guardianId!;
    final today = dateOnly(now());
    switch (kind) {
      case 'leave.new':
        final child = (b['child'] as num?)?.toInt() ?? 0;
        if (!await _owns(guardian, child)) return _no('child');
        final from = _date(b['from']);
        final to = _date(b['to']) ?? from;
        if (from == null ||
            to == null ||
            to.isBefore(from) ||
            from.isBefore(today.subtract(const Duration(days: 14))) ||
            to.difference(from).inDays > 60) {
          return _no('dates');
        }
        final id = await LeaveRepository(db).request(
          studentId: child,
          reasonType:
              const {'sick', 'family', 'travel', 'official'}.contains(b['type'])
              ? b['type'] as String
              : 'other',
          reasonText: _text(b['text'], 500),
          fromDate: from,
          toDate: to,
          requestedVia: 'parent_app',
        );
        final s = await (db.select(
          db.students,
        )..where((s) => s.id.equals(child))).getSingle();
        await NotificationRepository(db).leaveRequested(
          leaveId: id,
          studentName: [
            s.firstName,
            s.lastName,
          ].whereType<String>().join(' ').trim(),
          fromDate: from,
          toDate: to,
        );
        return _ok({'id': id});

      case 'leave.cancel':
        final id = (b['id'] as num?)?.toInt() ?? 0;
        final row = await (db.select(
          db.leaveRequests,
        )..where((l) => l.id.equals(id))).getSingleOrNull();
        if (row == null || !await _owns(guardian, row.studentId)) {
          return _no('gone');
        }
        if (row.status != 'pending' || row.requestedVia != 'parent_app') {
          return _no('decided');
        }
        await (db.delete(db.leaveRequests)..where((l) => l.id.equals(id))).go();
        await (db.delete(
          db.appNotifications,
        )..where((n) => n.dedupeKey.equals('leave_request:$id'))).go();
        await logAudit(
          db,
          action: 'delete',
          entity: 'leave_requests',
          entityId: id,
          by: Actor.system,
          changes: {'via': 'parent_app'},
        );
        return _ok();

      case 'msg.read':
        final mine =
            await (db.selectOnly(db.messages)
                  ..addColumns([db.messages.id])
                  ..where(db.messages.guardianId.equals(guardian))
                  ..where(db.messages.id.isIn(_ints(b['ids']))))
                .get();
        return _ok({
          'n': await messages.markRead([
            for (final r in mine) r.read(db.messages.id)!,
          ]),
        });
    }
    return _no('unknown');
  }

  Future<bool> _owns(int guardian, int student) async =>
      await (db.select(db.studentGuardians)
            ..where((x) => x.guardianId.equals(guardian))
            ..where((x) => x.studentId.equals(student))
            ..limit(1))
          .getSingleOrNull() !=
      null;

  // ── مدیر ────────────────────────────────────────────────

  Future<Map<String, Object?>> _manager(
    LinkBox box,
    String kind,
    Map<String, dynamic> b,
  ) async {
    final user = await (db.select(
      db.appUsers,
    )..where((u) => u.id.equals(box.userId!))).getSingleOrNull();
    if (user == null || !user.isActive) return _no('revoked');
    final may = Permissions.of(user);
    final school = (await db.select(db.schools).getSingleOrNull())?.name;

    switch (kind) {
      case 'absent.notify':
        if (!may.can('messages', Perm.create)) return _no('permission');
        final date = _date(b['on']) ?? dateOnly(now());
        final r = await messages.notifyAbsentees(
          date: date,
          studentIds: await _absent(date, _ints(b['ids'])),
          byUserId: user.id,
          schoolName: school,
          now: now(),
        );
        await NotificationRepository(
          db,
        ).syncAbsenceDigest(date: date, schoolName: school, now: now());
        return _ok({'sent': r.sent, 'failed': r.failed});

      case 'leave.decide':
        if (!may.can('leave', Perm.edit)) return _no('permission');
        final id = (b['id'] as num?)?.toInt() ?? 0;
        final row = await (db.select(
          db.leaveRequests,
        )..where((l) => l.id.equals(id))).getSingleOrNull();
        if (row == null) return _no('gone');
        // بل چا لا وړاندې پرېکړه کړې — هغه مه اړوه.
        if (row.status != 'pending') return _no('decided');
        await LeaveRepository(db).decide(
          leaveId: id,
          approve: b['yes'] == true,
          note: _text(b['note'], 300),
          byUserId: user.id,
          byUserName: user.fullName,
        );
        await (db.update(
          db.appNotifications,
        )..where((n) => n.dedupeKey.equals('leave_request:$id'))).write(
          AppNotificationsCompanion(
            readAt: Value(now()),
            actedAt: Value(now()),
          ),
        );
        return _ok();

      case 'noti.read':
        final repo = NotificationRepository(db);
        for (final id in _ints(b['ids']).take(200)) {
          await repo.markRead(id);
        }
        return _ok();

      case 'msg.send':
        if (!may.can('messages', Perm.create)) return _no('permission');
        final text = _text(b['body'], 1000);
        if (text == null) return _no('empty');
        final r = await messages.announce(
          body: text,
          sectionId: (b['section'] as num?)?.toInt(),
          studentIds: b['ids'] is List ? _ints(b['ids']) : null,
          byUserId: user.id,
          now: now(),
        );
        if (r.queued == 0) return _no('nobody');
        return _ok({'sent': r.sent, 'failed': r.failed});
    }
    return _no('unknown');
  }

  /// د هغې ورځې غیرحاضران چې لا نه دي خبر شوي — یا یوازې ټاکل شوي.
  Future<List<int>> _absent(DateTime date, List<int> only) async => [
    for (final r
        in await db
            .customSelect(
              'SELECT student_id AS s FROM attendances WHERE date = ? '
              "AND $officialDay AND status = 'absent' AND parent_notified = 0",
              variables: [Variable<DateTime>(date)],
            )
            .get())
      if (only.isEmpty || only.contains(r.read<int>('s'))) r.read<int>('s'),
  ];
}
