import 'package:school_link/school_link.dart';

import 'calendar.dart';
import 'model.dart';
import 'tr.dart';

/// د خبرتیا ډول — کارن هر یو جلا بندولی شي.
enum NoticeKind {
  arrive('راتګ او وتل'),
  absent('غیرحاضري او ناوخته'),
  message('د ښوونځي پیغامونه'),
  result('د ازموینو نمرې'),
  fee('فیس'),
  leave('د رخصتۍ ځواب'),
  calendar('رخصتۍ او پېښې'),
  office('د ادارې خبرتیاوې');

  final String label;
  const NoticeKind(this.label);

  /// د مور او پلار په تنظیماتو کې.
  static const parent = [arrive, absent, message, result, fee, leave, calendar];
}

/// یوه خبرتیا — لا نه ده ښودل شوې.
class Notice {
  final NoticeKind kind;
  final String title, body;

  /// هماغه [tag] زړه خبرتیا نوې کوي، دویمه نه جوړوي.
  final String tag;

  /// چېرته ولاړ شي: `home`، `days`، `results`، `messages`، `fees`، `leave`…
  final String page;
  final int? child;
  const Notice(
    this.kind, {
    required this.title,
    required this.body,
    required this.tag,
    required this.page,
    this.child,
  });

  int get id => tag.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x3fffffff);
}

/// **له زړو او نویو معلوماتو خبرتیاوې جوړوي.**
///
/// پوست‌بکس یوازې وايي «نوي پاکټونه شته»؛ څه پکې دي یوازې همدا تلیفون
/// پوهېږي. نو هره جمله دلته لیکل کېږي، د کارن په خپله ژبه — نه د
/// ښوونځي په ژبه.
List<Notice> noticesOf(PhoneLink l, SyncReport r, DateTime now) {
  // لومړی ځل: ټول زاړه معلومات یوځای راځي — هغه خبر نه دي.
  if (!r.before.containsKey('head')) return const [];
  final old = PhoneLink(
    school: l.school,
    box: l.box,
    key: l.key,
    token: l.token,
    role: l.role,
    schoolName: l.schoolName,
    parts: r.before,
  );
  return l.isManager ? _boss(old, l, r) : _parent(old, l, r, now);
}

List<Notice> _boss(PhoneLink old, PhoneLink l, SyncReport r) {
  if (!r.changed.contains('noti') || !r.before.containsKey('noti')) {
    return const [];
  }
  final had = {for (final a in old.alerts) a.id};
  return [
    for (final a in l.alerts)
      if (!a.read && !had.contains(a.id))
        Notice(
          NoticeKind.office,
          title: a.title,
          body: a.body,
          tag: 'noti/${a.id}',
          page: switch (a.kind) {
            'leave_request' => 'leave',
            'absence_digest' => 'absent',
            _ => 'alerts',
          },
        ),
  ];
}

List<Notice> _parent(PhoneLink old, PhoneLink l, SyncReport r, DateTime now) {
  final out = <String, Notice>{};
  void add(Notice n) => out[n.tag] = n;
  bool fresh(String part) =>
      r.changed.contains(part) && r.before.containsKey(part);
  final children = l.children;
  String nameOf(int? id) =>
      children.where((c) => c.id == id).firstOrNull?.name ?? '';
  final today = isoOf(now);

  for (final c in children) {
    if (fresh('att:${c.id}')) {
      final a = l.attendance(c.id).on(now);
      final b = old.attendance(c.id).on(now);
      final tag = 'day/${c.id}/$today';
      if (a != null && a.status != b?.status) {
        const page = 'days';
        switch (a.status) {
          case 'absent':
            add(
              Notice(
                NoticeKind.absent,
                title: tr('{0} — نن غیرحاضر', [c.name]),
                body: tr('که تاسو خبر نه یئ، له ښوونځي سره اړیکه ونیسئ.'),
                tag: tag,
                page: page,
                child: c.id,
              ),
            );
          case 'late':
            add(
              Notice(
                NoticeKind.absent,
                title: tr('{0} — ناوخته راتګ', [c.name]),
                body: _time(a.inAt),
                tag: tag,
                page: page,
                child: c.id,
              ),
            );
          case 'present':
            add(
              Notice(
                NoticeKind.arrive,
                title: tr('{0} — ښوونځي ته راورسېدل', [c.name]),
                body: _time(a.inAt),
                tag: tag,
                page: page,
                child: c.id,
              ),
            );
        }
      }
      if (a?.outAt != null && b?.outAt == null) {
        add(
          Notice(
            NoticeKind.arrive,
            title: tr('{0} — له ښوونځي وتل', [c.name]),
            body: _time(a!.outAt),
            tag: '$tag/out',
            page: 'days',
            child: c.id,
          ),
        );
      }
    }

    if (fresh('res:${c.id}')) {
      final had = {for (final e in old.results(c.id)) e.id};
      for (final e in l.results(c.id)) {
        if (had.contains(e.id)) continue;
        add(
          Notice(
            NoticeKind.result,
            title: tr('د {0} نمرې راغلې', [c.name]),
            body: [
              e.name,
              percent(e.percent),
              if (e.rank != null) tr('مقام {0}', [e.rank]),
            ].join(' · '),
            tag: 'res/${c.id}/${e.id}',
            page: 'results',
            child: c.id,
          ),
        );
      }
    }

    if (fresh('fee:${c.id}')) {
      final had = {for (final p in old.pays(c.id)) '${p.no}/${p.amount}'};
      for (final p in l.pays(c.id)) {
        if (had.contains('${p.no}/${p.amount}')) continue;
        add(
          Notice(
            NoticeKind.fee,
            title: tr('فیس ورسېد: {0} افغانۍ', [money(p.amount)]),
            body: '${c.name} · ${p.name}',
            tag: 'pay/${c.id}/${p.no}/${p.amount}',
            page: 'fees',
            child: c.id,
          ),
        );
      }
      final bills = {for (final b in old.bills(c.id)) '${b.name}/${b.period}'};
      for (final b in l.bills(c.id)) {
        if (b.left == 0 || bills.contains('${b.name}/${b.period}')) continue;
        add(
          Notice(
            NoticeKind.fee,
            title: tr('نوی بل: {0} افغانۍ', [money(b.left)]),
            body: tr('{0} · تر {1}', [
              '${c.name} · ${b.name}',
              dateShort(b.due),
            ]),
            tag: 'bill/${c.id}/${b.name}/${b.period}',
            page: 'fees',
            child: c.id,
          ),
        );
      }
    }
  }

  if (fresh('msg')) {
    final had = {for (final m in old.messages) m.id};
    for (final m in l.messages) {
      if (m.read || had.contains(m.id)) continue;
      final name = nameOf(m.child);
      add(
        Notice(
          m.kind == 'absence' ? NoticeKind.absent : NoticeKind.message,
          title: m.kind == 'absence' && name.isNotEmpty
              ? tr('{0} — نن غیرحاضر', [name])
              : l.schoolName,
          body: m.body,
          // د غیرحاضرۍ پیغام د هماغې ورځې خبرتیا نوې کوي، نه دویمه.
          tag: m.kind == 'absence' && m.child != null
              ? 'day/${m.child}/${isoOf(m.at)}'
              : 'msg/${m.id}',
          page: 'messages',
          child: m.child,
        ),
      );
    }
  }

  if (fresh('leave')) {
    final was = {for (final x in old.leaves) x.id: x.status};
    for (final x in l.leaves) {
      final before = was[x.id];
      if (before == x.status || before == null && x.via != 'parent_app') {
        continue;
      }
      if (x.status != 'approved' && x.status != 'rejected') continue;
      add(
        Notice(
          NoticeKind.leave,
          title: x.status == 'approved'
              ? tr('د {0} رخصتي ومنل شوه', [nameOf(x.child)])
              : tr('د {0} رخصتي ونه منل شوه', [nameOf(x.child)]),
          body: [dateRange(x.from, x.to), ?x.note].join(' · '),
          tag: 'leave/${x.id}',
          page: 'leave',
          child: x.child,
        ),
      );
    }
  }

  if (fresh('cal')) {
    String key(CalDay d) => '${d.off}/${d.name}/${isoOf(d.from)}';
    final had = {for (final d in old.calendar) key(d)};
    final soon = dayOf(now).add(const Duration(days: 14));
    for (final d in l.calendar) {
      if (had.contains(key(d)) ||
          d.to.isBefore(dayOf(now)) ||
          d.from.isAfter(soon)) {
        continue;
      }
      add(
        Notice(
          NoticeKind.calendar,
          title: d.off ? tr('رخصتي: {0}', [d.name]) : d.name,
          body: [
            dateRange(d.from, d.to),
            if (d.time != null) num_(d.time),
            ?d.place,
          ].join(' · '),
          tag: 'cal/${key(d)}',
          page: 'calendar',
        ),
      );
    }
  }
  return out.values.toList();
}

String _time(String? t) => t == null ? '' : num_(t);
