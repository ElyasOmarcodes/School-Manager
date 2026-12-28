import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/l10n/tr.dart';
import 'package:school_manager/core/theme/app_theme.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/features/welcome/motion_scenes.dart';
import 'package:school_manager/features/welcome/motion_stage.dart';

import 'support/shoot.dart';

/// د معرفي خوځنده انځور: هره صحنه، په هره ژبه، په څو شېبو کې — بې
/// overflow. د عکسونو لپاره: `--dart-define=MOTION_OUT=/dir`.
void main() {
  const out = String.fromEnvironment('MOTION_OUT');
  const moments = [0.9, 2.0, 3.3, 4.4, 5.4];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
    activeCalendarSystem = CalendarSystem.jalali;
  });
  tearDown(() => appLocale = AppLocale.ps);

  Future<void> show(WidgetTester t, Widget child, {AppLocale? locale}) async {
    appLocale = locale ?? AppLocale.ps;
    t.view.physicalSize = const Size(700, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light),
        home: Directionality(
          textDirection: appLocale.direction,
          child: RepaintBoundary(
            key: const ValueKey('shot'),
            child: MotionBackdrop(
              radius: BorderRadius.zero,
              child: Material(
                type: MaterialType.transparency,
                child: Padding(padding: const EdgeInsets.all(24), child: child),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
  }

  for (final l in AppLocale.values) {
    testWidgets('ټولې صحنې — ${l.code}', (t) async {
      final n = motionScenes().length;
      for (var i = 0; i < n; i++) {
        for (final m in moments) {
          await show(
            t,
            locale: l,
            MotionStage(
              key: ValueKey('$i-$m'),
              scenes: (() {
                appLocale = l;
                return motionScenes();
              })(),
              still: i * sceneSeconds + m,
            ),
          );
          expect(t.takeException(), isNull, reason: 'صحنه $i، $m ث');
          if (out.isEmpty) continue;
          await t.runAsync(() async {
            final box = t.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('shot')),
            );
            final img = await box.toImage();
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            File(
              '$out/${l.code}-$i-${'${(m * 10).round()}'.padLeft(2, '0')}.png',
            ).writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
      }
    });
  }
}
