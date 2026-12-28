import 'package:drift/drift.dart';

import '../../core/utils/numerals.dart';
import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

/// ولې شمېر بدل شو.
Map<String, String> get moveReasons => {
  'purchase': tr('پېرودل شوی'),
  'donation': tr('مرسته راغلې'),
  'use': tr('وکارول شو'),
  'damage': tr('خراب / ورک شو'),
  'count': tr('د شمېرنې سمون'),
};

class ItemRow {
  final InventoryItem item;
  final int quantity;
  final DateTime? lastMove;
  const ItemRow({required this.item, required this.quantity, this.lastMove});
  bool get isLow => quantity <= item.minQuantity && item.minQuantity > 0;
}

/// **ګدام** — شمېر هېڅکله په لاس نه لیکل کېږي؛ له خوځښتونو راټولېږي،
/// نو «دا څه شول؟» تل ځواب لري.
class InventoryRepository {
  final AppDatabase db;
  InventoryRepository(this.db);

  Future<List<ItemRow>> items({String query = '', String? category}) async {
    final rows = await db
        .customSelect(
          '''
SELECT i.*, COALESCE((SELECT SUM(m.quantity) FROM inventory_moves m
    WHERE m.item_id = i.id), 0) AS qty,
  (SELECT MAX(m.date) FROM inventory_moves m WHERE m.item_id = i.id) AS last
FROM inventory_items i WHERE i.deleted_at IS NULL
  ${category == null ? '' : 'AND i.category = ?'}
  ${query.trim().isEmpty ? '' : "AND hit(i.name || ' ' || COALESCE(i.category,'') || ' ' || COALESCE(i.location,''), ?)"}
ORDER BY i.category, i.name
''',
          variables: [
            if (category != null) Variable<String>(category),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {db.inventoryItems, db.inventoryMoves},
        )
        .get();
    return [
      for (final r in rows)
        ItemRow(
          item: db.inventoryItems.map(r.data),
          quantity: r.read<int>('qty'),
          lastMove: sqlDate(r.data['last']),
        ),
    ];
  }

  Future<List<String>> categories() async => [
    for (final r
        in await db
            .customSelect(
              'SELECT DISTINCT category AS c FROM inventory_items '
              'WHERE deleted_at IS NULL AND category IS NOT NULL ORDER BY c',
              readsFrom: {db.inventoryItems},
            )
            .get())
      r.read<String>('c'),
  ];

  Future<int> save({
    int? id,
    required String name,
    String? category,
    String? unit,
    String? location,
    int minQuantity = 0,
    String? note,

    /// یوازې د نوي توکي لپاره — د پیل شمېر.
    int openingQuantity = 0,
    required Actor by,
  }) => db.transaction(() async {
    final row = InventoryItemsCompanion(
      name: Value(name.trim()),
      category: Value(_blank(category)),
      unit: Value(_blank(unit) ?? tr('دانه')),
      location: Value(_blank(location)),
      minQuantity: Value(minQuantity < 0 ? 0 : minQuantity),
      note: Value(_blank(note)),
    );
    if (id != null) {
      await (db.update(
        db.inventoryItems,
      )..where((i) => i.id.equals(id))).write(row);
      return id;
    }
    final newId = await db.into(db.inventoryItems).insert(row);
    if (openingQuantity > 0) {
      await db
          .into(db.inventoryMoves)
          .insert(
            InventoryMovesCompanion.insert(
              itemId: newId,
              quantity: openingQuantity,
              reason: 'count',
              date: dateOnly(appNow()),
              note: Value(tr('د پیل شمېر')),
              createdByUserId: Value(by.id == 0 ? null : by.id),
            ),
          );
    }
    await logAudit(
      db,
      action: 'create',
      entity: 'inventory_items',
      entityId: newId,
      by: by,
      changes: {'name': name},
    );
    return newId;
  });

  /// خوځښت. [quantity] تل مثبت راځي؛ نښه يې له دلیله ټاکل کېږي —
  /// مګر `count`، چې نوی **اصلي شمېر** دی.
  Future<String?> move({
    required int itemId,
    required int quantity,
    required String reason,
    required DateTime date,
    String? person,
    String? note,
    required Actor by,
  }) => db.transaction(() async {
    final now = await quantityOf(itemId);
    final int delta;
    if (reason == 'count') {
      if (quantity < 0) return tr('شمېر منفي نه شي کېدی.');
      delta = quantity - now;
      if (delta == 0) return null;
    } else {
      if (quantity <= 0) return tr('شمېر باید تر صفر زیات وي.');
      final out = reason == 'use' || reason == 'damage';
      if (out && quantity > now) {
        return tr('په ګدام کې یوازې {0} شته.', [Numerals.local('$now')]);
      }
      delta = out ? -quantity : quantity;
    }
    await db
        .into(db.inventoryMoves)
        .insert(
          InventoryMovesCompanion.insert(
            itemId: itemId,
            quantity: delta,
            reason: reason,
            date: dateOnly(date),
            person: Value(_blank(person)),
            note: Value(_blank(note)),
            createdByUserId: Value(by.id == 0 ? null : by.id),
          ),
        );
    return null;
  });

  Future<int> quantityOf(int itemId) async {
    final r = await db
        .customSelect(
          'SELECT COALESCE(SUM(quantity),0) AS q FROM inventory_moves '
          'WHERE item_id = ?',
          variables: [Variable<int>(itemId)],
          readsFrom: {db.inventoryMoves},
        )
        .getSingle();
    return r.read<int>('q');
  }

  Future<List<InventoryMove>> moves(int itemId, {int limit = 100}) =>
      (db.select(db.inventoryMoves)
            ..where((m) => m.itemId.equals(itemId))
            ..orderBy([
              (m) => OrderingTerm.desc(m.date),
              (m) => OrderingTerm.desc(m.id),
            ])
            ..limit(limit))
          .get();

  Future<void> remove(int id, {required Actor by}) async {
    await (db.update(db.inventoryItems)..where((i) => i.id.equals(id))).write(
      InventoryItemsCompanion(deletedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'inventory_items',
      entityId: id,
      by: by,
    );
  }

  static String? _blank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();
}
