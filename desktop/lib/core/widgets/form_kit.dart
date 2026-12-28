import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/db/database.dart';
import '../../data/repositories/people_search.dart';
import '../../widgets/data_table_view.dart';
import '../l10n/strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../utils/numerals.dart';
import '../../core/l10n/tr.dart';

// ═══════════════════════════════════════════════════════════
//  **د فورمو او ډیالوګونو یوه بڼه.**
//
//  هره نوې پاڼه له همدې ټوټو جوړېږي: یو سرلیک چې وايي دلته څه کېږي،
//  نومول شوي ډګرونه، تېروتنه د ډګر لاندې، او ښي/کیڼ یو شان تڼۍ.
//  کارن چې یو ډیالوګ زده کړي، ټول يې زده دي.
// ═══════════════════════════════════════════════════════════

/// یوه لنډه خبرتیا د پردې لاندې.
void showToast(
  BuildContext context,
  String text, {
  Color color = AppColors.success,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final m = ScaffoldMessenger.of(context);
  m.clearSnackBars();
  m.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 460,
      backgroundColor: color,
      content: Text(text),
      duration: Duration(seconds: actionLabel == null ? 4 : 7),
      action: actionLabel == null
          ? null
          : SnackBarAction(
              label: actionLabel,
              textColor: Colors.white,
              onPressed: onAction ?? () {},
            ),
    ),
  );
}

/// **معیاري ډیالوګ.**
class AppDialog extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;

  /// یوه جمله چې وايي دا کړکۍ څه کوي.
  final String? hint;
  final Widget child;
  final double width;
  final String? saveLabel;

  /// `null` = تڼۍ بنده ده (لا نیمګړی).
  final VoidCallback? onSave;
  final bool busy;
  final List<Widget> extraActions;
  final String? error;

  /// یوازې د کتلو کړکۍ (تاریخچه…) — «ثبت» نشته، یوازې «وتړه».
  final bool viewOnly;

  const AppDialog({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.color = AppColors.primary,
    this.hint,
    this.width = 520,
    this.saveLabel,
    this.onSave,
    this.busy = false,
    this.extraActions = const [],
    this.error,
    this.viewOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dialog(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, size: 19, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                        if (hint != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              hint!,
                              style: TextStyle(fontSize: 12, color: p.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('بندول'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.line),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: child,
              ),
            ),
            if (error != null)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        error!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Divider(height: 1, color: p.line),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Row(
                children: [
                  ...extraActions,
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(viewOnly ? trAs('کړکۍ', 'وتړه') : tr('لغوه')),
                  ),
                  if (!viewOnly) const SizedBox(width: 10),
                  if (!viewOnly)
                    FilledButton(
                      onPressed: busy ? null : onSave,
                      child: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(saveLabel ?? tr('ثبت')),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// **پوښتنه مخکې له دې چې یو څه ولاړ شي.** [detail] باید ووايي چې
/// *څه پېښېږي*، نه یوازې «ډاډه یاست؟».
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String detail,
  String? yes,
  bool danger = true,
  IconData icon = Icons.help_outline_rounded,
}) async {
  final p = context.palette;
  final c = danger ? AppColors.danger : AppColors.primary;
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: p.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          ),
          icon: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: c, size: 23),
          ),
          title: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: p.ink,
            ),
          ),
          content: SizedBox(
            width: 360,
            child: Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.7, color: p.inkSoft),
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(tr('نه، پرېږده')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: c),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(yes ?? tr('هو')),
            ),
          ],
        ),
      ) ??
      false;
}

/// د فورمې یو ډګر: سرلیک پورته، ډګر لاندې.
class LabeledField extends StatelessWidget {
  final String label;
  final bool required;
  final String? help;
  final Widget child;

  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.required = false,
    this.help,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2, bottom: 6),
          child: Text.rich(
            TextSpan(
              text: label,
              children: [
                if (required)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: AppColors.danger),
                  ),
              ],
            ),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: p.inkSoft,
            ),
          ),
        ),
        child,
        if (help != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 2, top: 5),
            child: Text(
              help!,
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
          ),
      ],
    );
  }
}

/// څو ډګرونه یو د بل تر څنګ، برابر پلنوالی.
class FieldRow extends StatelessWidget {
  final List<Widget> children;
  final List<int>? flex;
  const FieldRow({super.key, required this.children, this.flex});

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(width: 12),
        Expanded(flex: flex?[i] ?? 1, child: children[i]),
      ],
    ],
  );
}

/// ساده متن ډګر د [LabeledField] دننه.
class TextBox extends StatelessWidget {
  final TextEditingController controller;
  final String? hint;
  final int lines;
  final bool number;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final String? suffix;
  final IconData? icon;

  const TextBox({
    super.key,
    required this.controller,
    this.hint,
    this.lines = 1,
    this.number = false,
    this.autofocus = false,
    this.onChanged,
    this.suffix,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    minLines: lines,
    maxLines: lines,
    keyboardType: number ? TextInputType.number : null,
    onChanged: onChanged,
    decoration: InputDecoration(
      hintText: hint,
      suffixText: suffix,
      prefixIcon: icon == null ? null : Icon(icon, size: 17),
      isDense: true,
    ),
  );
}

/// ختیځې یا لاتیني شمېرې → `int`. تش = `null`.
int? parseInt(String text) {
  final t = Numerals.toLatin(text).replaceAll(RegExp(r'[^0-9-]'), '');
  return t.isEmpty ? null : int.tryParse(t);
}

double? parseNum(String text) =>
    double.tryParse(Numerals.toLatin(text).trim().replaceAll('٫', '.'));

/// د څو ټاکنو چیپونه — ډول، درجه، دلیل…
class ChipChoice<T> extends StatelessWidget {
  final List<({T value, String label, Color? color, IconData? icon})> options;
  final T? value;
  final ValueChanged<T> onChanged;
  final bool dense;

  const ChipChoice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final o in options)
          () {
            final on = o.value == value;
            final c = o.color ?? AppColors.primary;
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => onChanged(o.value),
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  padding: EdgeInsets.symmetric(
                    horizontal: dense ? 10 : 13,
                    vertical: dense ? 6 : 9,
                  ),
                  decoration: BoxDecoration(
                    color: on ? c.withValues(alpha: 0.13) : p.surfaceAlt,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: on ? c.withValues(alpha: 0.65) : p.line,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (o.icon != null) ...[
                        Icon(o.icon, size: 14, color: on ? c : p.muted),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        o.label,
                        style: TextStyle(
                          fontSize: dense ? 11.5 : 12.5,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: on ? c : p.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// **د شمېرو کارت** — یو عدد، یو نوم، یو رنګ. که [onTap] ولري، د
/// هماغه شمېر لیست ته ځي.
class StatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final String? note;
  final bool selected;
  final VoidCallback? onTap;

  const StatTile({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.note,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.08) : p.surface,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.6) : p.line,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                    if (note != null)
                      Text(
                        note!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// د شمېرو د کارتونو یوه برابره کرښه.
class StatRow extends StatelessWidget {
  final List<Widget> children;
  const StatRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      // په تنګ ځای کې دوه کرښې — نه پرې شوي نومونه.
      final per = c.maxWidth / children.length < 170
          ? (children.length / 2).ceil()
          : children.length;
      // د یوې کرښې ټول کارتونه **یو لوړوالی** لري — که یو يې درې کرښې
      // متن ولري او بل دوه، بې‌ترتیبه ښکاري.
      return Column(
        children: [
          for (var i = 0; i < children.length; i += per) ...[
            if (i > 0) const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + per; j++) ...[
                    if (j > i) const SizedBox(width: 12),
                    Expanded(
                      child: j < children.length
                          ? children[j]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// **یو کس ومومئ** — نوم، د پلار نوم، نمبر یا تلیفون.
///
/// د کتابتون امانت، یادښت، سند، حفظ — ټول همدا کاروي.
class PersonPicker extends StatefulWidget {
  final AppDatabase db;
  final Set<String> kinds;
  final PersonHit? value;
  final ValueChanged<PersonHit?> onChanged;
  final String? hint;
  final bool autofocus;

  const PersonPicker({
    super.key,
    required this.db,
    required this.value,
    required this.onChanged,
    this.kinds = const {'student'},
    this.hint,
    this.autofocus = false,
  });

  @override
  State<PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<PersonPicker> {
  final _c = TextEditingController();
  List<PersonHit> _hits = const [];
  bool _searched = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _search(String q) {
    _t?.cancel();
    if (q.trim().isEmpty) {
      setState(() {
        _hits = const [];
        _searched = false;
      });
      return;
    }
    _t = Timer(const Duration(milliseconds: 160), () async {
      final hits = await PeopleSearch(
        widget.db,
      ).find(q, kinds: widget.kinds, limit: 6);
      if (mounted) {
        setState(() {
          _hits = hits;
          _searched = true;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = widget.value;
    if (v != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            AvatarCell(name: v.name, photoPath: v.photoPath, size: 34),
            const SizedBox(width: 11),
            Expanded(child: _names(v, p)),
            TextButton(
              onPressed: () {
                _c.clear();
                _hits = const [];
                _searched = false;
                widget.onChanged(null);
              },
              child: Text(tr('بدلول')),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _c,
          autofocus: widget.autofocus,
          onChanged: _search,
          decoration: InputDecoration(
            hintText: widget.hint ?? tr('د شاګرد نوم، د پلار نوم یا نمبر…'),
            prefixIcon: const Icon(Icons.person_search_rounded, size: 18),
            isDense: true,
          ),
        ),
        if (_searched)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: p.line),
            ),
            child: _hits.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      tr('هېڅوک ونه موندل شو — بل نوم یا نمبر ولیکئ.'),
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  )
                : Column(
                    children: [
                      for (final h in _hits)
                        InkWell(
                          onTap: () => widget.onChanged(h),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                AvatarCell(
                                  name: h.name,
                                  photoPath: h.photoPath,
                                  size: 30,
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: _names(h, p)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
      ],
    );
  }

  Widget _names(PersonHit h, AppPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        h.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: p.ink,
        ),
      ),
      Text(
        '${h.detail} · ${S.of(context).locale.serial(h.code)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: p.muted),
      ),
    ],
  );
}

/// د کرښې د کارونو «⋮» منو — یو شان هر ځای.
class RowMenu extends StatelessWidget {
  final List<({String key, String label, IconData icon, bool danger})> items;
  final ValueChanged<String> onSelected;
  const RowMenu({super.key, required this.items, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<String>(
      tooltip: tr('نور کارونه'),
      onSelected: onSelected,
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.line),
      ),
      itemBuilder: (_) => [
        for (final i in items)
          PopupMenuItem(
            value: i.key,
            height: 40,
            child: Row(
              children: [
                Icon(
                  i.icon,
                  size: 16,
                  color: i.danger ? AppColors.danger : p.muted,
                ),
                const SizedBox(width: 10),
                Text(
                  i.label,
                  style: TextStyle(
                    fontSize: 13,
                    color: i.danger ? AppColors.danger : p.ink,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(Icons.more_vert_rounded, size: 18, color: p.muted),
      ),
    );
  }
}

/// د دوه کرښیزې خانې معیاري بڼه — نوم پورته، تفصیل لاندې.
class TwoLine extends StatelessWidget {
  final String title;
  final String? sub;
  final Color? color;
  const TwoLine(this.title, this.sub, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color ?? p.ink,
          ),
        ),
        if (sub != null && sub!.isNotEmpty)
          Text(
            sub!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: p.muted),
          ),
      ],
    );
  }
}

/// د کس خانه: انځور + نوم + تفصیل.
class PersonCell extends StatelessWidget {
  final String name;
  final String? detail;
  final String? photoPath;
  final Color color;
  const PersonCell({
    super.key,
    required this.name,
    this.detail,
    this.photoPath,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      AvatarCell(name: name, photoPath: photoPath, color: color, size: 34),
      const SizedBox(width: 10),
      Expanded(child: TwoLine(name, detail)),
    ],
  );
}

/// د پیسو بڼه — «۱۲٬۵۰۰ ؋».
String money(AppLocale l, int amount) => tr('{0} ؋', [l.grouped(amount)]);
