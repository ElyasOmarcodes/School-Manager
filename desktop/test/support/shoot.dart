import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/theme/app_theme.dart';

/// د عکس اخیستلو ګډ چوکاټ — ټولې عکسي ازموینې يې کاروي.
const Size windowSize = Size(1440, 900);

Future<void> shoot(
  WidgetTester tester, {
  required String name,
  required Widget child,
  Brightness brightness = Brightness.light,
  AppLocale locale = AppLocale.ps,
  Duration settle = const Duration(milliseconds: 50),
  Future<void> Function(WidgetTester)? after,

  /// **د پای‌نه‌لرونکي انیمیشن لپاره.** د ژوندۍ حاضرۍ نښه تل ټکنده
  /// ده — قصداً، چې سترګه ورشي. `pumpAndSettle` به تل ورسره وځنډېده،
  /// نو دلته یوازې څو چوکاټونه وهو.
  bool infiniteAnimation = false,
}) async {
  await tester.binding.setSurfaceSize(windowSize);
  // دوه ځله ګڼوالی بس دی — تر درې ځله نیم وخت او نیم فایل.
  tester.view.devicePixelRatio = 2;
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    return tester.binding.setSurfaceSize(null);
  });

  // پرته له دې هر سیوری یو تور چوکاټ ښکاري — عکس باید د اصلي پروګرام
  // په شان وي.
  debugDisableShadows = false;
  try {
    await _shoot(
      tester,
      name: name,
      child: child,
      brightness: brightness,
      locale: locale,
      settle: settle,
      after: after,
      infiniteAnimation: infiniteAnimation,
    );
  } finally {
    debugDisableShadows = true;
  }
}

Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Widget child,
  required Brightness brightness,
  required AppLocale locale,
  required Duration settle,
  required Future<void> Function(WidgetTester)? after,
  required bool infiniteAnimation,
}) async {
  await tester.pumpWidget(
    LocaleScope(
      locale: locale,
      setLocale: (_) {},
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(brightness),
        // لکه په اصلي پروګرام کې: لوری تر Navigator پورته، نو ډیالوګونه
        // او منوګانې هم RTL دي.
        builder: (context, child) =>
            Directionality(textDirection: locale.direction, child: child!),
        home: child,
      ),
    ),
  );

  // انیمیشنونه پای ته ورسوه — چې عکس د وروستي حالت وي، نه د نیمګړي.
  if (infiniteAnimation) {
    // د ټکنده نښې لپاره یو ثابت ځای — تل هماغه چوکاټ، نو عکس ثابت.
    // څو چوکاټه پکار دي: د ننوتلو انیمیشنونه ځنډېدلي پیل لري، نو
    // یو `pump` يې یوازې پیلوي، نه بشپړوي.
    for (var i = 0; i < 6; i++) {
      await tester.pump(settle);
    }
  } else {
    await tester.pumpAndSettle(settle);
  }
  await after?.call(tester);

  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('screenshots/$name.png'),
  );
}

/// ریښتیني فونټونه بار کوي.
///
/// له دې پرته Flutter د ازموینې په مهال «Ahem» فونټ کاروي چې هر توری
/// يې تور چوکاټ دی — عکس به بېکاره و.
Future<void> loadFonts() async {
  await _load('Vazirmatn', [
    'assets/fonts/Vazirmatn-Regular.ttf',
    'assets/fonts/Vazirmatn-Medium.ttf',
    'assets/fonts/Vazirmatn-SemiBold.ttf',
    'assets/fonts/Vazirmatn-Bold.ttf',
  ]);
  await _load('NotoNaskhArabic', [
    'assets/fonts/NotoNaskhArabic-Regular.ttf',
    'assets/fonts/NotoNaskhArabic-Bold.ttf',
  ]);

  // د Material نښې د Flutter SDK له کیش څخه راځي.
  final iconFont = _findMaterialIcons();
  if (iconFont != null) {
    await _load('MaterialIcons', [iconFont]);
  }
}

Future<void> _load(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

/// د نښو فونټ پیدا کوي.
///
/// د ثابت مسیر اټکل نه کوو — د ازموینې اجرا کېدای شي `flutter_tester`
/// وي یا `dart`، او هر یو په بېل ژوروالي کې دی. نو له اجرا څخه پورته
/// ځو تر څو هغه پوښۍ ومومو چې `artifacts/material_fonts` لري.
String? _findMaterialIcons() {
  const tail = 'artifacts/material_fonts/MaterialIcons-Regular.otf';
  var dir = File(Platform.resolvedExecutable).parent;

  for (var i = 0; i < 8; i++) {
    final candidate = File('${dir.path}/$tail');
    if (candidate.existsSync()) return candidate.path;
    final parent = dir.parent;
    if (parent.path == dir.path) break; // د فایل سیسټم سر ته ورسېدو
    dir = parent;
  }
  return null;
}
