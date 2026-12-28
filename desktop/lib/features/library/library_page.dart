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
import '../../core/l10n/tr.dart';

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
                label: tr('کتابونه'),
                note: tr('{0} نسخې', [l.num(s.copies)]),
                selected: !widget.loans,
                onTap: () => widget.onSwitch(false),
              ),
              StatTile(
                icon: Icons.outbound_rounded,
                color: AppColors.info,
                value: l.num(s.out),
                label: tr('په امانت کې'),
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
                label: tr('موده يې تېره شوې'),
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
                ? tr('د کتاب یا کس نوم…')
                : tr('د کتاب نوم، لیکوال یا کوډ…'),
            primary: [
              if (!widget.loans)
                QuickFilter<String>(
                  label: tr('ټول فنون'),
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
                  label: tr('ټول کتابونه'),
                  icon: Icons.event_available_rounded,
                  value: _onlyFree ? true : null,
                  options: [(value: true, label: tr('یوازې موجود'))],
                  onChanged: (v) {
                    _onlyFree = v ?? false;
                    _load();
                  },
                ),
              if (widget.loans)
                QuickFilter<String>(
                  label: tr('خلاص امانتونه'),
                  icon: Icons.history_rounded,
                  value: _history
                      ? 'all'
                      : _onlyLate
                      ? 'late'
                      : null,
                  options: [
                    (value: 'late', label: tr('یوازې ناوخته')),
                    (value: 'all', label: tr('بشپړه تاریخچه')),
                  ],
                  onChanged: (v) {
                    _history = v == 'all';
                    _onlyLate = v == 'late';
                    _load();
                  },
                ),
            ],
            countLabel: widget.loans
                ? tr('{0} امانتونه', [l.num(_loans.length)])
                : tr('{0} کتابونه', [l.num(_books.length)]),
            actions: [
              if (_canAdd && !widget.loans)
                OutlinedButton.icon(
                  onPressed: _book,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوی کتاب')),
                ),
              if (_canAdd)
                FilledButton.icon(
                  onPressed: s.titles == 0 ? null : _lend,
                  icon: const Icon(Icons.outbound_rounded, size: 18),
                  label: Text(tr('امانت ورکول')),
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
          ? tr('کتابتون تش دی')
          : tr('کتاب ونه موندل شو'),
      emptyHint: _search.text.isEmpty && _cat == null
          ? tr('لومړی کتابونه زیات کړئ، بیا يې امانت ورکولی شئ.')
          : null,
      onRowTap: _canEdit ? (r) => _book(r.book) : null,
      columns: [
        TableColumn(
          title: tr('کتاب'),
          flex: 4,
          cell: (_, r) => TwoLine(r.book.title, r.book.author),
        ),
        TableColumn(
          title: tr('فن'),
          flex: 2,
          cell: (_, r) => Text(
            r.book.category ?? '—',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: p.inkSoft),
          ),
        ),
        TableColumn(
          title: tr('ځای'),
          flex: 2,
          cell: (_, r) => TwoLine(
            r.book.shelf == null ? '—' : l.num(r.book.shelf!),
            r.book.code == null ? null : l.num(r.book.code!),
          ),
        ),
        TableColumn(
          title: tr('موجود'),
          width: 140,
          cell: (_, r) => StatusChip(
            label: r.available <= 0
                ? tr('ټول امانت دي')
                : tr('{0} له {1}', [l.num(r.available), l.num(r.book.copies)]),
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
                  label: Text(
                    tr('امانت'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              if (_canEdit)
                RowMenu(
                  items: [
                    (
                      key: 'edit',
                      label: tr('سمول'),
                      icon: Icons.edit_rounded,
                      danger: false,
                    ),
                    (
                      key: 'delete',
                      label: tr('ړنګول'),
                      icon: Icons.delete_outline_rounded,
                      danger: true,
                    ),
                  ],
                  onSelected: (k) async {
                    if (k == 'edit') return _book(r.book);
                    final ok = await confirmDialog(
                      context,
                      title: tr('«{0}» ړنګ شي؟', [r.book.title]),
                      detail: tr('د دې کتاب د امانتونو تاریخچه پاتې کېږي.'),
                      yes: tr('ړنګ يې کړه'),
                    );
                    if (!ok) return;
                    final err = await _repo.removeBook(
                      r.book.id,
                      by: widget.session.actor,
                    );
                    if (err != null && mounted) {
                      showToast(context, l.num(err), color: AppColors.danger);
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
          ? tr('هېڅ امانت ناوخته نه دی')
          : tr('هېڅ کتاب په امانت کې نه دی'),
      columns: [
        TableColumn(
          title: tr('کتاب'),
          flex: 4,
          cell: (_, r) => TwoLine(r.bookTitle, r.loan.note),
        ),
        TableColumn(
          title: tr('له چا سره'),
          flex: 3,
          cell: (_, r) => TwoLine(r.borrower, l.num(r.borrowerDetail)),
        ),
        TableColumn(
          title: trAs('کتاب', 'ورکړل شوی'),
          flex: 2,
          cell: (_, r) => Text(
            cal.dayMonth(r.loan.loanedOn),
            style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
          ),
        ),
        TableColumn(
          title: tr('بېرته راوړل'),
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
                        ? tr('{0} ناوخته', [l.days(r.daysLate(now))])
                        : cal.dayMonth(r.loan.dueOn),
                  ),
                )
              : TwoLine(
                  tr('راغلی — {0}', [cal.dayMonth(r.loan.returnedOn!)]),
                  switch (r.loan.returnState) {
                    'damaged' => tr('خراب شوی و'),
                    'lost' => tr('ورک شو'),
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
                      onPressed: () =>
                          _repo.giveBack(r.loan.id, by: widget.session.actor),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: Text(
                        tr('بېرته راغی'),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    RowMenu(
                      items: [
                        (
                          key: 'extend',
                          label: tr('موده زیاتول'),
                          icon: Icons.more_time_rounded,
                          danger: false,
                        ),
                        (
                          key: 'damaged',
                          label: tr('خراب راغی'),
                          icon: Icons.healing_rounded,
                          danger: false,
                        ),
                        (
                          key: 'lost',
                          label: tr('ورک شو'),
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
        title: tr('نوې نېټه'),
      );
      if (d != null) await _repo.extend(r.loan.id, d);
      return;
    }
    if (k == 'lost') {
      final ok = await confirmDialog(
        context,
        title: tr('کتاب ورک شو؟'),
        detail: tr('«{0}» یوه نسخه به له کتابتونه کمه شي.', [r.bookTitle]),
        yes: tr('هو، ورک دی'),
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
    text: Numerals.local('${b?.copies ?? 1}'),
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
      return setState(() => _error = tr('د کتاب نوم ولیکئ.'));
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
    title: b == null ? tr('نوی کتاب') : tr('کتاب سمول'),
    error: _error,
    onSave: _save,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          flex: const [3, 1],
          children: [
            LabeledField(
              label: tr('د کتاب نوم'),
              required: true,
              child: TextBox(controller: _title, autofocus: true),
            ),
            LabeledField(
              label: tr('نسخې'),
              child: TextBox(controller: _copies, number: true),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: tr('لیکوال'),
          child: TextBox(controller: _author),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: tr('فن'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextBox(controller: _cat, hint: tr('لکه: فقه، نحوه، تفسیر، ادب')),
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
              label: tr('الماري / ځای'),
              child: TextBox(controller: _shelf, hint: tr('لکه: الف-۳')),
            ),
            LabeledField(
              label: tr('کوډ'),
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
    if (_book == null) return setState(() => _error = tr('کتاب وټاکئ.'));
    if (_who == null) return setState(() => _error = tr('چا ته يې ورکوئ؟'));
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
    showToast(
      context,
      tr('امانت ثبت شو — {0} يې بېرته راوړي.', [context.cal.long(_due)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final b = _book;
    return AppDialog(
      icon: Icons.outbound_rounded,
      color: AppColors.modLibrary,
      title: tr('امانت ورکول'),
      saveLabel: tr('ورکړه'),
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('کتاب'),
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
                            tr('{0} · {1} موجود', [
                              b.book.author ?? '—',
                              l.num(b.available),
                            ]),
                          ),
                        ),
                        IconButton(
                          tooltip: tr('بل کتاب'),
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
                        hint: tr('د کتاب نوم…'),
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
                            tr('{0} · {1} موجود', [
                              f.book.author ?? '—',
                              l.num(f.available),
                            ]),
                            style: TextStyle(fontSize: 11.5, color: p.muted),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('چا ته'),
            required: true,
            child: PersonPicker(
              db: widget.db,
              value: _who,
              kinds: const {'student', 'teacher', 'staff'},
              hint: tr('شاګرد، استاد یا کارمند…'),
              autofocus: b != null,
              onChanged: (v) => setState(() => _who = v),
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('د څو ورځو لپاره'),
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
                        label: l.days(d),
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
