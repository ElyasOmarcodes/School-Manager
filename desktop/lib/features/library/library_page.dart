import 'package:flutter/material.dart';

import '../../core/utils/clock.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../core/widgets/panel.dart';
import '../../data/db/database.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/people_search.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';

/// **کتابتون** — [loans] = د امانتونو پاڼه، که نه د کتابونو.
class LibraryPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final bool loans;
  final ValueChanged<bool> onSwitch;
  const LibraryPage({
    super.key,
    required this.db,
    required this.session,
    required this.loans,
    required this.onSwitch,
  });

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage>
    with LiveReload<LibraryPage> {
  late final _repo = LibraryRepository(widget.db);
  final _search = TextEditingController();
  ({int titles, int copies, int out, int late})? _stats;
  List<BookRow> _books = const [];
  List<LoanRow> _loans = const [];
  List<String> _cats = const [];
  String? _cat;
  bool _onlyFree = false;
  bool _onlyLate = false;
  bool _history = false;

  bool get _canEdit => widget.session.can('library', Perm.edit);
  bool get _canAdd => widget.session.can('library', Perm.create);

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.libraryBooks,
      widget.db.libraryLoans,
      widget.db.students,
    ], _load);
  }

  @override
  void didUpdateWidget(LibraryPage old) {
    super.didUpdateWidget(old);
    if (old.loans != widget.loans) {
      _search.clear();
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final now = appNow();
    final s = await _repo.stats(now);
    final b = await _repo.books(
      query: widget.loans ? '' : _search.text,
      category: _cat,
      onlyAvailable: _onlyFree,
    );
    final o = await _repo.loans(
      openOnly: !_history,
      lateOnly: _onlyLate,
      query: widget.loans ? _search.text : '',
      today: now,
    );
    final c = await _repo.categories();
    if (!mounted) return;
    setState(() {
      _stats = s;
      _books = b;
      _loans = o;
      _cats = c;
    });
  }

  void _lend([BookRow? b]) => showDialog<void>(
    context: context,
    builder: (_) =>
        _LendDialog(db: widget.db, session: widget.session, book: b),
  );

  void _book([LibraryBook? b]) => showDialog<void>(
    context: context,
    builder: (_) => _BookDialog(
      repo: _repo,
      session: widget.session,
      book: b,
      categories: _cats,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    if (s == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatRow(
            children: [
              StatTile(
                icon: Icons.menu_book_rounded,
                color: AppColors.modLibrary,
                value: l.num(s.titles),
                label: 'کتابونه',
                note: '${l.num(s.copies)} نسخې',
                selected: !widget.loans,
                onTap: () => widget.onSwitch(false),
              ),
              StatTile(
                icon: Icons.outbound_rounded,
                color: AppColors.info,
                value: l.num(s.out),
                label: 'په امانت کې',
                selected: widget.loans && !_onlyLate,
                onTap: () {
                  _onlyLate = false;
                  _history = false;
                  if (widget.loans) {
                    _load();
                  } else {
                    widget.onSwitch(true);
                  }
                },
              ),
              StatTile(
                icon: Icons.alarm_rounded,
                color: AppColors.danger,
                value: l.num(s.late),
                label: 'موده يې تېره شوې',
                selected: widget.loans && _onlyLate,
                onTap: () {
                  _onlyLate = !_onlyLate || !widget.loans;
                  _history = false;
                  if (widget.loans) {
                    _load();
                  } else {
                    widget.onSwitch(true);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: widget.loans
                ? 'د کتاب یا کس نوم…'
                : 'د کتاب نوم، لیکوال یا کوډ…',
            primary: [
              if (!widget.loans)
                QuickFilter<String>(
                  label: 'ټول فنون',
                  icon: Icons.category_rounded,
                  value: _cat,
                  options: [for (final c in _cats) (value: c, label: c)],
                  onChanged: (v) {
                    _cat = v;
                    _load();
                  },
                ),
              if (!widget.loans)
                QuickFilter<bool>(
                  label: 'ټول کتابونه',
                  icon: Icons.event_available_rounded,
                  value: _onlyFree ? true : null,
                  options: const [(value: true, label: 'یوازې موجود')],
                  onChanged: (v) {
                    _onlyFree = v ?? false;
                    _load();
                  },
                ),
              if (widget.loans)
                QuickFilter<String>(
                  label: 'خلاص امانتونه',
                  icon: Icons.history_rounded,
                  value: _history
                      ? 'all'
                      : _onlyLate
                      ? 'late'
                      : null,
                  options: const [
                    (value: 'late', label: 'یوازې ناوخته'),
                    (value: 'all', label: 'بشپړه تاریخچه'),
                  ],
                  onChanged: (v) {
                    _history = v == 'all';
                    _onlyLate = v == 'late';
                    _load();
                  },
                ),
            ],
            countLabel: widget.loans
                ? '${l.num(_loans.length)} امانتونه'
                : '${l.num(_books.length)} کتابونه',
            actions: [
              if (_canAdd && !widget.loans)
                OutlinedButton.icon(
                  onPressed: _book,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('نوی کتاب'),
                ),
              if (_canAdd)
                FilledButton.icon(
                  onPressed: s.titles == 0 ? null : _lend,
                  icon: const Icon(Icons.outbound_rounded, size: 18),
                  label: const Text('امانت ورکول'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(child: widget.loans ? _loanTable(l) : _bookTable(l)),
        ],
      ),
    );
  }

  Widget _bookTable(AppLocale l) {
    final p = context.palette;
    return DataTableView<BookRow>(
      rows: _books,
      emptyIcon: Icons.local_library_rounded,
      emptyTitle: _search.text.isEmpty && _cat == null
          ? 'کتابتون تش دی'
          : 'کتاب ونه موندل شو',
      emptyHint: _search.text.isEmpty && _cat == null
          ? 'لومړی کتابونه زیات کړئ، بیا يې امانت ورکولی شئ.'
          : null,
      onRowTap: _canEdit ? (r) => _book(r.book) : null,
      columns: [
        TableColumn(
          title: 'کتاب',
          flex: 4,
          cell: (_, r) => TwoLine(r.book.title, r.book.author),
        ),
        TableColumn(
          title: 'فن',
          flex: 2,
          cell: (_, r) => Text(
            r.book.category ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: p.inkSoft),
          ),
        ),
        TableColumn(
          title: 'ځای',
          flex: 2,
          cell: (_, r) => TwoLine(
            r.book.shelf == null ? '—' : l.num(r.book.shelf!),
            r.book.code == null ? null : l.num(r.book.code!),
          ),
        ),
        TableColumn(
          title: 'موجود',
          width: 140,
          cell: (_, r) => StatusChip(
            label: r.available <= 0
                ? 'ټول امانت دي'
                : '${l.num(r.available)} له ${l.num(r.book.copies)}',
            color: r.available <= 0 ? AppColors.warning : AppColors.success,
          ),
        ),
        TableColumn(
          title: '',
          width: 170,
          cell: (_, r) => Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_canAdd && r.available > 0)
                TextButton.icon(
                  onPressed: () => _lend(r),
                  icon: const Icon(Icons.outbound_rounded, size: 16),
                  label: const Text(
                    'امانت',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              if (_canEdit)
                RowMenu(
                  items: const [
                    (
                      key: 'edit',
                      label: 'سمول',
                      icon: Icons.edit_rounded,
                      danger: false,
                    ),
                    (
                      key: 'delete',
                      label: 'ړنګول',
                      icon: Icons.delete_outline_rounded,
                      danger: true,
                    ),
                  ],
                  onSelected: (k) async {
                    if (k == 'edit') return _book(r.book);
                    final ok = await confirmDialog(
                      context,
                      title: '«${r.book.title}» ړنګ شي؟',
                      detail: 'د دې کتاب د امانتونو تاریخچه پاتې کېږي.',
                      yes: 'ړنګ يې کړه',
                    );
                    if (!ok) return;
                    final err = await _repo.removeBook(
                      r.book.id,
                      by: widget.session.actor,
                    );
                    if (err != null && mounted) {
                      showToast(
                        context,
                        l.num(err),
                        color: AppColors.danger,
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _loanTable(AppLocale l) {
    final cal = context.cal;
    final now = appNow();
    return DataTableView<LoanRow>(
      rows: _loans,
      emptyIcon: Icons.task_alt_rounded,
      emptyTitle: _onlyLate
          ? 'هېڅ امانت ناوخته نه دی'
          : 'هېڅ کتاب په امانت کې نه دی',
      columns: [
        TableColumn(
          title: 'کتاب',
          flex: 4,
          cell: (_, r) => TwoLine(r.bookTitle, r.loan.note),
        ),
        TableColumn(
          title: 'له چا سره',
          flex: 3,
          cell: (_, r) => TwoLine(r.borrower, l.num(r.borrowerDetail)),
        ),
        TableColumn(
          title: 'ورکړل شوی',
          flex: 2,
          cell: (_, r) => Text(
            cal.dayMonth(r.loan.loanedOn),
            style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
          ),
        ),
        TableColumn(
          title: 'بېرته راوړل',
          flex: 3,
          cell: (_, r) => r.isOpen
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Pill(
                    icon: r.isLate(now)
                        ? Icons.alarm_rounded
                        : Icons.schedule_rounded,
                    color: r.isLate(now) ? AppColors.danger : AppColors.info,
                    text: r.isLate(now)
                        ? '${l.num(r.daysLate(now))} ورځې ناوخته'
                        : cal.dayMonth(r.loan.dueOn),
                  ),
                )
              : TwoLine(
                  'راغلی — ${cal.dayMonth(r.loan.returnedOn!)}',
                  switch (r.loan.returnState) {
                    'damaged' => 'خراب شوی و',
                    'lost' => 'ورک شو',
                    _ => null,
                  },
                ),
        ),
        TableColumn(
          title: '',
          width: 190,
          cell: (_, r) => !r.isOpen || !_canEdit
              ? const SizedBox.shrink()
              : Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => _repo.giveBack(
                        r.loan.id,
                        by: widget.session.actor,
                      ),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text(
                        'بېرته راغی',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                    RowMenu(
                      items: const [
                        (
                          key: 'extend',
                          label: 'موده زیاتول',
                          icon: Icons.more_time_rounded,
                          danger: false,
                        ),
                        (
                          key: 'damaged',
                          label: 'خراب راغی',
                          icon: Icons.healing_rounded,
                          danger: false,
                        ),
                        (
                          key: 'lost',
                          label: 'ورک شو',
                          icon: Icons.search_off_rounded,
                          danger: true,
                        ),
                      ],
                      onSelected: (k) => _loanMenu(k, r),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _loanMenu(String k, LoanRow r) async {
    if (k == 'extend') {
      final today = appNow();
      final d = await pickDate(
        context,
        initial: r.loan.dueOn.isAfter(today)
            ? r.loan.dueOn
            : today.add(const Duration(days: 7)),
        first: today,
        title: 'نوې نېټه',
      );
      if (d != null) await _repo.extend(r.loan.id, d);
      return;
    }
    if (k == 'lost') {
      final ok = await confirmDialog(
        context,
        title: 'کتاب ورک شو؟',
        detail: '«${r.bookTitle}» یوه نسخه به له کتابتونه کمه شي.',
        yes: 'هو، ورک دی',
      );
      if (!ok) return;
    }
    await _repo.giveBack(r.loan.id, state: k, by: widget.session.actor);
  }
}

class _BookDialog extends StatefulWidget {
  final LibraryRepository repo;
  final Session session;
  final LibraryBook? book;
  final List<String> categories;
  const _BookDialog({
    required this.repo,
    required this.session,
    required this.categories,
    this.book,
  });

  @override
  State<_BookDialog> createState() => _BookDialogState();
}

class _BookDialogState extends State<_BookDialog> {
  late final b = widget.book;
  late final _title = TextEditingController(text: b?.title);
  late final _author = TextEditingController(text: b?.author);
  late final _cat = TextEditingController(text: b?.category);
  late final _code = TextEditingController(text: b?.code);
  late final _shelf = TextEditingController(text: b?.shelf);
  late final _copies = TextEditingController(
    text: Numerals.toEastern('${b?.copies ?? 1}'),
  );
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _author, _cat, _code, _shelf, _copies]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      return setState(() => _error = 'د کتاب نوم ولیکئ.');
    }
    await widget.repo.saveBook(
      id: b?.id,
      title: _title.text,
      author: _author.text,
      category: _cat.text,
      code: Numerals.toLatin(_code.text),
      shelf: Numerals.toLatin(_shelf.text),
      copies: parseInt(_copies.text) ?? 1,
      note: b?.note,
      by: widget.session.actor,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: Icons.menu_book_rounded,
    color: AppColors.modLibrary,
    title: b == null ? 'نوی کتاب' : 'کتاب سمول',
    error: _error,
    onSave: _save,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          flex: const [3, 1],
          children: [
            LabeledField(
              label: 'د کتاب نوم',
              required: true,
              child: TextBox(controller: _title, autofocus: true),
            ),
            LabeledField(
              label: 'نسخې',
              child: TextBox(controller: _copies, number: true),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'لیکوال',
          child: TextBox(controller: _author),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'فن',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextBox(controller: _cat, hint: 'لکه: فقه، نحوه، تفسیر، ادب'),
              if (widget.categories.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ChipChoice<String>(
                    dense: true,
                    value: _cat.text,
                    onChanged: (v) => setState(() => _cat.text = v),
                    options: [
                      for (final c in widget.categories.take(8))
                        (value: c, label: c, color: null, icon: null),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FieldRow(
          children: [
            LabeledField(
              label: 'الماري / ځای',
              child: TextBox(controller: _shelf, hint: 'لکه: الف-۳'),
            ),
            LabeledField(
              label: 'کوډ',
              child: TextBox(controller: _code),
            ),
          ],
        ),
      ],
    ),
  );
}

class _LendDialog extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final BookRow? book;
  const _LendDialog({required this.db, required this.session, this.book});

  @override
  State<_LendDialog> createState() => _LendDialogState();
}

class _LendDialogState extends State<_LendDialog> {
  late final _repo = LibraryRepository(widget.db);
  late BookRow? _book = widget.book;
  final _q = TextEditingController();
  List<BookRow> _found = const [];
  PersonHit? _who;
  int _days = 14;
  DateTime? _custom;
  String? _error;

  DateTime get _due {
    final n = appNow();
    return _custom ?? DateTime(n.year, n.month, n.day + _days);
  }

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final r = await _repo.books(query: _q.text, onlyAvailable: true);
    if (mounted) setState(() => _found = r.take(6).toList());
  }

  Future<void> _save() async {
    if (_book == null) return setState(() => _error = 'کتاب وټاکئ.');
    if (_who == null) return setState(() => _error = 'چا ته يې ورکوئ؟');
    final l = S.of(context).locale;
    final err = await _repo.lend(
      bookId: _book!.book.id,
      borrowerKind: _who!.kind,
      borrowerId: _who!.id,
      loanedOn: appNow(),
      dueOn: _due,
      by: widget.session.actor,
    );
    if (!mounted) return;
    if (err != null) return setState(() => _error = l.num(err));
    Navigator.of(context).pop();
    showToast(context, 'امانت ثبت شو — ${context.cal.long(_due)} يې بېرته راوړي.');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final b = _book;
    return AppDialog(
      icon: Icons.outbound_rounded,
      color: AppColors.modLibrary,
      title: 'امانت ورکول',
      saveLabel: 'ورکړه',
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: 'کتاب',
            required: true,
            child: b != null
                ? Container(
                    padding: const EdgeInsets.fromLTRB(6, 9, 13, 9),
                    decoration: BoxDecoration(
                      color: AppColors.modLibrary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.menu_book_rounded,
                          size: 18,
                          color: AppColors.modLibrary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TwoLine(
                            b.book.title,
                            '${b.book.author ?? '—'} · ${l.num(b.available)} موجود',
                          ),
                        ),
                        IconButton(
                          tooltip: 'بل کتاب',
                          onPressed: () => setState(() => _book = null),
                          icon: const Icon(Icons.close_rounded, size: 17),
                        ),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextBox(
                        controller: _q,
                        autofocus: true,
                        icon: Icons.search_rounded,
                        hint: 'د کتاب نوم…',
                        onChanged: (_) => _find(),
                      ),
                      const SizedBox(height: 6),
                      for (final f in _found)
                        ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          onTap: () => setState(() => _book = f),
                          title: Text(
                            f.book.title,
                            style: TextStyle(fontSize: 13, color: p.ink),
                          ),
                          subtitle: Text(
                            '${f.book.author ?? '—'} · ${l.num(f.available)} موجود',
                            style: TextStyle(fontSize: 11.5, color: p.muted),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: 'چا ته',
            required: true,
            child: PersonPicker(
              db: widget.db,
              value: _who,
              kinds: const {'student', 'teacher', 'staff'},
              hint: 'شاګرد، استاد یا کارمند…',
              autofocus: b != null,
              onChanged: (v) => setState(() => _who = v),
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: 'د څو ورځو لپاره',
            child: Row(
              children: [
                ChipChoice<int>(
                  value: _custom == null ? _days : null,
                  onChanged: (v) => setState(() {
                    _days = v;
                    _custom = null;
                  }),
                  options: [
                    for (final d in [7, 14, 30, 90])
                      (
                        value: d,
                        label: '${l.num(d)} ورځې',
                        color: AppColors.modLibrary,
                        icon: null,
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DateField(
                    value: _due,
                    first: appNow(),
                    onChanged: (d) => setState(() => _custom = d),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
