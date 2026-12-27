import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// د ساتل شوي انځور **کوچنۍ** ضلع (پیکسل). د کارت انځور ۲۵ × ۳۲ mm دی — په
/// ۶۰۰ DPI کې ۵۹۰ × ۷۵۶؛ نو تر دې لوی یوازې ځای نیسي. کوچنۍ ضلع ځکه چې
/// د کیمرې پلن عکس له دواړو خواوو پرې کېږي.
const photoShortSide = 800;

/// لوی عکسونه کوچني کوي — د تلیفون یو عکس ۴–۸ MB دی، او د ۸۵۰ شاګردانو
/// بیک‌اپ به ۵ GB شوی و. کوچني، یا هغه چې نه لوستل کېږي، هماغسې پاتې کېږي.
///
/// د تلیفون عکس ډېر وخت پروت وي او یوازې یوه EXIF نښه وايي چې ودروه يې؛
/// دلته يې په رښتیا دروو، چې هر ځای (پرده، چاپ، موبایل) یو شان وي.
({Uint8List bytes, String ext}) shrinkPhoto(Uint8List bytes, String ext) {
  try {
    final info = img.findDecoderForData(bytes)?.startDecode(bytes);
    if (info == null ||
        math.min(info.width, info.height) <= photoShortSide) {
      return (bytes: bytes, ext: ext);
    }
    var full = img.decodeImage(bytes);
    if (full == null) return (bytes: bytes, ext: ext);
    if (full.hasPalette) full = full.convert(numChannels: full.numChannels);
    final upright = img.bakeOrientation(full);
    final wide = upright.width >= upright.height;
    final small = img.copyResize(
      upright,
      width: wide ? null : photoShortSide,
      height: wide ? photoShortSide : null,
      interpolation: img.Interpolation.average,
    );
    // روڼ شالید (لوګو) یوازې PNG ساتي؛ عکس په JPEG کې لس ځله کوچنی دی.
    final clear =
        small.hasAlpha && small.any((px) => px.a < px.maxChannelValue);
    return clear
        ? (bytes: img.encodePng(small), ext: 'png')
        : (bytes: img.encodeJpg(small, quality: 88), ext: 'jpg');
  } on Object {
    // نا اشنا فایل — پرته له بدلونه يې ساتو.
    return (bytes: bytes, ext: ext);
  }
}

/// د شاګردانو د انځورونو ذخیره — **د ډیټابیس تر څنګ**.
///
/// **ولې انځور په ډیټابیس کې نه ساتو؟**
/// د ۸۵۰ شاګردانو انځورونه ~۱۵۰MB دي. که په SQLite کې وای، هر
/// بیک‌اپ به ۱۵۰MB و، هر لوستل به يې حافظې ته راووړ، او د WAL
/// فایل به لوی شوی و. د فایل مسیر یوازې څو بایټه دی؛ فایل خپله د
/// ډیټابیس تر څنګ په یوه پوښۍ کې پروت دی، نو بیک‌اپ او کاپي کول
/// دواړه ساده دي.
///
/// جوړښت:
/// ```
/// <د ډیټابیس پوښۍ>/photos/students/1405-0423.jpg
/// ```
/// نوم د داخلې نمبر دی، نه د ډیټابیس id — نو که چا په لاس پوښۍ
/// پرانیسته، پوهېږي چې کوم انځور د چا دی.
class PhotoStore {
  /// د ډیټابیس د فایل مسیر — پوښۍ ترې اخیستل کېږي.
  final String databasePath;

  /// `students` | `teachers` | `staff` — هر یو خپله پوښۍ لري.
  final String kind;

  const PhotoStore(this.databasePath, {this.kind = 'students'});

  Directory get root =>
      Directory(p.join(p.dirname(databasePath), 'photos', kind));

  /// د یوه شاګرد د انځور مسیر — که وي.
  File? find(String admissionNo) {
    if (!root.existsSync()) return null;
    for (final ext in const ['jpg', 'jpeg', 'png']) {
      final f = File(p.join(root.path, '$admissionNo.$ext'));
      if (f.existsSync()) return f;
    }
    return null;
  }

  /// یو بهرنی فایل د ډیټابیس پوښۍ ته کاپي کوي او نوی مسیر راګرځوي.
  ///
  /// **کاپي، نه تړاو.** که يې یوازې مسیر ساتلی وای، کارن به د خپل
  /// ډیسکټاپ انځور غوره کړی و او سبا يې چې ړنګ کړ، پروفایل به تش
  /// شوی و. کاپي کول دا ډاډ ورکوي چې ډیټابیس بشپړ دی.
  Future<String> saveFile(String admissionNo, File source) async {
    final ext = p.extension(source.path).toLowerCase().replaceFirst('.', '');
    final safe = const {'jpg', 'jpeg', 'png'}.contains(ext) ? ext : 'jpg';
    return saveBytes(admissionNo, await source.readAsBytes(), ext: safe);
  }

  /// د ښوونځي لوګو — `photos/school/logo-<وخت>.png`.
  ///
  /// نوم هر ځل نوی دی: Flutter انځور د پتې له مخې په حافظه کې ساتي، نو
  /// هماغه نوم به زوړ انځور ښوده.
  Future<String> saveLogo(File source) async {
    final dir = Directory(p.join(p.dirname(databasePath), 'photos', 'school'));
    await dir.create(recursive: true);
    final logo = await _shrink(
      await source.readAsBytes(),
      p.extension(source.path).toLowerCase().replaceFirst('.', ''),
    );
    final target = p.join(
      dir.path,
      'logo-${DateTime.now().millisecondsSinceEpoch}.${logo.ext}',
    );
    await File(target).writeAsBytes(logo.bytes, flush: true);
    return target;
  }

  /// د کیمرې څخه راغلي خام بایټونه ساتي.
  Future<String> saveBytes(
    String admissionNo,
    Uint8List bytes, {
    String ext = 'jpg',
  }) async {
    final photo = await _shrink(bytes, ext);
    return _write(admissionNo, photo.ext, photo.bytes);
  }

  /// په جلا isolate کې — د لوی عکس لوستل به کړکۍ یوه ثانیه کنګل کړې وه.
  static Future<({Uint8List bytes, String ext})> _shrink(
    Uint8List bytes,
    String ext,
  ) => bytes.length < 60 * 1024
      ? Future.value((bytes: bytes, ext: ext))
      : Isolate.run(() => shrinkPhoto(bytes, ext));

  Future<String> _write(String admissionNo, String ext, List<int> bytes) async {
    await root.create(recursive: true);

    // زاړه بڼې پاکوو — که نه، یو شاګرد به دوه انځوره درلودل
    // (`.png` او `.jpg`) او `find()` به تل لومړی موندلی.
    for (final old in const ['jpg', 'jpeg', 'png']) {
      if (old == ext) continue;
      final f = File(p.join(root.path, '$admissionNo.$old'));
      if (f.existsSync()) await f.delete();
    }

    final target = File(p.join(root.path, '$admissionNo.$ext'));
    await target.writeAsBytes(bytes, flush: true);
    return target.path;
  }

  Future<void> remove(String admissionNo) async {
    final f = find(admissionNo);
    if (f != null) await f.delete();
  }

  /// کله چې د داخلې نمبر بدل شي، انځور هم ورسره ځي.
  Future<String?> rename(String from, String to) async {
    final f = find(from);
    if (f == null) return null;
    final target = p.join(root.path, '$to${p.extension(f.path)}');
    final moved = await f.rename(target);
    return moved.path;
  }
}
