import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../data/db/database.dart';
import '../../data/repositories/actor.dart';
import '../../data/repositories/event_repository.dart';
import '../../core/l10n/tr.dart';

/// د پېښې رنګ — په کلیز، لیست او ډاشبورډ کې یو شان.
Color eventColor(String kind) => switch (kind) {
  'meeting' => AppColors.modCalendar,
  'ceremony' => AppColors.modHifz,
  'activity' => AppColors.success,
  'deadline' => AppColors.danger,
  _ => AppColors.info,
};

IconData eventIcon(String kind) => switch (kind) {
  'meeting' => Icons.groups_rounded,
  'ceremony' => Icons.workspace_premium_rounded,
  'activity' => Icons.sports_soccer_rounded,
  'deadline' => Icons.flag_rounded,
  _ => Icons.event_rounded,
};

/// **پېښه جوړول یا سمول** — غونډه، مراسم، سیالي، وروستۍ نېټه.
///
/// رخصتي حاضري بندوي؛ پېښه يې نه بندوي — یوازې په کلیز او ډاشبورډ کې
/// یادونه کوي.
class EventDialog extends StatefulWidget {
  final EventRepository events;
  final Actor by;
  final CalendarEvent? existing;
  final DateTime date;

  const EventDialog({
    super.key,
    required this.events,
    required this.by,
    required this.date,
    this.existing,
  });

  @override
  State<EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<EventDialog> {
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _place = TextEditingController(text: widget.existing?.place);
  late final _note = TextEditingController(text: widget.existing?.note);
  late String _kind = widget.existing?.kind ?? 'meeting';
  late DateTime _date = widget.existing?.date ?? widget.date;
  late String? _time = widget.existing?.time;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final parts = (_time ?? '10:00').split(':').map(int.tryParse).toList();
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: parts.first ?? 10,
        minute: parts.length > 1 ? parts[1] ?? 0 : 0,
      ),
    );
    if (t == null) return;
    setState(
      () => _time =
          '${t.hour.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')}',
    );
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      return setState(() => _error = tr('د پېښې نوم ولیکئ.'));
    }
    setState(() => _busy = true);
    await widget.events.save(
      id: widget.existing?.id,
      title: _title.text,
      date: _date,
      kind: _kind,
      time: _time,
      place: _place.text,
      note: _note.text,
      by: widget.by,
    );
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _remove() async {
    final e = widget.existing!;
    final ok = await confirmDialog(
      context,
      title: tr('پېښه ړنګه شي؟'),
      detail: tr('«{0}» به له کلیز او ډاشبورډ څخه ولاړه شي.', [e.title]),
      yes: tr('هو، ړنګه يې کړه'),
    );
    if (!ok) return;
    await widget.events.remove(e.id, by: widget.by);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    return AppDialog(
      icon: eventIcon(_kind),
      color: eventColor(_kind),
      title: widget.existing == null ? tr('نوې پېښه') : tr('د پېښې سمون'),
      hint: tr('حاضري نه بندوي — په کلیز او ډاشبورډ کې یادونه کوي.'),
      error: _error,
      busy: _busy,
      onSave: _save,
      extraActions: [
        if (widget.existing != null)
          TextButton.icon(
            onPressed: _remove,
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            icon: const Icon(Icons.delete_outline_rounded, size: 17),
            label: Text(tr('ړنګول')),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: tr('د پېښې نوم'),
            required: true,
            child: TextBox(
              controller: _title,
              autofocus: true,
              hint: tr('لکه: د والدینو غونډه'),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('ډول'),
            child: ChipChoice<String>(
              value: _kind,
              onChanged: (v) => setState(() => _kind = v),
              options: [
                for (final k in eventKinds)
                  (
                    value: k.key,
                    label: k.label,
                    color: eventColor(k.key),
                    icon: eventIcon(k.key),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FieldRow(
            children: [
              LabeledField(
                label: tr('نېټه'),
                required: true,
                help: context.cal.weekday(_date),
                child: DateField(
                  value: _date,
                  onChanged: (d) => setState(() => _date = d),
                ),
              ),
              LabeledField(
                label: tr('ساعت (اختیاري)'),
                child: PickerBox(
                  icon: Icons.schedule_rounded,
                  text: _time == null ? null : l.num(_time!),
                  hint: tr('ټوله ورځ'),
                  onTap: _pickTime,
                  onClear: () => setState(() => _time = null),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('ځای (اختیاري)'),
            child: TextBox(controller: _place, hint: tr('لکه: لوی تالار')),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('یادونه (اختیاري)'),
            child: TextBox(controller: _note, lines: 2),
          ),
        ],
      ),
    );
  }
}
