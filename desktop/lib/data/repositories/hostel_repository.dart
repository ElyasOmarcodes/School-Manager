import 'package:drift/drift.dart';

import '../../core/utils/numerals.dart';
import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

class Occupant {
  final int stayId;
  final int studentId;
  final String name;
  final String? className;
  final String? photoPath;
  final int? bedNo;
  final DateTime since;
  const Occupant({
    required this.stayId,
    required this.studentId,
    required this.name,
    required this.since,
    this.className,
    this.photoPath,
    this.bedNo,
  });
}

class RoomRow {
  final HostelRoom room;
  final String? supervisor;
  final List<Occupant> occupants;
  const RoomRow({required this.room, required this.occupants, this.supervisor});
  int get free => room.capacity - occupants.length;
  bool get isFull => free <= 0;

  /// د خالي بستر لومړی نمبر.
  int get nextBed {
    final used = {for (final o in occupants) ?o.bedNo};
    for (var i = 1; i <= room.capacity; i++) {
      if (!used.contains(i)) return i;
    }
    return room.capacity + 1;
  }
}

/// **لیلیه** — خونې، بسترونه، او څوک چېرته ویده کېږي.
class HostelRepository {
  final AppDatabase db;
  HostelRepository(this.db);

  Future<List<RoomRow>> rooms() async {
    final rooms = await db
        .customSelect(
          '''
SELECT r.*, t.full_name AS sup FROM hostel_rooms r
LEFT JOIN teachers t ON t.id = r.supervisor_teacher_id
WHERE r.deleted_at IS NULL ORDER BY r.building, r.name
''',
          readsFrom: {db.hostelRooms, db.teachers},
        )
        .get();
    final people = await db
        .customSelect(
          '''
SELECT h.id AS hid, h.room_id AS rid, h.bed_no AS bed, h.from_date AS since,
       s.id AS sid, s.first_name || COALESCE(' ' || s.last_name,'') AS name,
       s.photo_path AS photo,
       (SELECT $sectionLabelSql FROM enrollments e
          JOIN sections sec ON sec.id = e.section_id
          JOIN grades g ON g.id = sec.grade_id
          WHERE e.student_id = s.id AND e.is_active = 1 LIMIT 1) AS label
FROM hostel_stays h JOIN students s ON s.id = h.student_id
WHERE h.to_date IS NULL ORDER BY h.bed_no
''',
          readsFrom: {
            db.hostelStays,
            db.students,
            db.enrollments,
            db.sections,
            db.grades,
          },
        )
        .get();
    final byRoom = <int, List<Occupant>>{};
    for (final p in people) {
      byRoom
          .putIfAbsent(p.read<int>('rid'), () => [])
          .add(
            Occupant(
              stayId: p.read<int>('hid'),
              studentId: p.read<int>('sid'),
              name: p.read<String>('name'),
              className: p.data['label'] as String?,
              photoPath: p.data['photo'] as String?,
              bedNo: p.data['bed'] as int?,
              since: sqlDate(p.data['since'])!,
            ),
          );
    }
    return [
      for (final r in rooms)
        RoomRow(
          room: db.hostelRooms.map(r.data),
          supervisor: r.data['sup'] as String?,
          occupants: byRoom[r.read<int>('id')] ?? const [],
        ),
    ];
  }

  Future<int> saveRoom({
    int? id,
    required String name,
    String? building,
    int capacity = 8,
    int? supervisorTeacherId,
    String? note,
    required Actor by,
  }) async {
    final row = HostelRoomsCompanion(
      name: Value(name.trim()),
      building: Value(_blank(building)),
      capacity: Value(capacity < 1 ? 1 : capacity),
      supervisorTeacherId: Value(supervisorTeacherId),
      note: Value(_blank(note)),
    );
    if (id != null) {
      await (db.update(
        db.hostelRooms,
      )..where((r) => r.id.equals(id))).write(row);
      return id;
    }
    final newId = await db.into(db.hostelRooms).insert(row);
    await logAudit(
      db,
      action: 'create',
      entity: 'hostel_rooms',
      entityId: newId,
      by: by,
      changes: {'name': name},
    );
    return newId;
  }

  Future<String?> removeRoom(int id, {required Actor by}) async {
    final n = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM hostel_stays '
          'WHERE room_id = ? AND to_date IS NULL',
          variables: [Variable<int>(id)],
          readsFrom: {db.hostelStays},
        )
        .getSingle();
    final c = n.read<int>('c');
    if (c > 0) {
      return tr('په دې خونه کې {0} شاګردان دي — لومړی يې بلې ته ولېږدوئ.', [
        Numerals.local('$c'),
      ]);
    }
    await (db.update(db.hostelRooms)..where((r) => r.id.equals(id))).write(
      HostelRoomsCompanion(deletedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'hostel_rooms',
      entityId: id,
      by: by,
    );
    return null;
  }

  /// شاګرد خونې ته — که لا بله لري، زړه تړل کېږي (لېږد).
  ///
  /// **همغږي:** هغه پخپله «لیلیه» کېږي، نو د شپې د حاضرۍ ناسته يې هم
  /// پېژني. تېروتنه = یوه جمله.
  Future<String?> assign({
    required int studentId,
    required int roomId,
    int? bedNo,
    DateTime? from,
    required Actor by,
  }) => db.transaction(() async {
    final room = (await rooms()).where((r) => r.room.id == roomId).firstOrNull;
    if (room == null) return tr('خونه نشته.');
    final already = room.occupants.any((o) => o.studentId == studentId);
    if (!already && room.isFull) return tr('دا خونه ډکه ده.');
    if (bedNo != null &&
        room.occupants.any(
          (o) => o.bedNo == bedNo && o.studentId != studentId,
        )) {
      return tr('دا بستر نیول شوی دی.');
    }
    final day = dateOnly(from ?? appNow());
    await (db.update(db.hostelStays)
          ..where((h) => h.studentId.equals(studentId))
          ..where((h) => h.toDate.isNull()))
        .write(HostelStaysCompanion(toDate: Value(day)));
    await db
        .into(db.hostelStays)
        .insert(
          HostelStaysCompanion.insert(
            studentId: studentId,
            roomId: roomId,
            bedNo: Value(bedNo ?? room.nextBed),
            fromDate: day,
          ),
        );
    await (db.update(db.students)..where((s) => s.id.equals(studentId))).write(
      const StudentsCompanion(residency: Value('boarding')),
    );
    await logAudit(
      db,
      action: 'create',
      entity: 'hostel_stays',
      entityId: studentId,
      by: by,
      changes: {'room': room.room.name},
    );
    return null;
  });

  /// له لیلیې وتل — شاګرد بېرته «نهاري» کېږي.
  Future<void> vacate(int studentId, {DateTime? at, required Actor by}) =>
      db.transaction(() async {
        await (db.update(db.hostelStays)
              ..where((h) => h.studentId.equals(studentId))
              ..where((h) => h.toDate.isNull()))
            .write(
              HostelStaysCompanion(toDate: Value(dateOnly(at ?? appNow()))),
            );
        await (db.update(db.students)..where((s) => s.id.equals(studentId)))
            .write(const StudentsCompanion(residency: Value('day')));
        await logAudit(
          db,
          action: 'update',
          entity: 'hostel_stays',
          entityId: studentId,
          by: by,
          changes: {'vacated': true},
        );
      });

  /// هغه لیلیه شاګردان چې لا خونه نه لري.
  Future<List<({int id, String name, String? className})>> unplaced() async {
    final rows = await db
        .customSelect(
          '''
SELECT s.id, s.first_name || COALESCE(' ' || s.last_name,'') AS name,
  (SELECT $sectionLabelSql FROM enrollments e
     JOIN sections sec ON sec.id = e.section_id
     JOIN grades g ON g.id = sec.grade_id
     WHERE e.student_id = s.id AND e.is_active = 1 LIMIT 1) AS label
FROM students s
WHERE s.deleted_at IS NULL AND s.status = 'active' AND s.residency = 'boarding'
  AND NOT EXISTS (SELECT 1 FROM hostel_stays h
                  WHERE h.student_id = s.id AND h.to_date IS NULL)
ORDER BY s.first_name
''',
          readsFrom: {db.students, db.hostelStays, db.enrollments},
        )
        .get();
    return [
      for (final r in rows)
        (
          id: r.read<int>('id'),
          name: r.read<String>('name'),
          className: r.data['label'] as String?,
        ),
    ];
  }

  Future<List<({String room, int? bed, DateTime from, DateTime? to})>> history(
    int studentId,
  ) async {
    final rows = await db
        .customSelect(
          'SELECT r.name AS room, h.bed_no AS bed, h.from_date AS f, '
          'h.to_date AS t FROM hostel_stays h '
          'JOIN hostel_rooms r ON r.id = h.room_id '
          'WHERE h.student_id = ? ORDER BY h.from_date DESC, h.id DESC',
          variables: [Variable<int>(studentId)],
          readsFrom: {db.hostelStays, db.hostelRooms},
        )
        .get();
    return [
      for (final r in rows)
        (
          room: r.read<String>('room'),
          bed: r.data['bed'] as int?,
          from: sqlDate(r.data['f'])!,
          to: sqlDate(r.data['t']),
        ),
    ];
  }

  static String? _blank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();
}
