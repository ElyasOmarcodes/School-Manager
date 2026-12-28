import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';
import '../shared/month.dart';

String leaveType(String t) => switch (t) {
  'sick' => tr('ناروغي'),
  'family' => tr('کورنۍ چاره'),
  'travel' => tr('سفر'),
  'official' => tr('رسمي'),
  _ => tr('بل'),
};

String leaveStatus(String s) => switch (s) {
  'approved' => tr('ومنل شوه'),
  'rejected' => tr('ونه منل شوه'),
  _ => tr('د ځواب په تمه'),
};

/// د رخصتۍ غوښتنې — زړې او نوې.
class LeavePage extends StatelessWidget {
  final PhoneLink link;
  const LeavePage({super.key, required this.link});

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final p = context.pal;
    final kids = link.children;
    String nameOf(Object? id) =>
        kids.where((c) => c.id == id).firstOrNull?.name ?? '';
    final going = e.waiting(link, 'leave.new').toList();
    final cancel = {
      for (final q in e.waiting(link, 'leave.cancel')) q.body['id'],
    };
    final list = link.leaves.where((l) => !cancel.contains(l.id)).toList();
    return PageFrame(
      title: tr('د رخصتۍ غوښتنې'),
      list: true,
      bottom: FilledButton.icon(
        onPressed: link.revoked ? null : () => newLeave(context, link),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('نوې غوښتنه')),
      ),
      child: Pull(
        link: link,
        children: [
          if (going.isEmpty && list.isEmpty)
            Nothing(
              Icons.event_available_rounded,
              tr('لا هېڅ غوښتنه نشته'),
              text: tr(
                'که ستاسو ماشوم ناروغ وي یا سفر ته ځئ، له همدې ځایه ښوونځي ته خبر ورکړئ.',
              ),
            ),
          // لا د ښوونځي کمپیوټر ته نه دي رسېدلي — کارن يې ویني.
          for (final q in going)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Box(
                child: Row(
                  children: [
                    const IconMark(Icons.outbox_rounded, M.info),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${nameOf(q.body['child'])} · '
                            '${leaveType('${q.body['type']}')}',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: p.ink,
                            ),
                          ),
                          Text(
                            q.sent
                                ? tr(
                                    'ولېږل شوه — د ښوونځي کمپیوټر يې لا نه ده لیدلې',
                                  )
                                : tr('کله چې انټرنټ راشي، پخپله ځي'),
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.6,
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          for (final l in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Box(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${nameOf(l.child)} · ${leaveType(l.type)}',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: p.ink,
                            ),
                          ),
                        ),
                        Pill(
                          leaveStatus(l.status),
                          color: l.status.statusColor,
                          icon: l.status.statusIcon,
                        ),
                      ],
                    ),
                    Text(
                      '${dateRange(l.from, l.to)} · '
                      '${tr('{0} {0|ورځ|ورځې}', [l.days])}',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.8,
                        color: p.muted,
                      ),
                    ),
                    if (l.text != null)
                      Text(
                        l.text!,
                        textDirection: directionOf(l.text!),
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.8,
                          color: p.inkSoft,
                        ),
                      ),
                    if (l.note != null)
                      Text(
                        tr('د ښوونځي ځواب: {0}', [l.note]),
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.8,
                          color: l.status.statusColor,
                        ),
                      ),
                    if (l.status == 'pending' && l.via == 'parent_app')
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: () => _cancel(context, l),
                          child: Text(
                            tr('غوښتنه لغوه کړئ'),
                            style: const TextStyle(color: M.danger),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _cancel(BuildContext context, Leave l) async {
    final e = Engine.read(context);
    if (await confirm(
      context,
      title: tr('غوښتنه لغوه شي؟'),
      text: dateRange(l.from, l.to),
      yes: tr('هو، لغوه يې کړئ'),
      danger: true,
    )) {
      await e.ask(link, 'leave.cancel', {'id': l.id});
    }
  }
}

Future<void> newLeave(BuildContext context, PhoneLink link, {Child? child}) =>
    push(context, NewLeavePage(link: link, child: child));

class NewLeavePage extends StatefulWidget {
  final PhoneLink link;
  final Child? child;
  const NewLeavePage({super.key, required this.link, this.child});

  @override
  State<NewLeavePage> createState() => _NewLeavePageState();
}

class _NewLeavePageState extends State<NewLeavePage> {
  late Child? _child = widget.child ?? Engine.read(context).child;
  String _type = 'sick';
  late DateTimeRange _range = () {
    final t = dayOf(Engine.read(context).now());
    return DateTimeRange(start: t, end: t);
  }();
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final e = Engine.read(context);
    final nav = Navigator.of(context);
    say(
      context,
      tr('غوښتنه ثبت شوه. کله چې ځواب راشي، خبر به درکړو.'),
      good: true,
    );
    nav.pop();
    await e.ask(widget.link, 'leave.new', {
      'child': _child!.id,
      'type': _type,
      'from': isoOf(_range.start),
      'to': isoOf(_range.end),
      if (_text.text.trim().isNotEmpty) 'text': _text.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = dayOf(Engine.of(context).now());
    final kids = widget.link.children;
    final days = _range.end.difference(_range.start).inHours ~/ 24 + 1;
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    bool one(DateTime d) => _range.start == d && _range.end == d;
    return PageFrame(
      title: tr('د رخصتۍ غوښتنه'),
      bottom: FilledButton.icon(
        onPressed: _child == null ? null : _send,
        icon: const Icon(Icons.send_rounded, size: 20),
        label: Text(tr('ښوونځي ته يې ولېږئ')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (kids.length > 1) ...[
            Heading(tr('کوم ماشوم؟')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in kids)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: _child?.id == c.id,
                    onSelected: (_) => setState(() => _child = c),
                  ),
              ],
            ),
          ],
          Heading(tr('ولې؟')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in ['sick', 'family', 'travel', 'other'])
                ChoiceChip(
                  label: Text(leaveType(t)),
                  selected: _type == t,
                  onSelected: (_) => setState(() => _type = t),
                ),
            ],
          ),
          Heading(tr('کله؟')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(tr('نن')),
                selected: one(now),
                onSelected: (_) => setState(
                  () => _range = DateTimeRange(start: now, end: now),
                ),
              ),
              ChoiceChip(
                label: Text(tr('سبا')),
                selected: one(tomorrow),
                onSelected: (_) => setState(
                  () => _range = DateTimeRange(start: tomorrow, end: tomorrow),
                ),
              ),
              ChoiceChip(
                avatar: const Icon(Icons.calendar_month_rounded, size: 18),
                label: Text(tr('نورې ورځې')),
                selected: !one(now) && !one(tomorrow),
                onSelected: (_) async {
                  final r = await pickRange(
                    context,
                    today: now,
                    initial: _range,
                  );
                  if (r != null) setState(() => _range = r);
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${dateRange(_range.start, _range.end)} · '
            '${tr('{0} {0|ورځ|ورځې}', [days])}',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          Heading(tr('توضیح (اختیاري)')),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            maxLength: 500,
            decoration: InputDecoration(
              hintText: tr('لکه: تبه لري، ډاکټر ته يې بیایو.'),
              counterText: '',
            ),
          ),
        ],
      ),
    );
  }
}
