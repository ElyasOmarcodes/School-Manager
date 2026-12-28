import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../data/db/database.dart';
import '../../data/repositories/certificate_repository.dart';
import '../../data/repositories/people_search.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import 'certificate_pdf.dart';
import '../../core/l10n/tr.dart';

(Color, IconData) certificateLook(CertificateKind k) => switch (k) {
  CertificateKind.enrolment => (AppColors.info, Icons.verified_user_rounded),
  CertificateKind.transfer => (AppColors.warning, Icons.swap_horiz_rounded),
  CertificateKind.completion => (AppColors.primary, Icons.school_rounded),
  CertificateKind.character => (
    AppColors.modClasses,
    Icons.sentiment_satisfied_rounded,
  ),
  CertificateKind.hifz => (AppColors.modHifz, Icons.auto_stories_rounded),
};

/// **اسناد** — د ادارې رسمي لیکونه، هر یو له خپلې ګڼې سره.
class CertificatesPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Letterhead head;
  const CertificatesPage({
    super.key,
    required this.db,
    required this.session,
    required this.head,
  });

  @override
  State<CertificatesPage> createState() => _CertificatesPageState();
}

class _CertificatesPageState extends State<CertificatesPage>
    with LiveReload<CertificatesPage> {
  late final _repo = CertificateRepository(widget.db);
  final _search = TextEditingController();
  List<CertificateRow>? _rows;
  List<CertificateRow> _all = const [];
  CertificateKind? _kind;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [widget.db.certificates, widget.db.students], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final all = await _repo.list(limit: 5000);
    final rows = await _repo.list(kind: _kind, query: _search.text);
    if (mounted) {
      setState(() {
        _all = all;
        _rows = rows;
      });
    }
  }

  Future<void> _issue([CertificateKind? kind]) => showDialog<void>(
    context: context,
    builder: (_) => CertificateDialog(
      db: widget.db,
      session: widget.session,
      head: widget.head,
      kind: kind,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    final l = S.of(context).locale;
    final p = context.palette;
    final cal = context.cal;
    final canAdd = widget.session.can('certificates', Perm.create);
    final canVoid = widget.session.can('certificates', Perm.edit);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatRow(
            children: [
              for (final k in CertificateKind.values)
                StatTile(
                  icon: certificateLook(k).$2,
                  color: certificateLook(k).$1,
                  value: l.num(_all.where((r) => r.kind == k).length),
                  label: k.label,
                  selected: _kind == k,
                  onTap: () {
                    _kind = _kind == k ? null : k;
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: tr('د شاګرد نوم یا د سند ګڼه…'),
            countLabel: tr('{0} سندونه', [l.num(rows.length)]),
            primary: [
              QuickFilter<CertificateKind>(
                label: tr('ټول ډولونه'),
                icon: Icons.category_rounded,
                value: _kind,
                options: [
                  for (final k in CertificateKind.values)
                    (value: k, label: k.label),
                ],
                onChanged: (v) {
                  _kind = v;
                  _load();
                },
              ),
            ],
            actions: [
              if (canAdd)
                FilledButton.icon(
                  onPressed: () => _issue(_kind),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوی سند')),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<CertificateRow>(
              rows: rows,
              emptyIcon: Icons.workspace_premium_rounded,
              emptyTitle: tr('لا هېڅ سند نه دی ورکړل شوی'),
              emptyHint: tr(
                'شاګرد وټاکئ — متن پخپله جوړېږي، تاسو يې یوازې ګورئ.',
              ),
              onRowTap: (r) => printCertificate(row: r, head: widget.head),
              columns: [
                TableColumn(
                  title: tr('ګڼه'),
                  width: 130,
                  cell: (_, r) => Text(
                    l.num(r.cert.serialNo),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: r.isVoid ? p.faint : p.ink,
                      decoration: r.isVoid ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                TableColumn(
                  title: tr('شاګرد'),
                  flex: 3,
                  cell: (_, r) => PersonCell(
                    name: r.studentName,
                    detail: tr('ولد {0}', [r.fatherName]),
                    photoPath: r.photoPath,
                  ),
                ),
                TableColumn(
                  title: tr('سند'),
                  flex: 3,
                  cell: (_, r) => Row(
                    children: [
                      Icon(
                        certificateLook(r.kind).$2,
                        size: 17,
                        color: certificateLook(r.kind).$1,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: TwoLine(r.cert.title, r.cert.recipient)),
                    ],
                  ),
                ),
                TableColumn(
                  title: tr('نېټه'),
                  flex: 2,
                  cell: (_, r) =>
                      TwoLine(cal.long(r.cert.issuedOn), r.cert.issuedByName),
                ),
                TableColumn(
                  title: '',
                  width: 150,
                  cell: (_, r) => Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (r.isVoid)
                        StatusChip(label: tr('باطل'), color: AppColors.danger)
                      else
                        TextButton.icon(
                          onPressed: () =>
                              printCertificate(row: r, head: widget.head),
                          icon: const Icon(Icons.print_rounded, size: 16),
                          label: Text(
                            tr('چاپ'),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      if (canVoid && !r.isVoid)
                        RowMenu(
                          items: [
                            (
                              key: 'void',
                              label: tr('باطلول'),
                              icon: Icons.block_rounded,
                              danger: true,
                            ),
                          ],
                          onSelected: (_) async {
                            final ok = await confirmDialog(
                              context,
                              title: tr('سند باطل شي؟'),
                              detail: tr(
                                'ګڼه {0} به په دفتر کې پاتې شي، خو «باطل» پرې لیکل کېږي. بېرته نه ګرځي.',
                                [l.num(r.cert.serialNo)],
                              ),
                              yes: tr('هو، باطل يې کړه'),
                            );
                            if (ok) {
                              await _repo.voidCertificate(
                                r.cert.id,
                                by: widget.session.actor,
                              );
                            }
                          },
                        ),
                    ],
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

/// د نوي سند جوړول — د شاګرد پروفایل يې هم کاروي.
class CertificateDialog extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Letterhead head;
  final CertificateKind? kind;
  final PersonHit? student;
  const CertificateDialog({
    super.key,
    required this.db,
    required this.session,
    required this.head,
    this.kind,
    this.student,
  });

  @override
  State<CertificateDialog> createState() => _CertificateDialogState();
}

class _CertificateDialogState extends State<CertificateDialog> {
  late final _repo = CertificateRepository(widget.db);
  late PersonHit? _who = widget.student;
  late CertificateKind _kind = widget.kind ?? CertificateKind.enrolment;
  final _body = TextEditingController();
  final _to = TextEditingController();
  CertificateFacts? _facts;
  bool _touched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_who != null) _draft();
  }

  @override
  void dispose() {
    _body.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _draft() async {
    final who = _who;
    if (who == null) {
      setState(() {
        _facts = null;
        _body.clear();
      });
      return;
    }
    final f = await _repo.facts(who.id);
    if (!mounted || f == null) return;
    setState(() {
      _facts = f;
      _touched = false;
      _body.text = CertificateRepository.draftBody(
        _kind,
        f,
        schoolName: widget.head.name,
      );
    });
  }

  Future<void> _save() async {
    if (_who == null) return setState(() => _error = tr('شاګرد وټاکئ.'));
    if (_body.text.trim().isEmpty) {
      return setState(() => _error = tr('د سند متن تش دی.'));
    }
    final c = await _repo.issue(
      studentId: _who!.id,
      kind: _kind,
      body: _body.text,
      recipient: _to.text,
      by: widget.session.actor,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    await printCertificate(
      row: CertificateRow(
        cert: c,
        studentName: _facts!.fullName,
        fatherName: _facts!.student.fatherName,
      ),
      head: widget.head,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final warn =
        _facts != null &&
            _kind == CertificateKind.hifz &&
            _facts!.hifzParas == 0
        ? tr('د دې شاګرد په حفظ کې لا هېڅ پاره نه ده بشپړه شوې.')
        : _facts != null &&
              _kind == CertificateKind.character &&
              _facts!.violations > 0
        ? tr('دا شاګرد {0} منځنۍ یا جدي سرغړونې لري.', [
            l.num(_facts!.violations),
          ])
        : null;
    return AppDialog(
      icon: Icons.workspace_premium_rounded,
      color: certificateLook(_kind).$1,
      title: tr('نوی سند'),
      hint: tr('متن له دوسیې پخپله جوړېږي؛ که غواړئ سم يې کړئ.'),
      width: 640,
      saveLabel: tr('ثبت او چاپ'),
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('شاګرد'),
            required: true,
            child: PersonPicker(
              db: widget.db,
              value: _who,
              autofocus: _who == null,
              onChanged: (v) {
                _who = v;
                _draft();
              },
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('کوم سند؟'),
            help: _kind.hint,
            child: ChipChoice<CertificateKind>(
              value: _kind,
              onChanged: (k) {
                setState(() => _kind = k);
                _draft();
              },
              options: [
                for (final k in CertificateKind.values)
                  (
                    value: k,
                    label: k.label,
                    color: certificateLook(k).$1,
                    icon: certificateLook(k).$2,
                  ),
              ],
            ),
          ),
          if (warn != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 17,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      warn,
                      style: TextStyle(fontSize: 12.5, color: p.inkSoft),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('چا ته (اختیاري)'),
            child: TextBox(
              controller: _to,
              hint: tr('لکه: د پوهنې محترم ریاست ته'),
            ),
          ),
          const SizedBox(height: 16),
          LabeledField(
            label: tr('متن'),
            child: TextBox(
              controller: _body,
              lines: 7,
              hint: tr('لومړی شاګرد وټاکئ…'),
              onChanged: (_) {
                if (!_touched) setState(() => _touched = true);
              },
            ),
          ),
          if (_touched)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _draft,
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: Text(tr('اصلي متن بېرته راوړه')),
              ),
            ),
        ],
      ),
    );
  }
}
