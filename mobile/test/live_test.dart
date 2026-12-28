import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:school_link/school_link.dart';
import 'package:school_manager_mobile/core/calendar.dart';
import 'package:school_manager_mobile/core/engine.dart';
import 'package:school_manager_mobile/core/model.dart';
import 'package:school_manager_mobile/core/notices.dart';
import 'package:school_manager_mobile/core/store.dart';

/// د ریښتیني ښوونځي او ریښتیني پوست‌بکس په مقابل کې. دا یوازې له
/// `desktop/tool/live_link.dart` څخه ځغلول کېږي؛ پرته له هغه تېرېږي.
void main() {
  final env = Platform.environment['LIVE'];
  if (env == null) {
    test('ژوندۍ لار', () {}, skip: 'desktop/tool/live_link.dart');
    return;
  }
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final live = jsonDecode(env) as Json;
  final child = live['child'] as int;

  Future<Object?> school(String what, [String body = '']) async => jsonDecode(
    (await http.post(Uri.parse('${live['remote']}/$what'), body: body)).body,
  );
  Future<Object?> one(String sql) async {
    final rows = await school('sql', sql);
    if (rows is! List) fail('$rows');
    return rows.isEmpty ? null : (rows.first as Json).values.first;
  }

  String q(String s) => "'$s'";

  /// همدا تلیفون د ښوونځي په ډیټابیس کې (`null` = نشته یا لرې شوی).
  Future<Object?> phone(String token) => one(
    'SELECT id FROM devices WHERE token_hash = ${q(Secret.hash(token))} '
    'AND revoked_at IS NULL',
  );

  Future<void> act(String sql) async => expect(await school('do', sql), true);

  final work = Directory.systemTemp.createTempSync('phone-');
  tearDownAll(() => work.deleteSync(recursive: true));

  final said = <Notice>[];
  final answers = <Answer>[];
  LinkEngine engine(String who, {bool home = false}) {
    final e = LinkEngine(
      book: LinkBook(Directory('${work.path}/$who')),
      discover: (_) async => [],
    );
    // له کوره: د تلیفون پته د ښوونځي په شبکه کې نه ده.
    if (home) e.localAddresses = () async => ['10.99.1.5'];
    e.onReport = (l, r) async {
      said.addAll(noticesOf(l, r, DateTime.now()));
    };
    e.onAnswer = (l, a) => answers.add(a);
    return e;
  }

  Future<void> until(
    LinkEngine e,
    bool Function() ok, {
    String why = '',
  }) async {
    for (var i = 0; i < 40 && !ok(); i++) {
      await e.refresh(e.current!);
      if (ok()) return;
      await school('look');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(ok(), isTrue, reason: '$why — ${e.trouble(e.current!)}');
  }

  final today = isoOf(DateTime.now());
  late LinkEngine home, boss;

  test('لینک ← نښلول شو، خپل ماشومان، د انټرنټ له لارې', () async {
    home = engine('parent', home: true);
    await home.open();
    final link = InviteLink.parse(live['parent'] as String)!;
    await home.join(link, device: 'Samsung A14');
    await until(home, () => home.child != null);
    expect(home.current!.children.map((c) => c.id), contains(child));
    expect(home.viaLan(home.current!), isFalse);
  });

  test('ښوونځي غیرحاضر ثبت کړ ← پلار ته خبرتیا', () async {
    said.clear();
    final day = DateTime.parse(today).millisecondsSinceEpoch ~/ 1000;
    await act(
      'DELETE FROM attendances WHERE student_id = $child AND date >= $day',
    );
    await act(
      'INSERT INTO attendances (student_id, session_id, date, status) '
      "VALUES ($child, 0, $day, 'absent')",
    );
    await until(home, () => said.isNotEmpty, why: 'خبرتیا');
    expect(said.single.kind, NoticeKind.absent);
  });

  late int asked;
  test('کمپیوټر بند دی ← غوښتنه ساتل کېږي او بیا ورسېږي', () async {
    await school('school-off');
    await home.ask(home.current!, 'leave.new', {
      'child': child,
      'type': 'travel',
      'from': today,
      'to': today,
      'text': 'ژوندۍ ازموینه',
    });
    expect(home.trouble(home.current!), isNull, reason: 'پوست‌بکس واخیسته');
    expect(home.current!.queue.single.sent, isTrue);
    await school('school-on');
    await until(home, () => home.current!.queue.isEmpty, why: 'ځواب');
    asked =
        await one(
              "SELECT id FROM leave_requests WHERE reason_text = 'ژوندۍ ازموینه'",
            )
            as int;
    expect(answers.last.ok, isTrue);
  });

  test('مدیر په خپل تلیفون مني ← پلار ته خبر', () async {
    boss = engine('boss', home: true);
    await boss.open();
    await boss.join(InviteLink.parse(live['boss'] as String)!, device: 'Pixel');
    await until(boss, () => boss.current!.leaves.any((l) => l.id == asked));
    said.clear();
    await boss.ask(boss.current!, 'leave.decide', {
      'id': asked,
      'yes': true,
      'note': 'په خیر لاړ شئ',
    });
    await until(boss, () => boss.current!.queue.isEmpty);
    expect(
      await one('SELECT status FROM leave_requests WHERE id = $asked'),
      'approved',
    );
    await until(
      home,
      () => said.any((n) => n.kind == NoticeKind.leave),
      why: 'د پرېکړې خبرتیا',
    );
    final l = home.current!.leaves.firstWhere((l) => l.id == asked);
    expect(l.note, 'په خیر لاړ شئ');
  });

  test('مدیر اعلان لېږي ← د کور تلیفون', () async {
    said.clear();
    await boss.ask(boss.current!, 'msg.send', {'body': 'سبا رخصتي ده.'});
    await until(home, () => said.any((n) => n.kind == NoticeKind.message));
    expect(home.current!.messages.first.body, contains('سبا رخصتي ده'));
    await home.markRead(home.current!, [home.current!.messages.first.id]);
    await until(home, () => home.current!.queue.isEmpty);
    expect(home.unread(home.current!), 0);
  });

  test('اپ وتړل شو او بیا پرانیستل شو ← لا هم نښلول شوی', () async {
    home.dispose();
    home = engine('parent');
    await home.open();
    expect(home.child, isNotNull);
    await home.refresh(home.current!);
    expect(home.trouble(home.current!), isNull);
  });

  test('انټرنټ لاړ، خو په ښوونځي کې یو ← د Wi‑Fi له لارې', () async {
    await school('post-off');
    await home.refresh(home.current!);
    expect(home.trouble(home.current!), isNull);
    expect(home.viaLan(home.current!), isTrue);
    await home.ask(home.current!, 'leave.cancel', {'id': asked});
    await until(home, () => home.current!.queue.isEmpty);
    // منل شوې رخصتي نه لغوه کېږي — او اپ يې دلیل پوهېږي.
    expect(answers.last.why, 'decided');
    await school('post-on');
  });

  test('ښوونځي تلیفون لرې کړ ← نور هېڅ نه اخلي، خو پوهېږي ولې', () async {
    final id = await phone(boss.current!.token);
    expect(id, isNotNull);
    expect(await school('revoke', '$id'), true);
    await until(boss, () => boss.current!.revoked, why: 'لرې کېدل');
  });

  test('پلار په خپله تړاو پرې کړ ← د ښوونځي لیست هم پوهېږي', () async {
    final token = home.current!.token;
    expect(await phone(token), isNotNull);
    await home.remove(home.current!);
    expect(home.links, isEmpty);
    for (var i = 0; i < 40 && await phone(token) != null; i++) {
      await school('look');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(await phone(token), isNull);
  });
}
