@Tags(['screenshots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/demo.dart';
import 'support/pages.dart';

/// **هره نوې پاڼه، په اصلي چوکاټ کې، د ډیمو له ډیټا سره.**
///
/// هر عکس دوه شیان ازمویي: پاڼه پرته له تېروتنې جوړېږي (overflow د
/// Flutter ازموینه ماتوي)، او ښکاره بڼه يې نه بدلېږي.
void main() {
  setUpAll(prepareDemo);
  tearDownAll(disposeDemo);

  registerPages(
    (name, route, {brightness = Brightness.light, act}) => testWidgets(
      '$name — $route',
      (t) => shootRoute(t, name, route, brightness: brightness, act: act),
    ),
  );
}
