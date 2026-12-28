import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/live_reload.dart';
import '../../data/db/database.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/exam_repository.dart';
import '../../data/repositories/paper_repository.dart';
import '../../data/repositories/user_repository.dart';
import '../../widgets/data_table_view.dart';
import '../../widgets/filter_bar.dart';
import '../auth/auth_service.dart';
import 'paper_editor.dart';
import 'paper_print.dart';
import '../../core/l10n/tr.dart';

/// **سوالیه پاڼې** — جوړول، ساتل، بیا کارول، چاپول.
class QuestionPapersPage extends StatefulWidget {
  final AppDatabase db;
  final Session session;
  final Letterhead head;
  const QuestionPapersPage({
    super.key,
    required this.db,
    required this.session,
    required this.head,
  });

  @override
  State<QuestionPapersPage> createState() => _QuestionPapersPageState();
}

class _QuestionPapersPageState extends State<QuestionPapersPage>
    with LiveReload<QuestionPapersPage> {
  late final _repo = PaperRepository(widget.db);
  final _search = TextEditingController();
  List<PaperRow>? _rows;
  List<Grade> _grades = const [];
  List<Exam> _exams = const [];
  int? _grade;
  int? _exam;
  PaperRow? _editing;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
    watchTables(widget.db, [
      widget.db.questionPapers,
      widget.db.subjects,
      widget.db.exams,
    ], _load);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await _repo.list(
      gradeId: _grade,
      examId: _exam,
      query: _search.text,
    );
    final g = await AcademicRepository(widget.db).grades();
    final e = await ExamRepository(widget.db).list();
    if (mounted) {
      setState(() {
        _rows = rows;
        _grades = g;
        _exams = [for (final x in e) x.exam];
      });
    }
  }

  /// د ځوابیه ورقو شمېر او بڼه د بل ځل لپاره پاتې کېږي.
  Future<void> _print(PaperRow r) async {
    final o = await showPaperPrint(context, row: r, head: widget.head);
    if (o == null || !widget.session.can('exams', Perm.edit)) return;
    await _repo.saveOptions(r.paper.id, o);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const Center(child: CircularProgressIndicator());
    if (_creating || _editing != null) {
      return PaperEditor(
        db: widget.db,
        session: widget.session,
        head: widget.head,
        row: _editing,
        grades: _grades,
        exams: _exams,
        onBack: () {
          setState(() {
            _creating = false;
            _editing = null;
          });
          _load();
        },
      );
    }

    final l = S.of(context).locale;
    final p = context.palette;
    final canAdd = widget.session.can('exams', Perm.create);
    final canEdit = widget.session.can('exams', Perm.edit);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilterBar(
            searchController: _search,
            onSearchChanged: (_) => _load(),
            searchHint: tr('د پاڼې یا کتاب نوم…'),
            primary: [
              QuickFilter<int>(
                label: tr('ټول ټولګي'),
                icon: Icons.meeting_room_rounded,
                value: _grade,
                options: [
                  for (final g in _grades) (value: g.id, label: g.name),
                ],
                onChanged: (v) {
                  _grade = v;
                  _load();
                },
              ),
              QuickFilter<int>(
                label: tr('ټولې ازموینې'),
                icon: Icons.assignment_rounded,
                value: _exam,
                options: [for (final e in _exams) (value: e.id, label: e.name)],
                onChanged: (v) {
                  _exam = v;
                  _load();
                },
              ),
            ],
            countLabel: tr('{0} پاڼې', [l.num(rows.length)]),
            actions: [
              if (canAdd)
                FilledButton.icon(
                  onPressed: () => setState(() => _creating = true),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(tr('نوې پاڼه')),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: DataTableView<PaperRow>(
              rows: rows,
              emptyIcon: Icons.description_rounded,
              emptyTitle: tr('لا هېڅ سوالیه پاڼه نشته'),
              emptyHint: tr(
                'یوه پاڼه جوړه کړئ — راتلونکی کال يې په یوه کېکاږلو بیا کاروئ.',
              ),
              onRowTap: canEdit ? (r) => setState(() => _editing = r) : null,
              columns: [
                TableColumn(
                  title: trAs('ازموینه', 'پاڼه'),
                  flex: 4,
                  cell: (_, r) => TwoLine(l.num(r.paper.title), r.examName),
                ),
                TableColumn(
                  title: tr('ټولګی او کتاب'),
                  flex: 3,
                  cell: (_, r) =>
                      TwoLine(r.gradeName ?? tr('هر ټولګی'), r.subjectName),
                ),
                TableColumn(
                  title: tr('پوښتنې'),
                  width: 90,
                  cell: (_, r) => Text(
                    l.num(r.questions.length),
                    style: TextStyle(fontSize: 13, color: p.inkSoft),
                  ),
                ),
                TableColumn(
                  title: tr('نمرې'),
                  width: 130,
                  cell: (_, r) => Row(
                    children: [
                      Text(
                        '${l.num(r.total)} / ${l.num(r.paper.fullMark)}',
                        style: TextStyle(fontSize: 13, color: p.inkSoft),
                      ),
                      if (!r.balanced) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: tr(
                            'د پوښتنو نمرې له بشپړې نمرې سره نه برابرېږي',
                          ),
                          child: const Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                TableColumn(
                  title: tr('حالت'),
                  width: 90,
                  cell: (_, r) => StatusChip(
                    label: r.paper.status == 'ready'
                        ? trAs('پاڼه', 'تیاره')
                        : tr('مسوده'),
                    color: r.paper.status == 'ready'
                        ? AppColors.success
                        : AppColors.modSettings,
                  ),
                ),
                TableColumn(
                  title: tr('وروستی بدلون'),
                  flex: 2,
                  cell: (_, r) => Text(
                    context.cal.long(r.paper.updatedAt),
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                ),
                TableColumn(
                  title: '',
                  width: 130,
                  cell: (_, r) => Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () => _print(r),
                        icon: const Icon(Icons.print_rounded, size: 16),
                        label: Text(
                          tr('چاپ'),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      if (canEdit)
                        RowMenu(
                          items: [
                            (
                              key: 'edit',
                              label: tr('سمول'),
                              icon: Icons.edit_rounded,
                              danger: false,
                            ),
                            (
                              key: 'copy',
                              label: tr('کاپي جوړول'),
                              icon: Icons.copy_rounded,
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
                            switch (k) {
                              case 'edit':
                                setState(() => _editing = r);
                              case 'copy':
                                await _repo.duplicate(
                                  r.paper.id,
                                  by: widget.session.actor,
                                );
                              case 'delete':
                                final ok = await confirmDialog(
                                  context,
                                  title: tr('«{0}» ړنګه شي؟', [r.paper.title]),
                                  detail: tr('ټولې پوښتنې يې هم ورسره ځي.'),
                                  yes: tr('ړنګه يې کړه'),
                                );
                                if (ok) {
                                  await _repo.remove(
                                    r.paper.id,
                                    by: widget.session.actor,
                                  );
                                }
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
