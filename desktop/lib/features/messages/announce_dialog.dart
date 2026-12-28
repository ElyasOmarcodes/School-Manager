import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/form_kit.dart';
import '../../data/repositories/message_repository.dart';
import '../../link/homes.dart';
import '../../widgets/filter_bar.dart';

/// **اعلان** — «سبا رخصتي ده»، «غونډه د پنجشنبې په ورځ». ټولو کورونو یا یوه
/// ټولګي ته؛ هر کور يې یو ځل اخلي، که څه هم درې ماشومان ولري.
class AnnounceDialog extends StatefulWidget {
  final MessageRepository messages;
  final int byUserId;
  final DateTime Function() now;
  const AnnounceDialog({
    super.key,
    required this.messages,
    required this.byUserId,
    required this.now,
  });

  @override
  State<AnnounceDialog> createState() => _AnnounceDialogState();
}

class _AnnounceDialogState extends State<AnnounceDialog> {
  final _text = TextEditingController();
  List<Home> _homes = const [];
  int? _section;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    HomeRepository(widget.messages.db).list(now: widget.now()).then((h) {
      if (mounted) setState(() => _homes = h);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final r = await widget.messages.announce(
      body: _text.text.trim(),
      sectionId: _section,
      byUserId: widget.byUserId,
      now: widget.now(),
    );
    if (mounted) Navigator.of(context).pop(r);
  }

  @override
  Widget build(BuildContext context) {
    final locale = S.of(context).locale;
    final p = context.palette;
    final to = [
      for (final h in _homes)
        if (_section == null || h.children.any((c) => c.sectionId == _section))
          h,
    ];
    final app = to.where((h) => h.phones > 0).length;
    final classes = <int, String>{
      for (final h in _homes)
        for (final c in h.children)
          if (c.sectionId != null) c.sectionId!: c.className ?? '',
    };
    return AppDialog(
      icon: Icons.campaign_rounded,
      color: AppColors.modMessages,
      title: tr('نوی اعلان'),
      hint: tr('د کورونو تلیفونونو ته سمدلاسه رسېږي.'),
      saveLabel: tr('ولېږه'),
      busy: _busy,
      onSave: _text.text.trim().isEmpty || app == 0 ? null : _send,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('چا ته؟'),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox(
                width: 260,
                child: QuickFilter<int>(
                  label: tr('ټولو کورونو ته'),
                  expand: true,
                  value: _section,
                  options: [
                    for (final e in classes.entries)
                      (value: e.key, label: e.value),
                  ],
                  onChanged: (v) => setState(() => _section = v),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('متن'),
            required: true,
            child: TextBox(
              controller: _text,
              lines: 5,
              autofocus: true,
              hint: tr('لکه: سبا د واورې له امله رخصتي ده.'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                app == to.length
                    ? Icons.check_circle_rounded
                    : Icons.info_outline_rounded,
                size: 16,
                color: app == 0 ? AppColors.warning : AppColors.success,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  app == 0
                      ? tr(
                          'تر اوسه هېڅ کور اپ نه لري — لومړی يې په «والدین او موبایل» کې ونښلوئ.',
                        )
                      : tr('{0} کورونو ته رسېږي (له {1} څخه).', [
                          locale.grouped(app),
                          locale.grouped(to.length),
                        ]),
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.7,
                    color: p.inkSoft,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
