// ═══════════════════════════════════════════════════════════
//  **د ټول پروګرام ریښتینی ازموینه — پر اصلي وینډو.**
//
//  دا ازموینه په fake ساعت کې نه ځغلي: اصلي پروګرام پرانیزي، یوه
//  اصلي SQLite فایل کاروي، د کارن په څېر کېکاږي او لیکي، او د هر
//  ګام وروسته د سکرین عکس اخلي. هره تېروتنه (exception، د Flutter
//  layout تېروتنه، یا ورک شوی تڼۍ) ثبتېږي او په پای کې راپور جوړېږي.
//
//  ځغلول — یو ځل build، بیا څلور برخې یوځای:
//    bash tool/walkthrough.sh /path/to/out
//  یا ټولې برخې پرله‌پسې:
//    xvfb-run -a -s "-screen 0 1440x900x24" flutter test \
//      integration_test/walkthrough_test.dart -d linux \
//      --dart-define=E2E_DB=$PWD/build/demo/school.db \
//      --dart-define=E2E_OUT=/path/to/out
// ═══════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

// ignore: depend_on_referenced_packages
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
// ignore: implementation_imports
import 'package:printing/src/interface.dart';
import 'package:school_manager/app.dart';
import 'package:school_manager/core/config/app_config.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/features/shell/sidebar.dart';
import 'package:sqlite3/sqlite3.dart' as sq;
import 'package:window_manager/window_manager.dart';

import 'walkthrough_steps.dart';

/// لومړی د پروسې چاپېریال (`tool/walkthrough.sh`)، بیا `--dart-define`.
String _env(String key, String fallback) =>
    Platform.environment[key] ??
    (fallback.isEmpty ? throw StateError('$key نشته') : fallback);

final _db = _env('E2E_DB', const String.fromEnvironment('E2E_DB'));
final _out = _env(
  'E2E_OUT',
  const String.fromEnvironment('E2E_OUT', defaultValue: 'build/e2e'),
);

/// یوازې یوه برخه (`a`…`d`)، یا ټولې.
final _part = _env(
  'E2E_PART',
  const String.fromEnvironment('E2E_PART', defaultValue: 'all'),
);

/// چاپګر نشته: PDF نیسو، خو د کتنې انځورونه **ریښتینی** کتابتون جوړوي.
class CatchPrinter extends PrintingPlatform {
  final PrintingPlatform real;
  Uint8List? last;
  CatchPrinter(this.real);

  @override
  Future<bool> layoutPdf(
    Printer? printer,
    LayoutCallback onLayout,
    String name,
    PdfPageFormat format,
    bool dynamicLayout,
    bool usePrinterSettings,
    OutputType outputType,
    bool forceCustomPrintPaper,
    bool windowsModernDialog,
  ) async {
    last = await onLayout(format);
    return true;
  }

  @override
  Stream<PdfRaster> raster(Uint8List document, List<int>? pages, double dpi) =>
      real.raster(document, pages, dpi);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// د عامل سیسټم د «فایل وټاکئ» کړکۍ په Xvfb کې کېکاږل کېدی نه شي — نو
/// ځواب يې ګام ټاکي؛ پاتې هر څه (فایلونه، ډیټابیس) ریښتیني دي.
class PickFiles extends FileSelectorPlatform {
  String? next;

  String? _take() {
    final v = next;
    next = null;
    return v;
  }

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    final v = _take();
    return v == null ? null : XFile(v);
  }

  @override
  Future<String?> getDirectoryPath({
    String? initialDirectory,
    String? confirmButtonText,
  }) async => _take();
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('walkthrough', (tester) async {
    final out = Directory(_out)..createSync(recursive: true);
    final w = Walker(tester, out);

    // د Flutter تېروتنې راټولوو، نه دا چې ازموینه په لومړۍ کې ودریږي.
    final previous = FlutterError.onError;
    FlutterError.onError = (d) => w.flutterErrors.add(
      '${d.exceptionAsString().split('\n').first} '
      '(${d.library ?? ''}${d.context == null ? '' : ' — ${d.context}'})',
    );

    try {
      // ── یوه پاکه کاپي، چې اصلي ډیمو خراب نه شي ──────────────
      final dbCopy = File('${out.path}/school.db');
      File(_db).copySync(dbCopy.path);
      await _prepareImages(dbCopy.path);

      await windowManager.ensureInitialized();
      await windowManager.setSize(const Size(1440, 900));
      await windowManager.setPosition(Offset.zero);

      final store = ConfigStore();
      // برخه `e` نوی کمپیوټر دی: هېڅ تنظیم، هېڅ ډیټابیس.
      final cfg = _part == 'e'
          ? const AppConfig()
          : AppConfig(
              databasePath: dbCopy.absolute.path,
              setupComplete: true,
              calendar: 'jalali',
              locale: 'ps',
              themeMode: 'light',
            );
      await store.save(cfg);

      await tester.pumpWidget(
        SchoolManagerApp(store: store, initialConfig: cfg),
      );
      await w.settle(2500);

      w
        ..dbPath = dbCopy.absolute.path
        ..store = store
        ..printer = CatchPrinter(PrintingPlatform.instance);
      PrintingPlatform.instance = w.printer;
      FileSelectorPlatform.instance = w.picker;
      await runSteps(w, _part);
    } catch (e, st) {
      w.fail('FATAL', '$e\n$st');
    } finally {
      FlutterError.onError = previous;
      File('${out.path}/report.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(w.results),
      );
      // د جلا پروسې په توګه: وینډو پخپله نه تړل کېږي.
      if (Platform.environment['E2E_EXIT'] == '1') {
        exit(w.results.every((r) => r.ok) ? 0 : 1);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 40)));
}

/// **د یوه ګام پایله** — نوم، حالت، یادونه، عکس.
class StepResult {
  final String area;
  final String name;
  bool ok = true;
  final List<String> notes = [];
  String? shot;
  StepResult(this.area, this.name);

  Map<String, dynamic> toJson() => {
    'area': area,
    'name': name,
    'ok': ok,
    'notes': notes,
    'shot': shot,
  };
}

class Walker {
  final WidgetTester t;
  final Directory out;
  final List<String> flutterErrors = [];
  final List<StepResult> results = [];
  late String dbPath;
  late final CatchPrinter printer;
  final picker = PickFiles();
  late final ConfigStore store;
  int _shotNo = 0;

  Walker(this.t, this.out);

  /// له ډیټابیس نېغ پوښتنه — چې پوه شو پر پرده لیدل شوی کار رښتیا
  /// ثبت شو، که یوازې ښکاري.
  Object? sql(String q, [List<Object?> args = const []]) {
    final d = sq.sqlite3.open(dbPath, mode: sq.OpenMode.readOnly);
    try {
      return d.select(q, args).firstOrNull?.values.first;
    } finally {
      d.dispose();
    }
  }

  int count(String q, [List<Object?> args = const []]) =>
      (sql(q, args) as num?)?.toInt() ?? 0;

  /// هغه PDF چې وروستۍ د چاپ تڼۍ جوړ کړ — پاڼې يې شمېري او انځور
  /// يې جوړوي چې په سترګو وکتل شي.
  Future<int> printed(String name) async {
    for (var i = 0; i < 60 && printer.last == null; i++) {
      await settle(150);
    }
    final b = printer.last;
    printer.last = null;
    if (b == null) return 0;
    final f = File('${out.path}/$name.pdf')..writeAsBytesSync(b);
    final info = await Process.run('pdfinfo', [f.path]);
    await Process.run('pdftoppm', [
      '-png',
      '-r',
      '80',
      '-l',
      '3',
      f.path,
      '${out.path}/pdf-$name',
    ]);
    final m = RegExp(r'Pages:\s+(\d+)').firstMatch('${info.stdout}');
    return m == null ? 0 : int.parse(m[1]!);
  }

  // ── وخت ─────────────────────────────────────────────────

  /// **ریښتینی انتظار** — پرته له pumpAndSettle، ځکه چې ځینې
  /// انیمیشنونه (ژوندۍ نښه، د ټکر رپېدل) هېڅکله نه ودرېږي.
  Future<void> settle([int ms = 600]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await t.pump();
    }
  }

  // ── لټون ────────────────────────────────────────────────

  bool has(String text) => find.text(text).evaluate().isNotEmpty;
  bool hasPart(String text) => find.textContaining(text).evaluate().isNotEmpty;

  Future<void> waitFor(Finder f, {int ms = 6000}) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      if (f.evaluate().isNotEmpty) return;
      await settle(120);
    }
    throw StateError('ونه موندل شو: $f');
  }

  // ── عمل ─────────────────────────────────────────────────

  Future<void> tap(Finder f, {int wait = 700, bool last = false}) async {
    await waitFor(f);
    final target = last ? f.last : f.first;
    await t.ensureVisible(target);
    await settle(150);
    await t.tap(target, warnIfMissed: false);
    await settle(wait);
  }

  Future<void> tapText(String text, {int wait = 700, bool last = false}) =>
      tap(find.text(text), wait: wait, last: last);

  Future<void> tapIcon(IconData icon, {int wait = 700}) =>
      tap(find.byIcon(icon), wait: wait);

  /// د یوې تڼۍ لټون چې دا متن لري — FilledButton، OutlinedButton…
  Finder button(String text) => find.ancestor(
    of: find.text(text),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );

  Future<void> enter(Finder field, String text) async {
    await waitFor(field);
    await t.ensureVisible(field.first);
    // `enterText` ګڼي چې خانه لا فعاله ده، که څه هم تڼۍ يې فوکس اخیستی وي.
    t
        .state<EditableTextState>(
          find
              .descendant(
                of: field.first,
                matching: find.byType(EditableText),
                matchRoot: true,
              )
              .first,
        )
        .requestKeyboard();
    await t.pump();
    await t.enterText(field.first, text);
    await settle(400);
  }

  Finder field(String label) => find.byWidgetPredicate(
    (w) =>
        w is TextField &&
        (w.decoration?.labelText == label || w.decoration?.hintText == label),
  );

  /// د `LabeledField` دننه د لیکلو خانه.
  Finder labeled(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is LabeledField && w.label == label),
    matching: find.byType(TextField),
  );

  /// د خلاصې کړکۍ اصلي تڼۍ (ثبت، جوړ يې کړه…).
  Future<void> save({int wait = 1500}) => tap(
    find.descendant(
      of: find.byType(AppDialog),
      matching: find.byType(FilledButton),
    ),
    wait: wait,
    last: true,
  );

  /// د کس لټون: نوم ولیکه، لومړی ځواب وټاکه.
  Future<void> person(String hint, String name) async {
    await enter(field(hint), name);
    await settle(700);
    await tap(
      find.descendant(
        of: find.byType(PersonPicker),
        matching: find.byType(InkWell),
      ),
      wait: 500,
    );
  }

  /// سایډبار سر ته سکرول — ځکه چې `ListView` یوازې ښکاره توکي جوړوي.
  Future<void> sidebarTop() async {
    final sc = find.descendant(
      of: find.byType(Sidebar),
      matching: find.byType(Scrollable),
    );
    if (sc.evaluate().isEmpty) return;
    await t.drag(sc.first, const Offset(0, 3000), warnIfMissed: false);
    await settle(400);
  }

  /// یو سایډبار توکی ښکاره کوي — سر ته ځي، بیا ښکته لټوي.
  Future<Finder> sidebarItem(String label, {bool last = false}) async {
    final side = find.byType(Sidebar);
    final f = find.descendant(of: side, matching: find.text(label));
    if (f.evaluate().isNotEmpty) return f;
    await sidebarTop();
    final sc = find.descendant(of: side, matching: find.byType(Scrollable));
    for (var i = 0; i < 12 && f.evaluate().isEmpty; i++) {
      await t.drag(sc.first, const Offset(0, -160), warnIfMissed: false);
      await settle(250);
    }
    return f;
  }

  /// **د سایډبار له لارې تګ** — لکه کارن.
  Future<void> nav(String parent, [String? child]) async {
    await tap(await sidebarItem(parent), wait: 900);
    if (child != null) {
      // که د فرعي توکي نوم د مور سره یو وي، فرعي وروستی دی.
      await tap(await sidebarItem(child), wait: 1100, last: true);
    }
  }

  Future<void> esc() async {
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(500);
  }

  bool get dialogOpen =>
      find.byType(Dialog).evaluate().isNotEmpty ||
      find.byType(AlertDialog).evaluate().isNotEmpty;

  /// د ډیالوګ بندول — لومړی «لغوه»، بیا «بندول»، بیا Esc.
  Future<void> closeDialog() async {
    for (final label in const ['لغوه', 'بندول', 'بېرته']) {
      final f = find.descendant(
        of: find.byWidgetPredicate((w) => w is Dialog || w is AlertDialog),
        matching: find.text(label),
      );
      if (f.evaluate().isNotEmpty) {
        await tap(f, wait: 600, last: true);
        if (!dialogOpen) return;
      }
    }
    if (dialogOpen) await esc();
  }

  // ── عکس ─────────────────────────────────────────────────

  Future<String> shot(String name) async {
    await settle(250);
    _shotNo++;
    final file = '${out.path}/${_shotNo.toString().padLeft(3, '0')}-$name.png';
    await Process.run('import', ['-window', 'root', file]);
    return file;
  }

  // ── ګام ─────────────────────────────────────────────────

  void fail(String area, String note) {
    final r = StepResult(area, 'تېروتنه')..ok = false;
    r.notes.add(note);
    results.add(r);
  }

  /// **یو ګام** — که exception وغورځي یا د Flutter تېروتنه راشي،
  /// ګام ❌ کېږي خو ازموینه دوام کوي.
  Future<StepResult> step(
    String area,
    String name,
    Future<void> Function(StepResult r) body, {
    bool screenshot = true,
  }) async {
    final r = StepResult(area, name);
    final before = flutterErrors.length;
    stdout.writeln('▶ $area — $name');
    try {
      await body(r).timeout(const Duration(seconds: 90));
    } catch (e) {
      r.ok = false;
      r.notes.add('exception: ${e.toString().split('\n').take(3).join(' ')}');
    }
    // هغه تېروتنې چې Flutter د tester دننه نیسي.
    final caught = t.takeException();
    if (caught != null) {
      r.ok = false;
      r.notes.add('flutter: ${caught.toString().split('\n').first}');
    }
    if (flutterErrors.length > before) {
      r.ok = false;
      r.notes.addAll(flutterErrors.sublist(before).take(4));
    }
    if (screenshot) {
      r.shot = await shot('step');
    }
    // پاتې ډیالوګ نور ګامونه خرابوي.
    if (dialogOpen) await closeDialog();
    results.add(r);
    stdout.writeln('${r.ok ? '  ✅' : '  ❌'} ${r.notes.join(' | ')}');
    return r;
  }

  /// د یوې شرطي پایلې ثبت — که ناسم وي، ګام ❌ کېږي.
  void expect(StepResult r, bool cond, String what) {
    if (cond) {
      r.notes.add('✓ $what');
    } else {
      r.ok = false;
      r.notes.add('✗ $what');
    }
  }
}

/// **ریښتیني انځورونه او لوګو** — چې کارتونه په اصلي پروګرام کې له
/// انځور سره وکتل شي (د ډیمو ډیټابیس انځورونه نه لري).
Future<void> _prepareImages(String path) async {
  final photo = File('test/fixtures/sample_photo.png').absolute.path;
  final logo = File('test/fixtures/sample_logo.png').absolute.path;
  final db = AppDatabase.atPath(path);
  try {
    await db.customStatement(
      'UPDATE schools SET logo_path = ?, '
      "address = COALESCE(address, 'کابل، د خیرخانې مېنه، دریمه برخه'), "
      "phone = COALESCE(phone, '0788123456')",
      [logo],
    );
    await db.customStatement(
      'UPDATE students SET photo_path = ?, blood_group = '
      "CASE id % 4 WHEN 0 THEN 'O+' WHEN 1 THEN 'A+' WHEN 2 THEN 'B-' "
      "ELSE 'AB+' END WHERE id IN (SELECT id FROM students ORDER BY id LIMIT 12)",
      [photo],
    );
    await db.customStatement(
      'UPDATE teachers SET photo_path = ? '
      'WHERE id IN (SELECT id FROM teachers ORDER BY id LIMIT 6)',
      [photo],
    );
    await db.customStatement(
      'UPDATE staff_members SET photo_path = ? '
      'WHERE id IN (SELECT id FROM staff_members ORDER BY id LIMIT 4)',
      [photo],
    );
  } finally {
    await db.close();
  }
}
