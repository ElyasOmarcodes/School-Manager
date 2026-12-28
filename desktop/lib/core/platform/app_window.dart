import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// د پروګرام کړکۍ. په ازموینو کې يې بدیل راځي.
abstract class AppWindow {
  /// کارن د کړکۍ × وکېکاږله.
  set onClose(VoidCallback? handler);

  Future<void> show();
  Future<void> hide();

  /// پروګرام پای ته رسوي.
  Future<void> quit();
}

class DesktopWindow with WindowListener implements AppWindow {
  VoidCallback? _onClose;

  static Future<DesktopWindow> open({required bool hidden}) async {
    await windowManager.ensureInitialized();
    const opts = WindowOptions(
      size: Size(1440, 900),
      minimumSize: Size(1100, 700),
      center: true,
      title: 'School Manager',
      titleBarStyle: TitleBarStyle.normal,
    );
    await windowManager.waitUntilReadyToShow(opts, () async {
      if (hidden) return;
      await windowManager.show();
      await windowManager.focus();
    });
    return DesktopWindow();
  }

  @override
  set onClose(VoidCallback? handler) {
    _onClose = handler;
    windowManager.removeListener(this);
    if (handler != null) windowManager.addListener(this);
    windowManager.setPreventClose(handler != null);
  }

  @override
  void onWindowClose() => _onClose?.call();

  @override
  Future<void> show() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  Future<void> hide() => windowManager.hide();

  @override
  Future<void> quit() async {
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }
}
