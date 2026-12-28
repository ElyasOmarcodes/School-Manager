import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../settings/settings_page.dart';
import '../shared/kit.dart';
import 'calendar_page.dart';
import 'days_tab.dart';
import 'fees_page.dart';
import 'hifz_page.dart';
import 'leave_page.dart';
import 'messages_tab.dart';
import 'results_tab.dart';
import 'timetable_page.dart';

/// **د مور او پلار اپ.** څلور ټبونه: کور (نن څه پېښ دي)، حاضري، نمرې،
/// پیغامونه. نور هر څه په «کور» کې د لویو تڼیو په بڼه — هېڅ پټ منو نشته.
class ParentShell extends StatefulWidget {
  final PhoneLink link;
  const ParentShell({super.key, required this.link});

  @override
  State<ParentShell> createState() => ParentShellState();
}

class ParentShellState extends State<ParentShell> {
  int _tab = 0;

  /// له خبرتیا یا له کور پاڼې: سم ځای ته.
  void go(String page, [int? child]) {
    final e = Engine.read(context);
    if (child != null) e.select(widget.link, child);
    final tab = const {'home': 0, 'days': 1, 'results': 2, 'messages': 3}[page];
    if (tab != null) return setState(() => _tab = tab);
    final c = e.child;
    if (c == null) return;
    final to = switch (page) {
      'fees' => FeesPage(link: widget.link, child: c),
      'leave' => LeavePage(link: widget.link),
      'calendar' => CalendarPage(link: widget.link),
      'timetable' => TimetablePage(link: widget.link, child: c),
      'hifz' => HifzPage(link: widget.link, child: c),
      _ => null,
    };
    if (to != null) push(context, to);
  }

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final l = widget.link;
    final c = e.child;
    final unread = e.unread(l);
    // لومړی ځل: کور وصل شو، خو پاکټونه لا په لار کې دي.
    if (c == null) return _Waiting(link: l);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: _School(link: l),
        actions: [
          IconButton(
            tooltip: tr('تنظیمات'),
            onPressed: () => push(context, const SettingsPage()),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 6),
        ],
        bottom: l.children.length > 1
            ? PreferredSize(
                preferredSize: const Size.fromHeight(58),
                child: _Children(link: l, now: c),
              )
            : null,
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          HomeTab(link: l, child: c, go: go),
          DaysTab(link: l, child: c),
          ResultsTab(link: l, child: c),
          MessagesTab(link: l, active: _tab == 3),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: tr('کور'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_month_outlined),
            selectedIcon: const Icon(Icons.calendar_month_rounded),
            label: tr('حاضري'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.workspace_premium_outlined),
            selectedIcon: const Icon(Icons.workspace_premium_rounded),
            label: tr('نمرې'),
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(num_(unread)),
              child: const Icon(Icons.chat_bubble_outline_rounded),
            ),
            selectedIcon: const Icon(Icons.chat_bubble_rounded),
            label: tr('پیغامونه'),
          ),
        ],
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  final PhoneLink link;
  const _Waiting({required this.link});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: Text(link.schoolName),
      actions: [
        IconButton(
          tooltip: tr('تنظیمات'),
          onPressed: () => push(context, const SettingsPage()),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
    ),
    body: Pull(
      link: link,
      children: [
        if (link.ready)
          Nothing(
            Icons.family_restroom_rounded,
            tr('اوس هېڅ ماشوم نشته'),
            text: tr(
              'کله چې ښوونځی ستاسو ماشوم ثبت کړي، دلته به پخپله ښکاره شي.',
            ),
          )
        else
          Nothing(
            Icons.mark_email_unread_rounded,
            tr('نښلول شوی — معلومات په لار کې دي'),
            text: tr(
              'کله چې د ښوونځي کمپیوټر انټرنټ ته وصل شي، هر څه پخپله راځي. تاسو ته خبرتیا درکول کېږي.',
            ),
          ),
        Center(child: FreshLine(link)),
      ],
    ),
  );
}

class _School extends StatelessWidget {
  final PhoneLink link;
  const _School({required this.link});

  @override
  Widget build(BuildContext context) => SchoolTitle(link: link);
}

/// د ښوونځي نښان، نوم، او «تازه: ۵ دقیقې مخکې».
class SchoolTitle extends StatelessWidget {
  final PhoneLink link;
  const SchoolTitle({super.key, required this.link});

  @override
  Widget build(BuildContext context) {
    final s = link.info;
    return Row(
      children: [
        if (s.logo != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.memory(
              s.logo!,
              width: 36,
              height: 36,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          )
        else
          const IconMark(Icons.school_rounded, M.primary, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15.5,
                  height: 1.5,
                  fontWeight: FontWeight.w700,
                  color: context.pal.ink,
                ),
              ),
              FreshLine(link),
            ],
          ),
        ),
      ],
    );
  }
}

/// څو ماشومان: یو ټک، او ټول اپ د هماغه ماشوم کېږي.
class _Children extends StatelessWidget {
  final PhoneLink link;
  final Child now;
  const _Children({required this.link, required this.now});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      height: 58,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        children: [
          for (final c in link.children)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Material(
                color: c.id == now.id
                    ? Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.13)
                    : p.surface,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: c.id == now.id
                        ? Theme.of(context).colorScheme.primary
                        : p.line,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Engine.read(context).select(link, c.id),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(5, 5, 14, 5),
                    child: Row(
                      children: [
                        Face(c.name, child: c, size: 32),
                        const SizedBox(width: 8),
                        Text(
                          c.name,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  کور: «زما ماشوم نن چېرته دی؟» — ځواب په لومړۍ کتنه
// ═══════════════════════════════════════════════════════════

class HomeTab extends StatelessWidget {
  final PhoneLink link;
  final Child child;
  final void Function(String page, [int? child]) go;
  const HomeTab({
    super.key,
    required this.link,
    required this.child,
    required this.go,
  });

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    final now = e.now();
    final att = link.attendance(child.id);
    final month = CalMonth.of(now);
    final n = Attendance.count(att.within(month));
    final due = link.bills(child.id).fold(0, (s, b) => s + b.left);
    final result = link.results(child.id).firstOrNull;
    final coming = link.calendar
        .where((d) => !dayOf(d.to).isBefore(dayOf(now)))
        .take(3)
        .toList();
    final news = link.messages
        .where((m) => !m.read && !e.seen(link, m.id))
        .firstOrNull;
    final phone = link.info.phone;
    final hifz = link.hifz(child.id);

    return Pull(
      link: link,
      children: [
        if (link.revoked)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: RevokedNote(onJoin: () => openJoin(context)),
          ),
        TodayCard(link: link, child: child, now: now, onTap: () => go('days')),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final (i, s) in ['present', 'late', 'absent', 'leave'].indexed)
              Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : 8),
                  child: Box(
                    onTap: () => go('days'),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      children: [
                        Text(
                          num_(n[s]),
                          style: TextStyle(
                            fontSize: 21,
                            height: 1.4,
                            fontWeight: FontWeight.w700,
                            color: n[s] == 0
                                ? context.pal.faint
                                : s.statusColor,
                          ),
                        ),
                        Text(
                          attWord(s),
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.pal.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (news != null) ...[
          const SizedBox(height: 12),
          Lines([
            Line(
              lead: const IconMark(Icons.campaign_rounded, M.primary),
              title: tr('نوی پیغام'),
              detail: news.body,
              told: true,
              onTap: () => go('messages'),
            ),
          ]),
        ],
        const SizedBox(height: 12),
        _Doors([
          if (link.part('tt:${child.id}').isNotEmpty)
            (
              Icons.view_week_rounded,
              M.info,
              tr('مهالویش'),
              _next(link.timetable(child.id), now),
              () => go('timetable'),
            ),
          if (link.has('fees'))
            (
              Icons.payments_rounded,
              due > 0 ? M.warning : M.success,
              tr('فیس'),
              due > 0
                  ? tr('{0} افغانۍ پاتې', [money(due)])
                  : tr('هېڅ پور نشته'),
              () => go('fees'),
            ),
          if (hifz != null)
            (
              Icons.menu_book_rounded,
              const Color(0xFF0D9488),
              tr('حفظ'),
              tr('{0} پارې حفظ', [hifz.done.length]),
              () => go('hifz'),
            ),
          if (link.has('leave'))
            (
              Icons.event_available_rounded,
              const Color(0xFF8B5CF6),
              tr('رخصتي وغواړئ'),
              tr('ناروغي، سفر…'),
              () => go('leave'),
            ),
          (
            Icons.celebration_rounded,
            M.danger,
            tr('رخصتۍ او پېښې'),
            coming.isEmpty ? tr('هېڅ نشته') : dayWord(coming.first.from, now),
            () => go('calendar'),
          ),
          if (phone != null)
            (
              Icons.call_rounded,
              M.success,
              tr('ښوونځي ته زنګ'),
              ltr(num_(phone)),
              () => call(context, phone),
            ),
        ]),
        if (result != null) ...[
          Heading(tr('وروستۍ نمرې')),
          ResultCard(
            result: result,
            onTap: () =>
                push(context, ResultPage(result: result, child: child)),
          ),
        ],
        if (coming.isNotEmpty) ...[
          Heading(
            tr('راتلونکې ورځې'),
            action: tr('ټول'),
            onAction: () => go('calendar'),
          ),
          Lines([for (final d in coming) CalLine(day: d, now: now)]),
        ],
      ],
    );
  }

  /// «اوس: صرف بهایي»، «سبا ۸:۰۰»…
  static String _next(Timetable t, DateTime now) {
    final clock =
        '${'${now.hour}'.padLeft(2, '0')}:${'${now.minute}'.padLeft(2, '0')}';
    for (final x in t.of(now.weekday)) {
      if (x.slot.rest || x.slot.to.compareTo(clock) <= 0) continue;
      return x.slot.from.compareTo(clock) <= 0
          ? tr('اوس: {0}', [x.subject])
          : '${num_(x.slot.from)} ${x.subject}';
    }
    return tr('د اونۍ درسونه');
  }
}

/// د نن لوی ځواب: رنګ، نښه، یوه کلیمه.
class TodayCard extends StatelessWidget {
  final PhoneLink link;
  final Child child;
  final DateTime now;
  final VoidCallback onTap;
  const TodayCard({
    super.key,
    required this.link,
    required this.child,
    required this.now,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = link.attendance(child.id).on(now);
    final off = link.holiday(now);
    final rest = off != null || link.weekend(now);
    final (color, icon, title, detail) = switch (today) {
      final t? => (
        t.status.statusColor,
        t.status.statusIcon,
        switch (t.status) {
          'present' => tr('نن حاضر'),
          'late' => tr('نن ناوخته راغی'),
          'absent' => tr('نن غیرحاضر'),
          _ => tr('نن رخصت'),
        },
        [
          if (t.inAt != null) tr('راتګ {0}', [num_(t.inAt)]),
          if (t.outAt != null) tr('وتل {0}', [num_(t.outAt)]),
        ].join(' · '),
      ),
      null when rest => (
        M.info,
        Icons.weekend_rounded,
        tr('نن رخصتي ده'),
        off?.name ?? weekdayName(now),
      ),
      null => (
        p.faint,
        Icons.hourglass_empty_rounded,
        tr('د نن حاضري لا نه ده راغلې'),
        tr('کله چې ثبت شي، خبر به درکړو.'),
      ),
    };
    return Box(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Face(child.name, child: child, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        child.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      Text(
                        [
                          ?child.klass,
                          if (child.no.isNotEmpty) ltr(num_(child.no)),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: color.withValues(alpha: 0.12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: Colors.white),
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
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      if (detail.isNotEmpty)
                        Text(
                          detail,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: p.inkSoft,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  dateShort(now),
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// لویې تڼۍ — دوه ستنې.
class _Doors extends StatelessWidget {
  final List<(IconData, Color, String, String, VoidCallback)> doors;
  const _Doors(this.doors);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget door((IconData, Color, String, String, VoidCallback) d) => Box(
      onTap: d.$5,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          IconMark(d.$1, d.$2, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // اوږد نوم کوچنی کېږي، نه پرې کېږي.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    d.$3,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                Text(
                  d.$4,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, height: 1.5, color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      children: [
        for (var i = 0; i < doors.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: door(doors[i])),
                  const SizedBox(width: 8),
                  Expanded(
                    child: i + 1 < doors.length
                        ? door(doors[i + 1])
                        : const SizedBox(),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
