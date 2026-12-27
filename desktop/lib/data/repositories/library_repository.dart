import 'package:drift/drift.dart';

import '../../core/utils/clock.dart';
import '../db/database.dart';
import 'actor.dart';
import 'attendance_repository.dart' show dateOnly;
import '../../core/l10n/tr.dart';

class BookRow {
  final LibraryBook book;
  final int onLoan;
  const BookRow({required this.book, required this.onLoan});
  int get available => book.copies - onLoan;
}

class LoanRow {
  final LibraryLoan loan;
  final String bookTitle;
  final String borrower;
  final String borrowerDetail;
  const LoanRow({
    required this.loan,
    required this.bookTitle,
    required this.borrower,
    required this.borrowerDetail,
  });

  bool get isOpen => loan.returnedOn == null;
  int daysLate(DateTime today) =>
      !isOpen ? 0 : dateOnly(today).difference(dateOnly(loan.dueOn)).inDays;
  bool isLate(DateTime today) => daysLate(today) > 0;
}

class LibraryRepository {
  final AppDatabase db;
  LibraryRepository(this.db);

  Future<List<BookRow>> books({
    String query = '',
    String? category,
    bool onlyAvailable = false,
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT b.*, (SELECT COUNT(*) FROM library_loans l
              WHERE l.book_id = b.id AND l.returned_on IS NULL) AS out_c
FROM library_books b
WHERE b.deleted_at IS NULL
  ${category == null ? '' : 'AND b.category = ?'}
  ${query.trim().isEmpty ? '' : "AND hit(b.title || ' ' || COALESCE(b.author,'') || ' ' || COALESCE(b.code,'') || ' ' || COALESCE(b.category,''), ?)"}
ORDER BY b.title
''',
          variables: [
            if (category != null) Variable<String>(category),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {db.libraryBooks, db.libraryLoans},
        )
        .get();
    final list = [
      for (final r in rows)
        BookRow(
          book: db.libraryBooks.map(r.data),
          onLoan: r.read<int>('out_c'),
        ),
    ];
    return onlyAvailable ? list.where((b) => b.available > 0).toList() : list;
  }

  Future<List<String>> categories() async {
    final rows = await db
        .customSelect(
          'SELECT DISTINCT category AS c FROM library_books '
          'WHERE deleted_at IS NULL AND category IS NOT NULL ORDER BY c',
          readsFrom: {db.libraryBooks},
        )
        .get();
    return [for (final r in rows) r.read<String>('c')];
  }

  Future<int> saveBook({
    int? id,
    required String title,
    String? author,
    String? category,
    String? code,
    String? shelf,
    int copies = 1,
    String? note,
    required Actor by,
  }) async {
    final row = LibraryBooksCompanion(
      title: Value(title.trim()),
      author: Value(_blank(author)),
      category: Value(_blank(category)),
      code: Value(_blank(code)),
      shelf: Value(_blank(shelf)),
      copies: Value(copies < 1 ? 1 : copies),
      note: Value(_blank(note)),
    );
    if (id == null) {
      final newId = await db.into(db.libraryBooks).insert(row);
      await logAudit(
        db,
        action: 'create',
        entity: 'library_books',
        entityId: newId,
        by: by,
        changes: {'title': title},
      );
      return newId;
    }
    await (db.update(
      db.libraryBooks,
    )..where((b) => b.id.equals(id))).write(row);
    return id;
  }

  /// **د امانت په لاس کې کتاب نه ړنګېږي** — که نه، هغه امانت به هېڅکله
  /// بېرته ونه غوښتل شي. تېروتنه = د کارن لپاره یوه جمله.
  Future<String?> removeBook(int id, {required Actor by}) async {
    final open = await _openFor(id);
    if (open > 0) {
      return tr('{0} نسخې لا په امانت کې دي — لومړی يې بېرته واخلئ.', [open]);
    }
    await (db.update(db.libraryBooks)..where((b) => b.id.equals(id))).write(
      LibraryBooksCompanion(deletedAt: Value(appNow())),
    );
    await logAudit(
      db,
      action: 'delete',
      entity: 'library_books',
      entityId: id,
      by: by,
    );
    return null;
  }

  Future<int> _openFor(int bookId) async {
    final row = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM library_loans '
          'WHERE book_id = ? AND returned_on IS NULL',
          variables: [Variable<int>(bookId)],
          readsFrom: {db.libraryLoans},
        )
        .getSingle();
    return row.read<int>('c');
  }

  /// امانت ورکول. تېروتنه د کارن لپاره یوه جمله ده؛ `null` = وشو.
  Future<String?> lend({
    required int bookId,
    required String borrowerKind,
    required int borrowerId,
    required DateTime loanedOn,
    required DateTime dueOn,
    String? note,
    required Actor by,
  }) => db.transaction(() async {
    final book = await (db.select(
      db.libraryBooks,
    )..where((b) => b.id.equals(bookId))).getSingleOrNull();
    if (book == null || book.deletedAt != null) return tr('کتاب نشته.');
    if (await _openFor(bookId) >= book.copies) {
      return tr('د دې کتاب ټولې نسخې په امانت کې دي.');
    }
    final same = await db
        .customSelect(
          'SELECT 1 FROM library_loans WHERE book_id = ? AND borrower_kind = ? '
          'AND borrower_id = ? AND returned_on IS NULL LIMIT 1',
          variables: [
            Variable<int>(bookId),
            Variable<String>(borrowerKind),
            Variable<int>(borrowerId),
          ],
          readsFrom: {db.libraryLoans},
        )
        .getSingleOrNull();
    if (same != null) return tr('دا کس لا دا کتاب لري.');
    if (dateOnly(dueOn).isBefore(dateOnly(loanedOn))) {
      return tr('د بېرته راوړلو نېټه باید له ورکولو وروسته وي.');
    }
    final id = await db
        .into(db.libraryLoans)
        .insert(
          LibraryLoansCompanion.insert(
            bookId: bookId,
            borrowerKind: borrowerKind,
            borrowerId: borrowerId,
            loanedOn: dateOnly(loanedOn),
            dueOn: dateOnly(dueOn),
            note: Value(_blank(note)),
            createdByUserId: Value(by.id == 0 ? null : by.id),
          ),
        );
    await logAudit(
      db,
      action: 'create',
      entity: 'library_loans',
      entityId: id,
      by: by,
    );
    return null;
  });

  /// بېرته راغی. `lost` = یوه نسخه له کتابتونه کمېږي.
  Future<void> giveBack(
    int loanId, {
    String state = 'ok',
    DateTime? at,
    required Actor by,
  }) => db.transaction(() async {
    final loan = await (db.select(
      db.libraryLoans,
    )..where((l) => l.id.equals(loanId))).getSingle();
    if (loan.returnedOn != null) return;
    await (db.update(db.libraryLoans)..where((l) => l.id.equals(loanId))).write(
      LibraryLoansCompanion(
        returnedOn: Value(dateOnly(at ?? appNow())),
        returnState: Value(state),
      ),
    );
    if (state == 'lost') {
      await db.customUpdate(
        'UPDATE library_books SET copies = MAX(copies - 1, 0) WHERE id = ?',
        variables: [Variable<int>(loan.bookId)],
        updates: {db.libraryBooks},
      );
    }
    await logAudit(
      db,
      action: 'update',
      entity: 'library_loans',
      entityId: loanId,
      by: by,
      changes: {'returned': state},
    );
  });

  Future<void> extend(int loanId, DateTime dueOn) =>
      (db.update(db.libraryLoans)..where((l) => l.id.equals(loanId))).write(
        LibraryLoansCompanion(dueOn: Value(dateOnly(dueOn))),
      );

  Future<List<LoanRow>> loans({
    bool openOnly = true,
    bool lateOnly = false,
    String? borrowerKind,
    int? borrowerId,
    int? bookId,
    String query = '',
    DateTime? today,
    int limit = 300,
  }) async {
    final rows = await db
        .customSelect(
          '''
SELECT * FROM (
  SELECT l.*, b.title AS title,
    CASE l.borrower_kind
      WHEN 'student' THEN (SELECT s.first_name || COALESCE(' ' || s.last_name,'')
                           FROM students s WHERE s.id = l.borrower_id)
      WHEN 'teacher' THEN (SELECT t.full_name FROM teachers t WHERE t.id = l.borrower_id)
      ELSE (SELECT m.full_name FROM staff_members m WHERE m.id = l.borrower_id)
    END AS who,
    CASE l.borrower_kind
      WHEN 'student' THEN COALESCE((SELECT $sectionLabelSql FROM enrollments e
           JOIN sections sec ON sec.id = e.section_id
           JOIN grades g ON g.id = sec.grade_id
           WHERE e.student_id = l.borrower_id AND e.is_active = 1 LIMIT 1), ${trSql('شاګرد')})
      WHEN 'teacher' THEN ${trSql('استاد')} ELSE ${trSql('کارمند')} END AS detail
  FROM library_loans l JOIN library_books b ON b.id = l.book_id
) x
WHERE 1 = 1
  ${openOnly || lateOnly ? 'AND returned_on IS NULL' : ''}
  ${lateOnly ? 'AND due_on < ?' : ''}
  ${borrowerKind == null ? '' : 'AND borrower_kind = ?'}
  ${borrowerId == null ? '' : 'AND borrower_id = ?'}
  ${bookId == null ? '' : 'AND book_id = ?'}
  ${query.trim().isEmpty ? '' : "AND hit(title || ' ' || COALESCE(who,''), ?)"}
ORDER BY (returned_on IS NOT NULL), due_on LIMIT $limit
''',
          variables: [
            if (lateOnly) Variable<DateTime>(dateOnly(today ?? appNow())),
            if (borrowerKind != null) Variable<String>(borrowerKind),
            if (borrowerId != null) Variable<int>(borrowerId),
            if (bookId != null) Variable<int>(bookId),
            if (query.trim().isNotEmpty) Variable<String>(query),
          ],
          readsFrom: {
            db.libraryLoans,
            db.libraryBooks,
            db.students,
            db.teachers,
            db.staffMembers,
            db.enrollments,
          },
        )
        .get();
    return [
      for (final r in rows)
        LoanRow(
          loan: db.libraryLoans.map(r.data),
          bookTitle: r.read<String>('title'),
          borrower: r.data['who'] as String? ?? '—',
          borrowerDetail: r.read<String>('detail'),
        ),
    ];
  }

  Future<({int titles, int copies, int out, int late})> stats(
    DateTime today,
  ) async {
    final row = await db
        .customSelect(
          '''
SELECT (SELECT COUNT(*) FROM library_books WHERE deleted_at IS NULL) AS t,
  (SELECT COALESCE(SUM(copies),0) FROM library_books WHERE deleted_at IS NULL) AS c,
  (SELECT COUNT(*) FROM library_loans WHERE returned_on IS NULL) AS o,
  (SELECT COUNT(*) FROM library_loans WHERE returned_on IS NULL AND due_on < ?) AS l
''',
          variables: [Variable<DateTime>(dateOnly(today))],
          readsFrom: {db.libraryBooks, db.libraryLoans},
        )
        .getSingle();
    return (
      titles: row.read<int>('t'),
      copies: row.read<int>('c'),
      out: row.read<int>('o'),
      late: row.read<int>('l'),
    );
  }

  static String? _blank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();
}
