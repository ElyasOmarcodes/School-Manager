import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/panel.dart';
import '../../data/repositories/paper_repository.dart';
import 'paper_pdf.dart';
import '../../core/l10n/tr.dart';

/// **چاپ او کتنه په یوه کړکۍ کې.** کارن هغه پاڼې ویني چې چاپېږي — نه
/// ورته یو څه، هماغه PDF — او ټاکي چې څه غواړي: سوالیه پاڼه، ځوابیه
/// ورقه (څو پاڼې)، د استاد کیلي.
///
/// بېرته راګرځي: د چاپ نوې بڼه (د ځوابیه ورقو شمېر…)، چې له پاڼې سره
/// وساتل شي.
Future<PaperOptions?> showPaperPrint(
  BuildContext context, {
  required PaperRow row,
  required Letterhead head,
}) => showDialog<PaperOptions>(
  context: context,
  builder: (_) => PaperPrintDialog(row: row, head: head),
);

class PaperPrintDialog extends StatefulWidget {
  final PaperRow row;
  final Letterhead head;
  const PaperPrintDialog({super.key, required this.row, required this.head});

  @override
  State<PaperPrintDialog> createState() => _PaperPrintDialogState();
}

class _PaperPrintDialogState extends State<PaperPrintDialog> {
  late PaperOptions _o = widget.row.doc.options;
  bool _paper = true;
  late bool _sheet = widget.row.doc.needsSheet;
  bool _key = false;

  Uint8List? _bytes;
  List<ui.Image> _pages = const [];
  bool _busy = true;

  /// د کتنې انځور نشته (زوړ چاپګر، بې pdfium) — چاپ لا هم کار کوي.
  bool _noPreview = false;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _render();
  }

  @override
  void dispose() {
    _turn = -1;
    for (final p in _pages) {
      p.dispose();
    }
    super.dispose();
  }

  bool get _any => _paper || _sheet || _key;

  Future<void> _render() async {
    final turn = ++_turn;
    setState(() => _busy = true);
    if (!_any) {
      setState(() {
        _bytes = null;
        _pages = const [];
        _busy = false;
      });
      return;
    }
    final bytes = await buildPaperJob(
      row: PaperRow(
        paper: widget.row.paper.copyWith(
          questionsJson: PaperDoc(widget.row.questions, _o).encode(),
        ),
        gradeName: widget.row.gradeName,
        subjectName: widget.row.subjectName,
        examName: widget.row.examName,
      ),
      head: widget.head,
      questions: _paper,
      sheets: _sheet ? _o.sheets : 0,
      key: _key,
    );
    if (!mounted || turn != _turn) return;
    final pages = <ui.Image>[];
    var failed = false;
    try {
      await for (final r in Printing.raster(bytes, dpi: 110)) {
        pages.add(await r.toImage());
      }
    } on Object {
      failed = true;
    }
    if (!mounted || turn != _turn) {
      for (final p in pages) {
        p.dispose();
      }
      return;
    }
    final old = _pages;
    setState(() {
      _bytes = bytes;
      _pages = pages;
      _noPreview = failed;
      _busy = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final p in old) {
        p.dispose();
      }
    });
  }

  void _set(VoidCallback f) {
    f();
    _render();
  }

  Future<void> _print() async {
    final b = _bytes;
    if (b == null) return;
    final nav = Navigator.of(context);
    await Printing.layoutPdf(onLayout: (_) async => b);
    if (mounted) nav.pop(_o);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = S.of(context).locale;
    final height = (MediaQuery.sizeOf(context).height - 300).clamp(
      320.0,
      760.0,
    );

    Widget row(
      bool value,
      String title,
      String sub,
      ValueChanged<bool> onChanged, {
      Widget? extra,
    }) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: value ? AppColors.modExams.withValues(alpha: 0.05) : null,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(
          color: value ? AppColors.modExams.withValues(alpha: 0.35) : p.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppTheme.radius),
              onTap: () => onChanged(!value),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Row(
                  children: [
                    IgnorePointer(
                      child: Checkbox(
                        value: value,
                        activeColor: AppColors.modExams,
                        visualDensity: VisualDensity.compact,
                        onChanged: (_) {},
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: TwoLine(title, sub)),
                  ],
                ),
              ),
            ),
          ),
          if (value && extra != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: extra,
            ),
        ],
      ),
    );

    return AppDialog(
      icon: Icons.print_rounded,
      color: AppColors.modExams,
      title: tr('چاپ'),
      hint: tr('هغه څه وټاکئ چې غواړئ — همدا پاڼې چاپېږي.'),
      width: 900,
      saveLabel: tr('چاپ يې کړه'),
      busy: _busy && _bytes == null,
      onSave: _bytes == null || _busy ? null : _print,
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 292,
              child: ListView(
                children: [
                  row(
                    _paper,
                    tr('سوالیه پاڼه'),
                    tr('{0} پوښتنې · {1} نمرې', [
                      l.num(widget.row.questions.length),
                      l.num(widget.row.total),
                    ]),
                    (v) => _set(() => _paper = v),
                  ),
                  row(
                    _sheet,
                    tr('ځوابیه ورقه'),
                    tr('سپینه پاڼه چې شاګرد پرې ځواب لیکي'),
                    (v) => _set(() => _sheet = v),
                    extra: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr('د هر شاګرد پاڼې'),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: p.inkSoft,
                                ),
                              ),
                            ),
                            Stepper2(
                              value: _o.sheets,
                              min: 1,
                              max: 20,
                              onChanged: (v) =>
                                  _set(() => _o = _o.copyWith(sheets: v)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ChipChoice<bool>(
                          dense: true,
                          value: _o.dotted,
                          options: [
                            (
                              value: true,
                              label: tr('نقطه‌يي کرښې'),
                              color: AppColors.modExams,
                              icon: Icons.more_horiz_rounded,
                            ),
                            (
                              value: false,
                              label: tr('بې کرښو'),
                              color: AppColors.modExams,
                              icon: Icons.crop_portrait_rounded,
                            ),
                          ],
                          onChanged: (v) =>
                              _set(() => _o = _o.copyWith(dotted: v)),
                        ),
                      ],
                    ),
                  ),
                  row(
                    _key,
                    tr('د ځوابونو کیلي'),
                    tr('یوازې د استاد لپاره — سم ځوابونه'),
                    (v) => _set(() => _key = v),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(child: _preview(p, l)),
          ],
        ),
      ),
    );
  }

  Widget _preview(AppPalette p, AppLocale l) => Container(
    decoration: BoxDecoration(
      color: p.surfaceAlt,
      borderRadius: BorderRadius.circular(AppTheme.radius),
      border: Border.all(color: p.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        if (!_any)
          EmptyState(
            icon: Icons.print_disabled_rounded,
            text: tr('لږ تر لږه یو شی وټاکئ.'),
          )
        else if (_noPreview)
          EmptyState(
            icon: Icons.image_not_supported_rounded,
            text: tr('کتنه پر دې کمپیوټر نشته — خو چاپ کار کوي.'),
          )
        else
          ListView.separated(
            padding: const EdgeInsets.all(18),
            itemCount: _pages.length,
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (_, i) => Column(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: AspectRatio(
                    aspectRatio: _pages[i].width / _pages[i].height,
                    child: RawImage(image: _pages[i], fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${l.num(i + 1)} / ${l.num(_pages.length)}',
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ],
            ),
          ),
        if (_busy)
          const Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.modExams,
            ),
          ),
      ],
    ),
  );
}

/// «− ۲ +» — لږ شمېرې بې لیکلو.
class Stepper2 extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  const Stepper2({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 99,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: p.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: tr('کم'),
            visualDensity: VisualDensity.compact,
            onPressed: value <= min ? null : () => onChanged(value - 1),
            icon: const Icon(Icons.remove_rounded, size: 16),
          ),
          SizedBox(
            width: 26,
            child: Text(
              S.of(context).locale.num(value),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
          ),
          IconButton(
            tooltip: tr('ډېر'),
            visualDensity: VisualDensity.compact,
            onPressed: value >= max ? null : () => onChanged(value + 1),
            icon: const Icon(Icons.add_rounded, size: 16),
          ),
        ],
      ),
    );
  }
}
