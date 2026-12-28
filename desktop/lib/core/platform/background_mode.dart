import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../l10n/tr.dart';
import '../utils/clock.dart';
import 'app_window.dart';
import 'close_dialog.dart';
import 'system_bridge.dart';

/// **د کړکۍ × او تر هغې وروسته.**
///
/// نړیوال پروګرامونه چې نورو وسیلو ته خدمت ورکوي (Teams، Dropbox، Tally)
/// کله چې کړکۍ وتړل شي، د ساعت تر څنګ پاتې کېږي — ځکه موبایلونه لا ورسره
/// خبرې کوي. دلته هم همداسې، خو **پټ نه**: لومړی ځل پوښتنه کېږي، بیا هر
/// ځل د ویندوز خبرتیا وايي چې پروګرام چېرته دی.
///
/// په لینکس کې نښه نشته، نو × تل بشپړ بندول دي.
class BackgroundMode {
  BackgroundMode({
    required this.window,
    required this.system,
    required this.navigator,
    required this.config,
    required this.saveConfig,
    required this.backupNow,
    required this.shutdown,
    required this.onReturn,
    required this.onResumed,
    required this.onEnding,
    this.farewell = const Duration(seconds: 6),
  });

  final AppWindow window;
  final SystemBridge system;
  final GlobalKey<NavigatorState> navigator;

  final AppConfig Function() config;
  final Future<void> Function(AppConfig) saveConfig;

  /// بیک‌اپ له منو؛ د پایلې جمله راګرځوي.
  final Future<String> Function() backupNow;

  /// بیک‌اپ (که د نن لا نه وي)، بیا سرور او ډیټابیس تړي.
  final Future<void> Function() shutdown;

  /// کړکۍ بېرته پرانیستل شوه؛ [away] = څومره وخت پټه وه.
  final void Function(Duration away) onReturn;
  final VoidCallback onResumed;
  final VoidCallback onEnding;

  /// د وروستۍ خبرتیا وخت: ویندوز يې هغه شېبه لرې کوي چې نښه لاړه شي.
  final Duration farewell;

  DateTime? _hiddenAt;
  bool _asking = false;
  bool _quitting = false;

  bool get hidden => _hiddenAt != null;

  Future<void> start({bool startHidden = false}) async {
    if (startHidden) _hiddenAt = appNow();
    window.onClose = () => unawaited(onClose());
    system.listen(_onEvent);
    await refresh();
  }

  void dispose() {
    window.onClose = null;
    system
      ..hideTray()
      ..dispose();
  }

  /// نښه او منو، په اوسنۍ ژبه.
  Future<void> refresh() async {
    if (_quitting) return;
    await system.tray(
      tooltip: tr('د ښوونځي مدیریت — روان دی'),
      rtl: appLocale.direction == TextDirection.rtl,
      menu: [
        TrayItem('open', tr('پروګرام پرانیزه'), bold: true),
        TrayItem('backup', tr('اوس بیک‌اپ واخله')),
        const TrayItem.line(),
        TrayItem('quit', tr('بشپړ بندول')),
      ],
    );
  }

  Future<void> _onEvent(String event) async {
    switch (event) {
      case 'open':
        await open();
      case 'backup':
        await system.notify(tr('بیک‌اپ'), await backupNow());
      case 'quit':
        await quit();
      case 'resumed':
        onResumed();
      case 'ending':
        onEnding();
    }
  }

  Future<void> open() async {
    if (_quitting) return;
    final since = _hiddenAt;
    _hiddenAt = null;
    if (since != null) onReturn(appNow().difference(since));
    await window.show();
  }

  Future<void> onClose() async {
    if (_quitting || _asking) return;
    if (!system.supported) return quit();
    switch (config().onClose) {
      case CloseAction.background:
        return toBackground();
      case CloseAction.exit:
        return quit();
      case CloseAction.ask:
        break;
    }
    final context = navigator.currentContext;
    if (context == null) return quit();
    _asking = true;
    final answer = await askHowToClose(context);
    _asking = false;
    if (answer == null) return;
    if (answer.remember) {
      await saveConfig(config().copyWith(onClose: answer.action));
    }
    if (answer.autostart) await system.setAutostart(true);
    return answer.action == CloseAction.exit ? quit() : toBackground();
  }

  Future<void> toBackground() async {
    _hiddenAt = appNow();
    await window.hide();
    if (config().closeNotice) {
      await system.notify(
        tr('پروګرام لا روان دی'),
        tr(
          'موبایلونو ته خبرتیاوې رسېږي او بیک‌اپ اخیستل کېږي. د بیا پرانیستلو لپاره د ساعت تر څنګ نښه وکېکاږئ.',
        ),
      );
    }
  }

  Future<void> quit() async {
    if (_quitting) return;
    // خلاصه کړکۍ = ښايي نیم‌لیکلی معلومات.
    final nav = navigator.currentState;
    if (!hidden && nav != null && nav.canPop()) {
      _asking = true;
      final leave = await confirmUnsaved(nav.context);
      _asking = false;
      if (!leave) return;
    }
    _quitting = true;
    await shutdown();
    // له دې وروسته هر څه پر ډیسک دي: که پروګرام همدا شېبه مړ هم شي،
    // هېڅ نه ورکېږي.
    await system.release();
    await window.hide();
    if (system.supported && config().closeNotice) {
      final shown = await system.notify(
        tr('پروګرام بشپړ بند شو'),
        tr(
          'ټول معلومات خوندي دي. تر بیا پرانیستلو پورې موبایلونو ته نوي خبرونه نه لېږل کېږي.',
        ),
      );
      if (shown) await Future<void>.delayed(farewell);
    }
    await system.hideTray();
    await window.quit();
  }
}
