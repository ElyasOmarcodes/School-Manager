import 'dart:io';

import 'package:flutter/material.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/platform/app_window.dart';
import 'core/platform/crash_log.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // تنظیمات مخکې له UI لوستل کېږي — چې پوه شو ویزارډ ښکاره کړو
  // که مستقیم ننوتلو ته ولاړ شو.
  final store = ConfigStore();
  CrashLog.install(await store.directory());
  final config = await store.load();
  final cut = await store.begin();

  // له ویندوز سره پیل شوی: یوازې نښه، کړکۍ نه.
  final hidden = args.contains('--hidden') && config.setupComplete;

  final desktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  final window = desktop ? await DesktopWindow.open(hidden: hidden) : null;

  runApp(
    SchoolManagerApp(
      store: store,
      initialConfig: config,
      window: window,
      startHidden: hidden,
      wasCut: cut,
    ),
  );
}
