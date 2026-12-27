import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:school_manager/data/db/backup.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:sqlite3/sqlite3.dart' show sqlite3;

void main() {
  late Directory work;
  late String dbPath;
  late String backupDir;
  late AppDatabase db;

  setUp(() async {
    work = await Directory.systemTemp.createTemp('sm-backup-');
    dbPath = p.join(work.path, 'school.db');
    backupDir = p.join(work.path, 'backups');
    db = AppDatabase.atPath(dbPath);

    // یو ریکارډ لیکو چې ډیټابیس واقعاً جوړ شي.
    await db
        .into(db.schools)
        .insert(SchoolsCompanion.insert(name: 'د نور لیسه'));
  });

  tearDown(() async {
    await db.close();
    if (await work.exists()) await work.delete(recursive: true);
  });

  // ═════════════════════════════════════════════════════════

  test('بیک‌اپ جوړېږي او سالم SQLite فایل دی', () async {
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
    );

    expect(r, isA<BackupOk>());
    final file = (r as BackupOk).file;
    expect(File(file.path).existsSync(), isTrue);
    expect(DatabaseFile.isValidSqlite(file.path), isTrue);
    expect(file.bytes, greaterThan(0));
  });

  test('**وروستي بدلونونه پکې دي** — WAL چیک‌پاینټ کار کوي', () async {
    // دا هغه ازموینه ده چې زما اصلي اندېښنه ازمويي: که WAL
    // چیک‌پاینټ نه وای، دا کرښه به له بیک‌اپ څخه بهر پاتې وه.
    await db
        .into(db.students)
        .insert(
          StudentsCompanion.insert(
            admissionNo: '1405-0001',
            firstName: 'احمد',
            fatherName: 'پلار',
            gender: 'male',
          ),
        );

    final r = await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
    );
    final path = (r as BackupOk).file.path;

    // بیک‌اپ پرانیزو او ګورو چې شاګرد پکې شته.
    final restored = AppDatabase.atPath(path);
    addTearDown(restored.close);

    final students = await restored.select(restored.students).get();
    expect(students, hasLength(1));
    expect(students.first.firstName, 'احمد');
  });

  test('بیک‌اپ یو بشپړ فایل دی — پر USB هېڅ اضافي فایل نه پاتې کېږي', () async {
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
    );
    final path = (r as BackupOk).file.path;
    // کتل (لکه د لیست یا بېرته راوستلو پر مهال) هم څه نه پرېږدي.
    expect(DatabaseFile.peek(path)?.hasSchool, isTrue);
    expect(Directory(backupDir).listSync().map((e) => p.basename(e.path)), [
      p.basename(path),
    ]);
  });

  test('د لیکلو پر مهال بیک‌اپ: کاپي د یوې شېبې بشپړ عکس دی', () async {
    // لکه یو موبایل چې د بیک‌اپ پر مهال حاضري لېږي.
    var stop = false;
    final writer = () async {
      for (var i = 0; !stop; i++) {
        await db.transaction(() async {
          for (var k = 0; k < 40; k++) {
            await db
                .into(db.students)
                .insert(
                  StudentsCompanion.insert(
                    admissionNo: 'W-$i-$k',
                    firstName: 'شاګرد ' * 20,
                    fatherName: 'پلار',
                    gender: 'male',
                  ),
                );
          }
        });
        // که نه، لیکونکی event loop ته هېڅ وار نه پرېږدي.
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    }();
    for (var n = 0; n < 5; n++) {
      final r = await DatabaseBackup.create(
        db: db,
        databasePath: dbPath,
        targetDir: backupDir,
        now: DateTime(2026, 5, 1, 8, n),
      );
      expect(r, isA<BackupOk>());
      final copy = sqlite3.open((r as BackupOk).file.path);
      final count = copy.select('SELECT COUNT(*) c FROM students').first['c'];
      copy.dispose();
      // نیمه ډله (transaction) هېڅکله نه راځي.
      expect((count as int) % 40, 0);
    }
    stop = true;
    await writer;
  });

  test('د ښوونځي نوم هم په بیک‌اپ کې دی', () async {
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
    );
    final restored = AppDatabase.atPath((r as BackupOk).file.path);
    addTearDown(restored.close);

    final school = await restored.select(restored.schools).getSingle();
    expect(school.name, 'د نور لیسه');
  });

  test('نه‌موجود ډیټابیس روښانه پیغام راکوي، نه استثنا', () async {
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: p.join(work.path, 'nope.db'),
      targetDir: backupDir,
    );
    expect(r, isA<BackupFailed>());
    expect((r as BackupFailed).reason, contains('ونه موندل'));
  });

  test('د بیک‌اپونو لیست نوی مخکې ترتیبوي', () async {
    for (var i = 0; i < 3; i++) {
      await DatabaseBackup.create(
        db: db,
        databasePath: dbPath,
        targetDir: backupDir,
        now: DateTime(2026, 5, 10 + i, 8),
      );
    }

    final list = await DatabaseBackup.list(backupDir);
    expect(list, hasLength(3));
    for (var i = 1; i < list.length; i++) {
      expect(
        list[i - 1].takenAt.isAfter(list[i].takenAt) ||
            list[i - 1].takenAt.isAtSameMomentAs(list[i].takenAt),
        isTrue,
      );
    }
  });

  test('د نوم بڼه د نېټې له مخې ده', () async {
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
      now: DateTime(2026, 5, 12, 9, 30, 5),
    );
    expect((r as BackupOk).file.name, 'school-backup-20260512-093005.db');
  });

  test('زاړه بیک‌اپونه پاکېږي، وروستي پاتې کېږي', () async {
    for (var i = 0; i < 8; i++) {
      await DatabaseBackup.create(
        db: db,
        databasePath: dbPath,
        targetDir: backupDir,
        now: DateTime(2026, 5, 1 + i, 8),
      );
    }

    final removed = await DatabaseBackup.prune(backupDir, keep: 5);
    expect(removed, 3);

    final left = await DatabaseBackup.list(backupDir);
    expect(left, hasLength(5));
    // وروستی باید پاتې وي.
    expect(left.first.name, contains('20260508'));
  });

  test('که شمېر تر کچې لږ وي، هېڅ نه پاکېږي', () async {
    await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
    );
    expect(await DatabaseBackup.prune(backupDir, keep: 30), 0);
    expect(await DatabaseBackup.list(backupDir), hasLength(1));
  });

  test('نه‌موجوده پوښۍ تشه لیسټ راګرځوي، نه ماتېږي', () async {
    final list = await DatabaseBackup.list(p.join(work.path, 'nowhere'));
    expect(list, isEmpty);
  });

  test('بې‌ربطه فایلونه له لیسټ څخه بهر پاتې کېږي', () async {
    await Directory(backupDir).create(recursive: true);
    await File(p.join(backupDir, 'notes.txt')).writeAsString('سلام');
    await File(p.join(backupDir, 'other.db')).writeAsString('x');

    await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
    );

    final list = await DatabaseBackup.list(backupDir);
    expect(list, hasLength(1));
    expect(list.first.name.startsWith(DatabaseBackup.prefix), isTrue);
  });

  test('د پوښۍ نه‌شتون خپله جوړېږي', () async {
    final deep = p.join(work.path, 'a', 'b', 'c');
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: deep,
    );
    expect(r, isA<BackupOk>());
    expect(Directory(deep).existsSync(), isTrue);
  });

  test('اندازه د لوستلو وړ بڼه لري', () {
    final at = DateTime(2026, 5, 12);
    expect(BackupFile(path: 'x', takenAt: at, bytes: 512).sizeLabel, '512 B');
    expect(BackupFile(path: 'x', takenAt: at, bytes: 4096).sizeLabel, '4 KB');
    expect(
      BackupFile(path: 'x', takenAt: at, bytes: 3 * 1024 * 1024).sizeLabel,
      '3.0 MB',
    );
  });

  // ═════════════════════════════════════════════════════════
  //  بېرته راوستل
  // ═════════════════════════════════════════════════════════

  Future<void> admin(AppDatabase d) => d
      .into(d.appUsers)
      .insert(
        AppUsersCompanion.insert(
          username: 'admin',
          fullName: 'مدیر',
          passwordHash: 'x',
          passwordSalt: 'x',
          role: 'admin',
        ),
      );
  Future<void> student(AppDatabase d, String no, {String? photo}) => d
      .into(d.students)
      .insert(
        StudentsCompanion.insert(
          admissionNo: no,
          firstName: 'احمد',
          fatherName: 'پلار',
          gender: 'male',
          photoPath: Value(photo),
        ),
      );
  Future<String> backup({DateTime? now}) async {
    final r = await DatabaseBackup.create(
      db: db,
      databasePath: dbPath,
      targetDir: backupDir,
      now: now,
    );
    return (r as BackupOk).file.path;
  }

  test('**بېرته راوستل:** زړه ډیټا راځي، اوسنۍ خوندي پاتې کېږي', () async {
    await admin(db);
    await student(db, '1405-0001');
    final file = await backup();

    // وروسته له بیک‌اپه: یو بل شاګرد — لا په WAL کې دی.
    await student(db, '1405-0002');
    await db.close();

    final r = await DatabaseBackup.restore(
      backupPath: file,
      databasePath: dbPath,
    );
    expect(r, isA<RestoreOk>(), reason: r is RestoreFailed ? r.reason : '');

    db = AppDatabase.atPath(dbPath);
    final now = await db.select(db.students).get();
    expect(now.map((s) => s.admissionNo), ['1405-0001']);

    // خوندي کاپي دواړه لري — حتی هغه چې یوازې په WAL کې و.
    final safety = AppDatabase.atPath((r as RestoreOk).safetyCopy!);
    addTearDown(safety.close);
    expect(await safety.select(safety.students).get(), hasLength(2));
  });

  test('**روغ ښکاري خو نه پرانیستل کېږي** ← مخکنی ډیټابیس بېرته', () async {
    await admin(db);
    await student(db, '1405-0001');
    final file = await backup();
    await student(db, '1405-0002');
    await db.close();
    // نسخه دروغ وایي: migration به د موجودې ستنې بیا زیاتولو ته ودرېږي.
    final raw = sqlite3.open(file)..userVersion = 11;
    raw.dispose();

    final r = await DatabaseBackup.restore(
      backupPath: file,
      databasePath: dbPath,
    );
    final safety = (r as RestoreOk).safetyCopy!;
    final broken = AppDatabase.atPath(dbPath);
    await expectLater(broken.select(broken.students).get(), throwsA(anything));
    await broken.close();

    await DatabaseBackup.undoRestore(safetyCopy: safety, databasePath: dbPath);
    db = AppDatabase.atPath(dbPath);
    expect(await db.select(db.students).get(), hasLength(2));
    expect(File(safety).existsSync(), isTrue);
  });

  test('خراب، تش، یا نوی فایل نه منل کېږي — اوسنۍ ډیټا نه بدلېږي', () async {
    await admin(db);
    await student(db, '1405-0001');
    final file = await backup();
    await db.close();
    final before = await File(dbPath).readAsBytes();

    Future<String> refused(String path) async {
      final r = await DatabaseBackup.restore(
        backupPath: path,
        databasePath: dbPath,
      );
      expect(r, isA<RestoreFailed>());
      expect(await File(dbPath).readAsBytes(), before);
      expect(File('$dbPath.new').existsSync(), isFalse);
      return (r as RestoreFailed).reason;
    }

    final text = p.join(work.path, 'x.db');
    await File(text).writeAsString('سلام' * 500);
    expect(await refused(text), contains('روغ ډیټابیس نه دی'));
    expect(await refused(p.join(work.path, 'no.db')), contains('ونه موندل'));
    expect(await refused(dbPath), contains('هماغه'));

    // تش ډیټابیس: نه ښوونځی، نه کارن.
    final empty = p.join(work.path, 'empty.db');
    final e = AppDatabase.atPath(empty);
    await e.select(e.schools).get();
    await e.close();
    expect(await refused(empty), contains('تش دی'));

    // د پروګرام له دې نسخې نوی.
    final raw = sqlite3.open(file)..userVersion = AppDatabase.version + 1;
    raw.dispose();
    expect(await refused(file), contains('نوې نسخه'));

    db = AppDatabase.atPath(dbPath);
  });

  test('زیانمن اوسنی ډیټابیس د بېرته راوستلو مخه نه نیسي', () async {
    await admin(db);
    await student(db, '1405-0001');
    final file = await backup();
    await db.close();
    await File(dbPath).writeAsBytes(List.filled(5000, 7));

    final r = await DatabaseBackup.restore(
      backupPath: file,
      databasePath: dbPath,
    );
    expect(r, isA<RestoreOk>());
    db = AppDatabase.atPath(dbPath);
    expect(await db.select(db.students).get(), hasLength(1));
  });

  test('انځورونه له بیک‌اپ سره ځي، او یوازې نوي کاپي کېږي', () async {
    await admin(db);
    final photos = Directory(p.join(work.path, 'photos', 'students'));
    await photos.create(recursive: true);
    final one = File(p.join(photos.path, '1405-0001.jpg'));
    await one.writeAsBytes([1, 2, 3]);
    final file = await backup();
    final mirror = p.join(backupDir, 'photos', 'students');
    expect(File(p.join(mirror, '1405-0001.jpg')).existsSync(), isTrue);

    expect(
      await DatabaseBackup.syncPhotos(from: work.path, to: backupDir),
      0,
      reason: 'هېڅ نه دي بدل شوي',
    );
    await File(p.join(photos.path, '1405-0002.jpg')).writeAsBytes([4]);
    expect(await DatabaseBackup.syncPhotos(from: work.path, to: backupDir), 1);

    // کمپیوټر خراب شو: انځورونه ورک دي ← له بیک‌اپه راځي.
    await db.close();
    await Directory(p.join(work.path, 'photos')).delete(recursive: true);
    await DatabaseBackup.restore(backupPath: file, databasePath: dbPath);
    expect(await one.readAsBytes(), [1, 2, 3]);
    db = AppDatabase.atPath(dbPath);
  });

  test('بل کمپیوټر ته لېږد: د انځورونو پتې پخپله سمېږي', () async {
    final dir = Directory(p.join(work.path, 'photos', 'students'));
    await dir.create(recursive: true);
    await File(p.join(dir.path, '1405-0001.jpg')).writeAsBytes([1]);
    // یو له ویندوزه، یو چې فایل يې نشته، یو بې‌انځوره.
    await student(
      db,
      '1405-0001',
      photo: r'D:\مدرسه\photos\students\1405-0001.jpg',
    );
    const gone = '/old/photos/students/1405-0009.jpg';
    await student(db, '1405-0009', photo: gone);
    await student(db, '1405-0010');

    expect(await DatabaseBackup.relinkPhotos(db, dbPath), 1);
    final paths = {
      for (final s in await db.select(db.students).get())
        s.admissionNo: s.photoPath,
    };
    expect(paths['1405-0001'], p.join(dir.path, '1405-0001.jpg'));
    expect(paths['1405-0009'], gone, reason: 'ورک فایل ته پته نه جوړوو');
    expect(paths['1405-0010'], isNull);
    expect(await DatabaseBackup.relinkPhotos(db, dbPath), 0);
  });

  test('ورځنی بیک‌اپ: په ورځ کې یو ځل، او ورکه USB پوښۍ نه جوړوي', () async {
    Future<BackupResult?> daily(DateTime at, [String? dir]) =>
        DatabaseBackup.daily(
          db: db,
          databasePath: dbPath,
          targetDir: dir ?? backupDir,
          now: at,
        );
    final usb = p.join(work.path, 'usb');
    expect(await daily(DateTime(2026, 5, 1, 8), usb), isNull);
    expect(Directory(usb).existsSync(), isFalse);

    await Directory(backupDir).create();
    expect(await daily(DateTime(2026, 5, 1, 8)), isA<BackupOk>());
    expect(await daily(DateTime(2026, 5, 1, 23, 59)), isNull);
    expect(await daily(DateTime(2026, 5, 2, 0, 1)), isA<BackupOk>());
    final all = await DatabaseBackup.list(backupDir);
    // وخت له نومه لوستل کېږي — د USB کاپي د فایل وخت بدلوي.
    expect(all.map((b) => b.takenAt), [
      DateTime(2026, 5, 2, 0, 1),
      DateTime(2026, 5, 1, 8),
    ]);
  });
}
