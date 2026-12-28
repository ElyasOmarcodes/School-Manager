import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/theme/app_theme.dart';

/// **د تورو ترمنځ واټن په پښتو کې منع دی.**
///
/// `letterSpacing` نښلېدونکي توري سره بېلوي (مثبت) یا یو پر بل راولي
/// (منفي). Material يې په تلواله توګه لري — نو ټیم يې صفر کوي، او په کوډ
/// کې يې یوازې لاتیني کوډونه (د داخلې نمبر، د نښلولو کوډ) کارولی شي.
void main() {
  for (final b in Brightness.values) {
    testWidgets('د ټیم هر لیک بې له واټن دی — ${b.name}', (t) async {
      late TextTheme theme;
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(b),
          home: Builder(
            builder: (c) {
              theme = Theme.of(c).textTheme;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final s in [
        theme.displaySmall,
        theme.headlineMedium,
        theme.titleLarge,
        theme.titleMedium,
        theme.titleSmall,
        theme.bodyLarge,
        theme.bodyMedium,
        theme.bodySmall,
        theme.labelLarge,
        theme.labelMedium,
        theme.labelSmall,
      ]) {
        expect(s!.letterSpacing, 0);
        expect(s.fontFamily, AppTheme.fontFamily);
      }
    });
  }

  test('په کوډ کې واټن یوازې د لاتیني کوډونو لپاره', () {
    const allowed = {
      'attendance_page.dart',
      'recovery_dialog.dart',
      'invite_slips.dart',
      'link_status.dart',
    };
    final found = {
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            RegExp(r'letterSpacing: (?!0[,)])').hasMatch(f.readAsStringSync()))
          f.uri.pathSegments.last,
    };
    expect(found.difference(allowed), isEmpty);
  });
}
