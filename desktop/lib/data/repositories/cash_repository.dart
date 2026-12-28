import 'package:drift/drift.dart';

import '../../core/utils/numerals.dart';
import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

/// د صندوق یوه کرښه — که لاسي وي، که له فیس یا معاش څخه راغلې.
class LedgerRow {
  /// `entry` | `fee` | `payroll`
  final String source;
  final int sourceId;
  final bool isIn;
  final int amount;
  final DateTime date;
  final String category;
  final int? categoryId;
  final String? party;
  final String? note;
  final String? voucherNo;
  final String? fund;
  final String method;

  const LedgerRow({
    required this.source,
    required this.sourceId,
    required this.isIn,
    required this.amount,
    required this.date,
    required this.category,
    required this.method,
    this.categoryId,
    this.party,
    this.note,
    this.voucherNo,
    this.fund,
  });

  /// یوازې لاسي کرښې سمېږي — فیس په خپله پاڼه کې سمېږي.
  bool get editable => source == 'entry';
}

class CashSummary {
  final int income;
  final int expense;
  final Map<String, int> incomeBy;
  final Map<String, int> expenseBy;

  const CashSummary({
    this.income = 0,
    this.expense = 0,
    this.incomeBy = const {},
    this.expenseBy = const {},
  });

  int get net => income - expense;
}

Map<String, String> get fundLabels => {
  'general': tr('عامه مرسته'),
  'zakat': tr('زکات'),
  'sadaqa': tr('صدقه'),
};

Map<String, String> get payMethods => {
  'cash': tr('نغدې'),
  'bank': tr('بانک'),
  'mobile': tr('مبایل پیسې'),
};

/// **صندوق — د ادارې ټولې پیسې په یوه کتاب کې.**
///
/// **یوازینۍ قاعده: هره پیسه یو ځل لیکل کېږي.** فیس په `fee_payments`
/// کې دی، معاش په `payroll_items` کې، او پاتې هرڅه (مرستې، برېښنا،
/// کرایه) په `cash_entries` کې. دا ذخیره درې واړه د لوستلو پر مهال
/// یو ځای کوي — نو «په صندوق کې څو دي؟» یو ریښتینی ځواب لري.
class CashRepository {
  final AppDatabase db;
  CashRepository(this.db);

  static List<(String, String)> get seed => [
    (tr('مرسته / خیرات'), 'in'),
    (tr('د دولت بودجه'), 'in'),
    (tr('د کتابونو پلور'), 'in'),
    (tr('نور عواید'), 'in'),
    (tr('د ودانۍ کرایه'), 'out'),
    (tr('برېښنا او اوبه'), 'out'),
    (tr('خواړه'), 'out'),
    (tr('قرطاسیه'), 'out'),
    (tr('ترمیم'), 'out'),
    (tr('ترانسپورټ'), 'out'),
    (tr('د لمونځ‌ځای لګښت'), 'out'),
    (tr('نور لګښتونه'), 'out'),
  ];

  /// د لومړي ځل لپاره تیار ډولونه.
  Future<void> seedCategories() async {
    if ((await db.select(db.cashCategories).get()).isNotEmpty) return;
    var i = 0;
    for (final (name, dir) in seed) {
      await db
          .into(db.cashCategories)
          .insert(
            CashCategoriesCompanion.insert(
              name: name,
              direction: dir,
              sortOrder: Value(i++),
            ),
          );
    }
  }

  Future<List<CashCategory>> categories({
    String? direction,
    bool activeOnly = true,
  }) {
    final q = db.select(db.cashCategories)
      ..orderBy([
        (c) => OrderingTerm.asc(c.sortOrder),
        (c) => OrderingTerm.asc(c.id),
      ]);
    if (direction != null) q.where((c) => c.direction.equals(direction));
    if (activeOnly) q.where((c) => c.isActive.equals(true));
    return q.get();
  }

  Future<int> addCategory(String name, String direction) async {
    final max = await db
        .customSelect(
          'SELECT COALESCE(MAX(sort_order), 0) AS m FROM cash_categories',
          readsFrom: {db.cashCategories},
        )
        .getSingle();
    return db
        .into(db.cashCategories)
        .insert(
          CashCategoriesCompanion.insert(
            name: name.trim(),
            direction: direction,
            sortOrder: Value(max.read<int>('m') + 1),
          ),
        );
  }

  Future<String> _nextVoucher() async {
    final row = await db
        .customSelect(
          "SELECT MAX(CAST(SUBSTR(voucher_no, 3) AS INTEGER)) AS m "
          "FROM cash_entries WHERE voucher_no LIKE 'V-%'",
          readsFrom: {db.cashEntries},
        )
        .getSingle();
    final next = (row.data['m'] as int? ?? 0) + 1;
    return 'V-${next.toString().padLeft(6, '0')}';
  }

  Future<int> add({
    required bool isIn,
    required int categoryId,
    required int amount,
    required DateTime date,
    String? party,
    String? partyPhone,
    String method = 'cash',
    String? fund,
    String? note,
    required Actor by,
  }) async {
    if (amount <= 0) throw StateError('اندازه باید تر صفر زیاته وي.');
    return db.transaction(() async {
      final voucher = await _nextVoucher();
      final id = await db
          .into(db.cashEntries)
          .insert(
            CashEntriesCompanion.insert(
              direction: isIn ? 'in' : 'out',
              categoryId: categoryId,
              amount: amount,
              date: dateOnly(date),
              party: Value(_blank(party)),
              partyPhone: Value(Numerals.stored(partyPhone)),
              method: Value(method),
              fund: Value(isIn ? fund : null),
              voucherNo: voucher,
              note: Value(_blank(note)),
              createdByUserId: Value(by.id == 0 ? null : by.id),
              createdByName: Value(by.name),
            ),
          );
      await logAudit(
        db,
        action: 'create',
        entity: 'cash_entries',
        entityId: id,
        by: by,
        changes: {'voucher': voucher, 'amount': amount},
      );
      return id;
    });
  }

  Future<CashEntry?> byId(int id) => (db.select(
    db.cashEntries,
  )..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<void> update({
    required int id,
    required int categoryId,
    required int amount,
    required DateTime date,
    String? party,
    String? partyPhone,
    String method = 'cash',
    String? fund,
    String? note,
    required Actor by,
  }) async {
    if (amount <= 0) throw StateError('اندازه باید تر صفر زیاته وي.');
    final before = await byId(id);
    await (db.update(db.cashEntries)..where((e) => e.id.equals(id))).write(
      CashEntriesCompanion(
        categoryId: Value(categoryId),
        amount: Value(amount),
        date: Value(dateOnly(date)),
        party: Value(_blank(party)),
        partyPhone: Value(Numerals.stored(partyPhone)),
        method: Value(method),
        fund: Value(fund),
        note: Value(_blank(note)),
      ),
    );
    await logAudit(
      db,
      action: 'update',
      entity: 'cash_entries',
      entityId: id,
      by: by,
      changes: {'from': before?.amount, 'to': amount},
    );
  }

  Future<void> remove(int id, {required Actor by}) async {
    await (db.update(db.cashEntries)..where((e) => e.id.equals(id))).write(
      CashEntriesCompanion(deletedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'cash_entries',
      entityId: id,
      by: by,
    );
  }

  /// **د صندوق ګډ کتاب** — درې سرچینې، یو جدول، د نېټې له مخې.
  static String get _union =>
      '''
SELECT 'entry' AS src, c.id AS sid, c.direction AS dir, c.amount AS amount,
       c.date AS d, cat.name AS cat, cat.id AS cat_id, c.party AS party,
       c.note AS note, c.voucher_no AS vno, c.fund AS fund, c.method AS method
FROM cash_entries c JOIN cash_categories cat ON cat.id = c.category_id
WHERE c.deleted_at IS NULL
UNION ALL
SELECT 'fee', p.id, 'in', p.amount, p.paid_on, ${trSql('فیس')}, NULL,
       s.first_name || COALESCE(' ' || s.last_name, ''),
       t.name || ' ' || i.period, p.receipt_no, NULL, p.method
FROM fee_payments p
JOIN fee_invoices i ON i.id = p.invoice_id
JOIN fee_types t ON t.id = i.fee_type_id
JOIN students s ON s.id = i.student_id
UNION ALL
SELECT 'payroll', pi.id, 'out', pi.net_pay, pi.paid_at, ${trSql('معاشات')}, NULL,
       pi.employee_name, r.period, NULL, NULL, 'cash'
FROM payroll_items pi JOIN payroll_runs r ON r.id = pi.run_id
WHERE pi.paid_at IS NOT NULL AND pi.net_pay > 0
''';

  Set<TableInfo> get _reads => {
    db.cashEntries,
    db.cashCategories,
    db.feePayments,
    db.feeInvoices,
    db.payrollItems,
    db.payrollRuns,
  };

  /// د ورځې تر پایه — چې د ۱۷:۰۰ تادیه هم پکې راشي.
  static DateTime _endOf(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59);

  Future<List<LedgerRow>> ledger({
    required DateTime from,
    required DateTime to,
    bool? isIn,
    String? category,
    String query = '',
    int limit = 1000,
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT * FROM ($_union) x
WHERE d >= ? AND d <= ?
  ${isIn == null ? '' : 'AND dir = ?'}
  ${category == null ? '' : 'AND cat = ?'}
  ${query.trim().isEmpty ? '' : "AND hit(COALESCE(party,'') || ' ' || COALESCE(note,'') || ' ' || cat || ' ' || COALESCE(vno,''), ?)"}
ORDER BY d DESC, src, sid DESC LIMIT $limit
''',
          variables: [
            Variable<DateTime>(dateOnly(from)),
            Variable<DateTime>(_endOf(to)),
            if (isIn != null) Variable<String>(isIn ? 'in' : 'out'),
            if (category != null) Variable<String>(category),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: _reads,
        )
        .get();
    return [
      for (final r in rows)
        LedgerRow(
          source: r.read<String>('src'),
          sourceId: r.read<int>('sid'),
          isIn: r.read<String>('dir') == 'in',
          amount: r.read<int>('amount'),
          date: sqlDate(r.data['d'])!,
          category: r.read<String>('cat'),
          categoryId: r.data['cat_id'] as int?,
          party: r.data['party'] as String?,
          note: r.data['note'] as String?,
          voucherNo: r.data['vno'] as String?,
          fund: r.data['fund'] as String?,
          method: r.read<String>('method'),
        ),
    ];
  }

  Future<CashSummary> summary({
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await db
        .customSelect(
          'SELECT dir, cat, SUM(amount) AS s FROM ($_union) x '
          'WHERE d >= ? AND d <= ? GROUP BY dir, cat ORDER BY s DESC',
          variables: [
            Variable<DateTime>(dateOnly(from)),
            Variable<DateTime>(_endOf(to)),
          ],
          readsFrom: _reads,
        )
        .get();
    var income = 0, expense = 0;
    final inBy = <String, int>{}, outBy = <String, int>{};
    for (final r in rows) {
      final s = r.read<int>('s');
      final cat = r.read<String>('cat');
      if (r.read<String>('dir') == 'in') {
        income += s;
        inBy[cat] = s;
      } else {
        expense += s;
        outBy[cat] = s;
      }
    }
    return CashSummary(
      income: income,
      expense: expense,
      incomeBy: inBy,
      expenseBy: outBy,
    );
  }

  /// په صندوق کې اوس څو دي — له پیله تر نن.
  Future<int> balance({DateTime? asOf, String? fund}) async {
    final row = await db
        .customSelect(
          'SELECT COALESCE(SUM(CASE WHEN dir = \'in\' THEN amount '
          'ELSE -amount END), 0) AS b FROM ($_union) x WHERE d <= ? '
          '${fund == null ? '' : 'AND fund = ?'}',
          variables: [
            Variable<DateTime>(_endOf(asOf ?? appNow())),
            if (fund != null) Variable<String>(fund),
          ],
          readsFrom: _reads,
        )
        .getSingle();
    return row.read<int>('b');
  }

  static String? _blank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();
}
