import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

List<({String key, String label})> get eventKinds => [
  (key: 'meeting', label: tr('غونډه')),
  (key: 'ceremony', label: tr('مراسم')),
  (key: 'activity', label: tr('فعالیت')),
  (key: 'deadline', label: tr('وروستۍ نېټه')),
  (key: 'other', label: tr('بل')),
];

String eventKindLabel(String k) =>
    eventKinds.where((e) => e.key == k).firstOrNull?.label ?? k;

/// د ښوونځي پېښې — غونډې، مراسم، سیالۍ.
class EventRepository {
  final AppDatabase db;
  EventRepository(this.db);

  Future<List<CalendarEvent>> between(DateTime from, DateTime to) =>
      (db.select(db.calendarEvents)
            ..where((e) => e.deletedAt.isNull())
            ..where((e) => e.date.isBiggerOrEqualValue(dateOnly(from)))
            ..where((e) => e.date.isSmallerOrEqualValue(dateOnly(to)))
            ..orderBy([
              (e) => OrderingTerm.asc(e.date),
              (e) => OrderingTerm.asc(e.time),
            ]))
          .get();

  Future<List<CalendarEvent>> upcoming(DateTime today, {int limit = 5}) =>
      (db.select(db.calendarEvents)
            ..where((e) => e.deletedAt.isNull())
            ..where((e) => e.date.isBiggerOrEqualValue(dateOnly(today)))
            ..orderBy([(e) => OrderingTerm.asc(e.date)])
            ..limit(limit))
          .get();

  Future<int> save({
    int? id,
    required String title,
    required DateTime date,
    String kind = 'meeting',
    String? time,
    String? place,
    String? note,
    required Actor by,
  }) async {
    final row = CalendarEventsCompanion(
      title: Value(title.trim()),
      date: Value(dateOnly(date)),
      kind: Value(kind),
      time: Value(_blank(time)),
      place: Value(_blank(place)),
      note: Value(_blank(note)),
    );
    if (id != null) {
      await (db.update(
        db.calendarEvents,
      )..where((e) => e.id.equals(id))).write(row);
      return id;
    }
    final newId = await db
        .into(db.calendarEvents)
        .insert(
          row.copyWith(createdByUserId: Value(by.id == 0 ? null : by.id)),
        );
    await logAudit(
      db,
      action: 'create',
      entity: 'calendar_events',
      entityId: newId,
      by: by,
      changes: {'title': title},
    );
    return newId;
  }

  Future<void> remove(int id, {required Actor by}) async {
    await (db.update(db.calendarEvents)..where((e) => e.id.equals(id))).write(
      CalendarEventsCompanion(deletedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'calendar_events',
      entityId: id,
      by: by,
    );
  }

  static String? _blank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();
}
