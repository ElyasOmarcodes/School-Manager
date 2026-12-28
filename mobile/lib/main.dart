import 'package:flutter/material.dart';

import 'app.dart';
import 'core/alerts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final engine = await openEngine();
  runApp(SchoolApp(engine: engine));
}
