import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/engine.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../parent/calendar_page.dart';
import '../parent/leave_page.dart';
import '../parent/parent_shell.dart' show SchoolTitle;
import '../settings/settings_page.dart';
import '../shared/kit.dart';
import 'people_page.dart';
import 'send_page.dart';

/// **د مدیر اپ.** هماغه څلور کارونه چې مدیر يې له لرې غواړي: نن څنګه ده،
/// څوک نه دي راغلي، چا رخصتي غوښتې، او کور ته پیغام.
class BossShell extends StatefulWidget {
  final PhoneLink link;
  const BossShell({super.key, required this.link});

  @override
  State<BossShell> createState() => BossShellState();
}

class BossShellState extends State<BossShell> {
  int _tab = 0;

  void go(String page, [int? _]) {
    if (page == 'alerts') {
      push(context, AlertsPage(link: widget.link));
      return;
    }
    setState(
      () => _tab =
          const {'home': 0, 'absent': 1, 'leave': 2, 'messages': 3}[page] ?? 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final l = widget.link;
    final deciding = {
      for (final q in e.waiting(l, 'leave.decide')) q.body['id'],
    };
    final asks = l.leaves
        .where((x) => x.status == 'pending' && !deciding.contains(x.id))
        .length;
    final bell = e.unread(l);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: SchoolTitle(link: l),
        actions: [
          IconButton(
            tooltip: tr('خبرتیاوې'),
            onPressed: () => go('alerts'),
            icon: Badge(
              isLabelVisible: bell > 0,
              label: Text(num_(bell)),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          IconButton(
            tooltip: tr('تنظیمات'),
            onPressed: () => push(context, const SettingsPage()),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: !l.ready
          ? Pull(
              link: l,
              children: [
                if (l.revoked)
                  RevokedNote(onJoin: () => openJoin(context))
                else
                  Nothing(
                    Icons.mark_email_unread_rounded,
                    tr('نښلول شوی — معلومات په لار کې دي'),
                    text: tr(
                      'کله چې د ښوونځي کمپیوټر انټرنټ ته وصل شي، هر څه پخپله راځي. تاسو ته خبرتیا درکول کېږي.',
                    ),
                  ),
              ],
            )
          : IndexedStack(
              index: _tab,
              children: [
                _Today(link: l, go: go),
                _AbsentTab(link: l),
                _LeaveTab(link: l),
                _MessagesTab(link: l),
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.insights_outlined),
            selectedIcon: const Icon(Icons.insights_rounded),
            label: tr('نن'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_off_outlined),
            selectedIcon: const Icon(Icons.person_off_rounded),
            label: tr('غیرحاضر'),
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: asks > 0,
              label: Text(num_(asks)),
              child: const Icon(Icons.event_available_outlined),
            ),
            selectedIcon: const Icon(Icons.event_available_rounded),
            label: tr('رخصتي'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.campaign_outlined),
            selectedIcon: const Icon(Icons.campaign_rounded),
            label: tr('پیغامونه'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  نن
// ═══════════════════════════════════════════════════════════

class _Today extends StatelessWidget {
  final PhoneLink link;
  final void Function(String page) go;
  const _Today({required this.link, required this.go});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = Engine.of(context).now();
    final t = link.today;
    final fresh = t != null && dayOf(t.on) == dayOf(now);
    final cash = link.cash;
    final trend = link.trend;
    final coming = link.calendar
        .where((d) => !dayOf(d.to).isBefore(dayOf(now)))
        .take(2)
        .toList();
    final rate = t == null || t.marked == 0 ? null : t.here * 100 / t.marked;

    return Pull(
      link: link,
      children: [
        if (link.revoked)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: RevokedNote(onJoin: () => openJoin(context)),
          ),
        if (t != null)
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr('{0}، {1}', [weekdayName(t.on), dateLong(t.on)]),
                        style: TextStyle(fontSize: 13.5, color: p.muted),
                      ),
                    ),
                    if (!fresh) Pill(tr('پخوانی'), color: M.warning),
                  ],
                ),
                const SizedBox(height: 10),
                if (t.marked == 0)
                  Text(
                    t.holiday != null
                        ? tr('رخصتي: {0}', [t.holiday])
                        : t.weekend
                        ? tr('د اونۍ رخصتي ده')
                        : tr('د نن حاضري لا نه ده پیل شوې'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  )
                else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        num_(t.here),
                        style: TextStyle(
                          fontSize: 40,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            tr('له {0} شاګردانو حاضر', [t.total]),
                            style: TextStyle(fontSize: 14, color: p.inkSoft),
                          ),
                        ),
                      ),
                      if (rate != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            percent(rate.round()),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: M.success,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _Split(t),
                ],
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            _count(context, t?.absent, tr('غیرحاضر'), M.danger, 'absent'),
            const SizedBox(width: 8),
            _count(context, t?.late, tr('ناوخته'), M.warning, null),
            const SizedBox(width: 8),
            _count(context, t?.leave, tr('رخصت'), M.info, 'leave'),
          ],
        ),
        const SizedBox(height: 10),
        Lines([
          if (link.can('students'))
            Line(
              lead: const IconMark(Icons.search_rounded, M.primary),
              title: tr('شاګرد ولټوئ'),
              detail: tr('نوم، د پلار نوم، تلیفون — زنګ ووهئ'),
              trail: const Icon(Icons.chevron_right_rounded),
              onTap: () => push(context, PeoplePage(link: link)),
            ),
          if (t != null && t.staffAll > 0)
            Line(
              lead: const IconMark(Icons.badge_rounded, Color(0xFFDB2777)),
              title: tr('استادان او کارمندان'),
              detail: tr('{0} له {1} حاضر', [t.staffHere, t.staffAll]),
            ),
          if (cash != null)
            Line(
              lead: const IconMark(Icons.savings_rounded, M.success),
              title: tr('صندوق: {0} افغانۍ', [money(cash.balance)]),
              detail: tr('نن راغلي {0} · وتلي {1}', [
                money(cash.dayIn),
                money(cash.dayOut),
              ]),
            ),
        ]),
        if (trend.length > 1) ...[
          Heading(tr('د وروستیو ورځو حاضري')),
          Box(
            child: TrendBars(
              trend.length > 14 ? trend.sublist(trend.length - 14) : trend,
            ),
          ),
        ],
        if (t != null && t.classes.isNotEmpty) ...[
          Heading(tr('ټولګي')),
          Lines([for (final c in t.classes) _class(context, c)]),
        ],
        if (coming.isNotEmpty) ...[
          Heading(tr('راتلونکې ورځې')),
          Lines([for (final d in coming) CalLine(day: d, now: now)]),
        ],
      ],
    );
  }

  Widget _count(
    BuildContext context,
    int? n,
    String label,
    Color color,
    String? page,
  ) => Expanded(
    child: Box(
      onTap: page == null ? null : () => go(page),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          Text(
            num_(n ?? 0),
            style: TextStyle(
              fontSize: 22,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: (n ?? 0) == 0 ? context.pal.faint : color,
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 12.5, color: context.pal.muted),
          ),
        ],
      ),
    ),
  );

  Widget _class(BuildContext context, ClassToday c) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              c.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
          if (c.marked == 0)
            Text(
              tr('لا نه ده ثبت شوې'),
              style: TextStyle(fontSize: 12.5, color: p.faint),
            )
          else ...[
            if (c.absent > 0) ...[
              Pill(tr('{0} غیرحاضر', [c.absent]), color: M.danger),
              const SizedBox(width: 8),
            ],
            Text(
              '${num_(c.present)} / ${num_(c.total)}',
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 13.5, color: p.inkSoft),
            ),
          ],
        ],
      ),
    );
  }
}

/// حاضر / ناوخته / رخصت / غیرحاضر / لا نه ثبت شوي — یوه پټه.
class _Split extends StatelessWidget {
  final Today t;
  const _Split(this.t);

  @override
  Widget build(BuildContext context) {
    final parts = [
      (t.present, M.success),
      (t.late, M.warning),
      (t.leave, M.info),
      (t.absent, M.danger),
      ((t.total - t.marked).clamp(0, t.total), context.pal.line),
    ].where((x) => x.$1 > 0).toList();
    return SizedBox(
      height: 9,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in parts.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              flex: x.$1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: x.$2,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// د ورځو ستنې؛ ټک → هماغه ورځ په شمېرو.
class TrendBars extends StatefulWidget {
  final List<TrendDay> days;
  const TrendBars(this.days, {super.key});

  @override
  State<TrendBars> createState() => _TrendBarsState();
}

class _TrendBarsState extends State<TrendBars> {
  int? _on;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final i = (_on ?? widget.days.length - 1).clamp(0, widget.days.length - 1);
    final d = widget.days[i];
    final color = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${tr('{0}، {1}', [weekdayName(d.on), dateShort(d.on)])} · '
          '${percent(d.rate.round())} · '
          '${tr('{0} غیرحاضر', [d.absent])}',
          style: TextStyle(fontSize: 13, color: p.inkSoft),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 92,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (n, x) in widget.days.indexed)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _on = n),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height: (x.rate / 100 * 70).clamp(3, 70),
                            decoration: BoxDecoration(
                              color: n == i
                                  ? color
                                  : color.withValues(alpha: 0.3),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            child: Text(
                              num_(dayNumber(x.on)),
                              style: TextStyle(fontSize: 11, color: p.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  غیرحاضر — خبر ورکول، زنګ
// ═══════════════════════════════════════════════════════════

class _AbsentTab extends StatelessWidget {
  final PhoneLink link;
  const _AbsentTab({required this.link});

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final p = context.pal;
    final going = {
      for (final q in e.waiting(link, 'absent.notify'))
        ...(q.body['ids'] as List).cast<int>(),
    };
    final list = link.absent;
    final untold = [
      for (final a in list)
        if (!a.told && !going.contains(a.id)) a.id,
    ];
    final by = <String, List<Absent>>{};
    for (final a in list) {
      (by[a.klass ?? ''] ??= []).add(a);
    }
    return Pull(
      link: link,
      children: [
        if (list.isEmpty)
          Nothing(
            Icons.verified_rounded,
            tr('نن هېڅ غیرحاضر نشته'),
            text: tr('یا د نن حاضري لا نه ده ثبت شوې.'),
          )
        else if (link.can('messages.send')) ...[
          FilledButton.icon(
            onPressed: untold.isEmpty ? null : () => _tell(context, untold),
            icon: const Icon(Icons.send_rounded, size: 20),
            label: Text(
              untold.isEmpty
                  ? tr('ټولو کورونو ته خبر ورکړل شوی')
                  : tr('{0} کورونو ته خبر ورکړئ', [untold.length]),
            ),
          ),
        ],
        for (final c in by.entries) ...[
          Heading('${c.key} (${num_(c.value.length)})'),
          Lines([
            for (final a in c.value)
              Line(
                lead: Face(a.name, size: 40),
                title: a.name,
                detail: [
                  if (a.father != null) tr('ولد {0}', [a.father]),
                  if (a.month > 1) tr('په دې میاشت کې {0} ورځې', [a.month]),
                ].join(' · '),
                trail: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (a.told || going.contains(a.id))
                      Tooltip(
                        message: tr('کور ته خبر ورکړل شوی'),
                        child: Icon(
                          going.contains(a.id)
                              ? Icons.schedule_send_rounded
                              : Icons.mark_email_read_rounded,
                          size: 20,
                          color: p.faint,
                        ),
                      ),
                    if (a.phone != null)
                      IconButton(
                        tooltip: tr('زنګ ووهئ'),
                        onPressed: () => call(context, a.phone!),
                        icon: const Icon(Icons.call_rounded, color: M.success),
                      ),
                  ],
                ),
              ),
          ]),
        ],
      ],
    );
  }

  Future<void> _tell(BuildContext context, List<int> ids) async {
    final e = Engine.read(context);
    if (await confirm(
      context,
      title: tr('{0} کورونو ته خبر ورکړئ؟', [ids.length]),
      text: tr('د هر غیرحاضر شاګرد کور ته د ښوونځي ټاکلی پیغام ځي.'),
      yes: tr('هو، خبر يې کړئ'),
    )) {
      await e.ask(link, 'absent.notify', {
        'on': isoOf(link.today?.on ?? e.now()),
        'ids': ids,
      });
    }
  }
}

// ═══════════════════════════════════════════════════════════
//  د رخصتۍ غوښتنې — یو ټک، یوه پرېکړه
// ═══════════════════════════════════════════════════════════

class _LeaveTab extends StatelessWidget {
  final PhoneLink link;
  const _LeaveTab({required this.link});

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final p = context.pal;
    final made = {
      for (final q in e.waiting(link, 'leave.decide'))
        q.body['id']: q.body['yes'] == true ? 'approved' : 'rejected',
    };
    final open = <Leave>[], done = <Leave>[];
    for (final l in link.leaves) {
      (l.status == 'pending' && !made.containsKey(l.id) ? open : done).add(l);
    }
    Widget card(Leave l) {
      final status = made[l.id] ?? l.status;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Face(l.name ?? '', size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.name ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                        Text(
                          [
                            if (l.father != null) tr('ولد {0}', [l.father]),
                            ?l.klass,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  if (l.phone != null)
                    IconButton(
                      tooltip: tr('زنګ ووهئ'),
                      onPressed: () => call(context, l.phone!),
                      icon: const Icon(Icons.call_rounded, color: M.success),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${leaveType(l.type)} · ${dateRange(l.from, l.to)} · '
                '${tr('{0} {0|ورځ|ورځې}', [l.days])}',
                style: TextStyle(fontSize: 13.5, height: 1.7, color: p.inkSoft),
              ),
              if (l.text != null)
                Text(
                  '«${l.text}»',
                  textDirection: directionOf(l.text!),
                  style: TextStyle(fontSize: 13.5, height: 1.7, color: p.muted),
                ),
              const SizedBox(height: 10),
              if (status == 'pending' && link.can('leave.decide'))
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0B8F63),
                          minimumSize: const Size.fromHeight(46),
                        ),
                        onPressed: () => _decide(context, l, true),
                        child: Text(tr('ومنئ')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                        ),
                        onPressed: () => _decide(context, l, false),
                        child: Text(tr('مه يې منئ')),
                      ),
                    ),
                  ],
                )
              else
                Pill(
                  leaveStatus(status),
                  color: status.statusColor,
                  icon: status.statusIcon,
                ),
            ],
          ),
        ),
      );
    }

    return Pull(
      link: link,
      children: [
        if (open.isEmpty && done.isEmpty)
          Nothing(Icons.event_available_rounded, tr('هېڅ غوښتنه نشته')),
        if (open.isNotEmpty) Heading(tr('ستاسو ځواب ته په تمه')),
        for (final l in open) card(l),
        if (done.isNotEmpty) Heading(tr('ځواب شوې')),
        for (final l in done.take(20)) card(l),
      ],
    );
  }

  Future<void> _decide(BuildContext context, Leave l, bool yes) async {
    final e = Engine.read(context);
    String? note;
    if (!yes) {
      note = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const _NoteSheet(),
      );
      if (note == null) return;
    }
    await e.ask(link, 'leave.decide', {
      'id': l.id,
      'yes': yes,
      if (note != null && note.isNotEmpty) 'note': note,
    });
  }
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet();

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Sheet(
    title: tr('رخصتي نه منئ'),
    children: [
      TextField(
        controller: _text,
        autofocus: true,
        maxLength: 200,
        minLines: 2,
        maxLines: 4,
        decoration: InputDecoration(
          hintText: tr('دلیل — کور يې لوستلی شي (اختیاري)'),
          counterText: '',
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: M.danger),
        onPressed: () => Navigator.pop(context, _text.text.trim()),
        child: Text(tr('ځواب ولېږئ')),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('شاته')),
      ),
    ],
  );
}

// ═══════════════════════════════════════════════════════════
//  لېږل شوي پیغامونه
// ═══════════════════════════════════════════════════════════

class _MessagesTab extends StatelessWidget {
  final PhoneLink link;
  const _MessagesTab({required this.link});

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final p = context.pal;
    final now = e.now();
    final going = e.waiting(link, 'msg.send').toList().reversed;
    return Pull(
      link: link,
      children: [
        if (link.can('messages.send'))
          FilledButton.icon(
            onPressed: () => push(context, SendPage(link: link)),
            icon: const Icon(Icons.campaign_rounded, size: 20),
            label: Text(tr('نوی اعلان')),
          ),
        const SizedBox(height: 14),
        if (going.isEmpty && link.sent.isEmpty)
          Nothing(Icons.campaign_rounded, tr('لا هېڅ پیغام نه دی لېږل شوی')),
        for (final q in going)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${q.body['body']}',
                    textDirection: directionOf('${q.body['body']}'),
                    style: TextStyle(fontSize: 14.5, height: 1.8, color: p.ink),
                  ),
                  const SizedBox(height: 6),
                  Pill(
                    q.sent ? tr('ښوونځي ته په لار کې') : tr('انټرنټ ته په تمه'),
                    color: M.info,
                    icon: Icons.schedule_send_rounded,
                  ),
                ],
              ),
            ),
          ),
        for (final s in link.sent)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.body,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    textDirection: directionOf(s.body),
                    style: TextStyle(fontSize: 14.5, height: 1.8, color: p.ink),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            agoWord(s.at, now),
                            if (s.to != null)
                              s.to!
                            else
                              tr('{0} کورونه', [s.n]),
                            if (s.failed > 0)
                              tr('{0} ته نه دي رسېدلي', [s.failed]),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: p.muted),
                        ),
                      ),
                      Pill(
                        tr('{0} ولوستل', [s.read]),
                        color: s.read > 0 ? M.success : p.faint,
                        icon: Icons.done_all_rounded,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  د ادارې خبرتیاوې
// ═══════════════════════════════════════════════════════════

class AlertsPage extends StatefulWidget {
  final PhoneLink link;
  const AlertsPage({super.key, required this.link});

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  late final Set<int> _fresh;

  @override
  void initState() {
    super.initState();
    final LinkEngine e = Engine.read(context);
    _fresh = {
      for (final a in widget.link.alerts)
        if (!a.read && !e.seen(widget.link, a.id)) a.id,
    };
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => e.markRead(widget.link, _fresh),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = Engine.of(context).now();
    final list = widget.link.alerts;
    return PageFrame(
      title: tr('خبرتیاوې'),
      list: true,
      child: Pull(
        link: widget.link,
        children: [
          if (list.isEmpty)
            Nothing(Icons.notifications_none_rounded, tr('هېڅ خبرتیا نشته'))
          else
            Lines([
              for (final a in list)
                Line(
                  lead: IconMark(switch (a.kind) {
                    'leave_request' => Icons.event_available_rounded,
                    'absence_digest' ||
                    'chronic_absence' => Icons.person_off_rounded,
                    _ => Icons.info_outline_rounded,
                  }, _fresh.contains(a.id) ? M.primary : context.pal.faint),
                  title: a.title,
                  detail: a.body,
                  detailLines: 4,
                  told: true,
                  trail: Text(
                    agoWord(a.at, now),
                    style: TextStyle(fontSize: 11.5, color: context.pal.faint),
                  ),
                ),
            ]),
        ],
      ),
    );
  }
}
