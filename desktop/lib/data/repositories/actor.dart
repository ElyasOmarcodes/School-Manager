import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/database.dart';

/// **څوک يې کوي؟** — هر لیکل باید یو نوم ولري، چې د تفتیش تاریخچه
/// ووايي «چا، کله، څه».
class Actor {
  final int id;
  final String name;
  const Actor(this.id, this.name);

  /// د پروګرام خپل کار — ډیمو، ازموینې، پخپله کارونه.
  static const system = Actor(0, 'سیسټم');
}

/// د تفتیش یوه کرښه.
Future<void> logAudit(
  AppDatabase db, {
  required String action,
  required String entity,
  int? entityId,
  required Actor by,
  Map<String, Object?>? changes,
}) => db
    .into(db.auditLogs)
    .insert(
      AuditLogsCompanion.insert(
        action: action,
        entity: entity,
        entityId: Value(entityId),
        userId: Value(by.id == 0 ? null : by.id),
        userName: Value(by.name),
        changesJson: Value(changes == null ? null : jsonEncode(changes)),
      ),
    );

/// د SQL پایلې نېټه (د drift تلواله: د UTC ثانیې) → محلي نېټه.
DateTime? sqlDate(Object? raw) => raw == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch((raw as int) * 1000);

/// د لټون بڼه — د LIKE لپاره، د `%` او `_` له خطر پرته.
String likeOf(String q) =>
    '%${q.trim().replaceAll('%', '').replaceAll('_', '')}%';
