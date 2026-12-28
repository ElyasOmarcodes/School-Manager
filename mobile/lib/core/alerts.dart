import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:school_link/school_link.dart';
import 'package:workmanager/workmanager.dart';

import 'engine.dart';
import 'notices.dart';
import 'store.dart';
import 'tr.dart';

/// د خبرتیا په ټکولو چېرته ولاړ شي: `تړاو|پاڼه|ماشوم`.
class AlertTarget {
  final String link, page;
  final int? child;
  const AlertTarget(this.link, this.page, this.child);
  String get text => '$link|$page|${child ?? ''}';
  static AlertTarget? parse(String? s) {
    final p = s?.split('|');
    return p == null || p.length < 3
        ? null
        : AlertTarget(p[0], p[1], int.tryParse(p[2]));
  }
}

/// **درې لارې، چې خبرتیا هر حال کې ورسېږي:**
///
/// ۱. اپ خلاص وي — پخپله تازه کېږي؛
/// ۲. اپ تړلی وي، ښوونځي چټکه خبرتیا فعاله کړې وي — Google تش غږ راوړي،
///    تلیفون پخپله پاکټ راخلي او پرانیزي (Google منځپانګه نه ویني)؛
/// ۳. بې Google (یا Huawei) — تلیفون هره نیمه ساعت پخپله ګوري.
class Alerts {
  static final _bar = FlutterLocalNotificationsPlugin();
  static bool get supported => Platform.isAndroid;
  static const _task = 'look';
  static const _port = 'school-app';

  static final _taps = StreamController<AlertTarget>.broadcast();
  static Stream<AlertTarget> get taps => _taps.stream;

  static Future<void> _init({bool ui = false}) => _bar.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_school'),
    ),
    onDidReceiveNotificationResponse: !ui
        ? null
        : (r) {
            final t = AlertTarget.parse(r.payload);
            if (t != null) _taps.add(t);
          },
  );

  /// اپ د یوې خبرتیا له لارې پرانیستل شو؟
  static Future<AlertTarget?> opened() async {
    if (!supported) return null;
    final d = await _bar.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false
        ? AlertTarget.parse(d!.notificationResponse?.payload)
        : null;
  }

  static Future<void> show(PhoneLink link, List<Notice> list) async {
    if (!supported) return;
    for (final n in list.take(8)) {
      final urgent = n.kind == NoticeKind.absent;
      await _bar.show(
        id: n.id,
        title: n.title,
        body: n.body,
        payload: AlertTarget(link.id, n.page, n.child).text,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            // کارن هر ډول د تلیفون په تنظیماتو کې هم جلا کنټرولولی شي.
            n.kind.name,
            tr(n.kind.label),
            importance: urgent ? Importance.max : Importance.high,
            priority: urgent ? Priority.max : Priority.high,
            styleInformation: BigTextStyleInformation(n.body),
            color: const Color(0xFF5B4BE8),
            category: AndroidNotificationCategory.message,
            subText: link.schoolName == n.title ? null : link.schoolName,
          ),
        ),
      );
    }
  }

  static Future<void> clear() async {
    if (supported) await _bar.cancelAll();
  }

  // ── اجازه ───────────────────────────────────────────────

  static Future<bool> allowed() async =>
      supported && await Permission.notification.isGranted;

  /// `false` = کارن رد کړه. که بیا نه پوښتل کېږي، د تلیفون تنظیمات پرانیزي.
  static Future<bool> askAllowed() async {
    if (!supported) return false;
    final s = await Permission.notification.request();
    if (s.isPermanentlyDenied) await openAppSettings();
    return s.isGranted;
  }

  /// تلیفون د بټرۍ د ساتلو لپاره په شا کې کار بندوي؟
  static Future<bool> freeOfBattery() async =>
      supported && await Permission.ignoreBatteryOptimizations.isGranted;

  static Future<void> phoneSettings() => openAppSettings();

  // ── په شا کې کار ────────────────────────────────────────

  static ReceivePort? _ears;

  /// د اپ له پیل سره: خبرتیاوې چمتو کوي او په شا کې کتل ټاکي.
  static Future<void> start(LinkEngine engine) async {
    if (!supported) return;
    await _init(ui: true);
    // که اپ ژوندی وي، د شا کار دا پروسه پخپله کوي — دوه لیکونکي نه وي.
    _ears = ReceivePort();
    IsolateNameServer.removePortNameMapping(_port);
    IsolateNameServer.registerPortWithName(_ears!.sendPort, _port);
    _ears!.listen((m) async {
      if (m is! SendPort) return;
      m.send('here');
      await engine.refreshAll();
      m.send('done');
    });
    await Workmanager().initialize(backgroundMain);
    await _schedule(push: engine.links.any((l) => l.pushToken != null));
    await Push.start(engine);
  }

  static Future<void> _schedule({required bool push}) =>
      Workmanager().registerPeriodicTask(
        _task,
        _task,
        // چټکه خبرتیا وي → یوازې د احتیاط لپاره؛ که نه، هره نیمه ساعت.
        frequency: push
            ? const Duration(hours: 6)
            : const Duration(minutes: 30),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 5),
      );

  /// اپ تړلی دی: پاکټونه راخلي، ساتي يې، او خبرتیا ښیي.
  static Future<void> lookInBackground() async {
    final ui = IsolateNameServer.lookupPortByName(_port);
    if (ui != null && await _askApp(ui)) return;
    await _init();
    final engine = await openEngine();
    engine.onReport = (l, r) => announce(engine, l, r);
    await engine.refreshAll();
  }

  static Future<bool> _askApp(SendPort ui) async {
    final back = ReceivePort();
    final heard = Completer<bool>();
    final done = Completer<void>();
    back.listen((m) {
      if (m == 'here' && !heard.isCompleted) heard.complete(true);
      if (m == 'done' && !done.isCompleted) done.complete();
    });
    ui.send(back.sendPort);
    // پروسه ژوندۍ خو کنګل ده (اندروید يې کولی شي) → پخپله يې کوو.
    final ok = await heard.future.timeout(
      const Duration(seconds: 3),
      onTimeout: () => false,
    );
    if (ok) {
      await done.future.timeout(const Duration(seconds: 50), onTimeout: () {});
    }
    back.close();
    return ok;
  }

  static Future<void> announce(LinkEngine engine, PhoneLink l, SyncReport r) =>
      show(l, [
        for (final n in noticesOf(l, r, engine.now()))
          if (!engine.prefs.muted.contains(n.kind.name)) n,
      ]);
}

/// انجن د تلیفون له پوښۍ — د اپ او د شا د کار لپاره یو شان.
Future<LinkEngine> openEngine() async {
  final dir = await getApplicationSupportDirectory();
  final e = LinkEngine(book: LinkBook(dir));
  await e.open();
  appLang.value = AppLang.of(e.prefs.lang) ?? phoneLang();
  return e;
}

/// د تلیفون ژبه، که يې پېژنو.
AppLang phoneLang() {
  for (final l in PlatformDispatcher.instance.locales) {
    final found = AppLang.of(switch (l.languageCode) {
      'prs' => 'fa',
      final c => c,
    });
    if (found != null) return found;
  }
  return AppLang.ps;
}

@pragma('vm:entry-point')
void backgroundMain() {
  Workmanager().executeTask((_, _) async {
    try {
      await Alerts.lookInBackground();
    } on Object {
      // بله نیمه ساعت بیا.
    }
    return true;
  });
}

@pragma('vm:entry-point')
Future<void> pushMain(RemoteMessage _) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await Alerts.lookInBackground();
}

/// د Google چټک غږ — یوازې که د ښوونځي پوست‌بکس يې تنظیم راکړي.
///
/// د Firebase شمېرې د اپ دننه نه دي: هر ښوونځی خپلې لري او له پوست‌بکسه
/// يې راوړي. نو یو APK د هر ښوونځي لپاره کار کوي.
class Push {
  static String? _project;
  static StreamSubscription<Object?>? _fresh, _open;

  static Future<void> start(LinkEngine engine) async {
    final l = engine.links
        .where((l) => l.push != null && !l.revoked)
        .firstOrNull;
    if (l == null || !Alerts.supported) return;
    try {
      final c = l.push!;
      if (_project == null) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: '${c['apiKey']}',
            appId: '${c['appId']}',
            messagingSenderId: '${c['messagingSenderId']}',
            projectId: '${c['projectId']}',
          ),
        );
        _project = '${c['projectId']}';
        FirebaseMessaging.onBackgroundMessage(pushMain);
        _open = FirebaseMessaging.onMessage.listen((_) => engine.refreshAll());
        // ignore: deprecated_member_use
        _fresh = FirebaseMessaging.instance.onTokenRefresh.listen(
          (t) => _tell(engine, t),
        );
      }
      // ignore: deprecated_member_use
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null) await _tell(engine, t);
    } on Object {
      // Google Play Services نشته (Huawei) یا انټرنټ نشته: د نیمې ساعت
      // کتل پر ځای پاتې دي.
    }
  }

  /// هر پوست‌بکس ته چې هماغه Firebase کاروي، د دې تلیفون پته ورکوي.
  static Future<void> _tell(LinkEngine engine, String token) async {
    for (final l in engine.links) {
      if (l.relay == null ||
          l.revoked ||
          l.pushToken == token ||
          '${l.push?['projectId']}' != _project) {
        continue;
      }
      final c = LinkClient(l.relay!);
      try {
        await c.setPush(l.token, token);
        l.pushToken = token;
        await engine.book.save(l);
      } on LinkFailure {
        // بل ځل.
      } finally {
        c.close();
      }
    }
    await Alerts._schedule(push: engine.links.any((l) => l.pushToken != null));
  }

  static void stop() {
    _fresh?.cancel();
    _open?.cancel();
  }
}
