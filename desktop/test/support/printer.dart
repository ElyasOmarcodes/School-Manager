import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
// د چاپګر پر ځای یو نیوونکی — د اصلي تڼۍ اصلي PDF.
// ignore: implementation_imports
import 'package:printing/src/interface.dart';

/// په ازموینو کې چاپګر نشته: دا د هغه پر ځای PDF نیسي، او د کتنې
/// انځور په `pdftoppm` جوړوي — نو کړکۍ هماغه پاڼې ښیي چې چاپېږي.
class FakePrinter extends PrintingPlatform {
  Uint8List? last;
  bool accept = true;

  static FakePrinter install() {
    final p = FakePrinter();
    PrintingPlatform.instance = p;
    return p;
  }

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
    return accept;
  }

  @override
  Stream<PdfRaster> raster(
    Uint8List document,
    List<int>? pages,
    double dpi,
  ) async* {
    final dir = Directory.systemTemp.createTempSync('raster');
    try {
      final f = File('${dir.path}/a.pdf')..writeAsBytesSync(document);
      final r = Process.runSync('pdftoppm', [
        '-r',
        '$dpi',
        '-png',
        f.path,
        '${dir.path}/p',
      ]);
      if (r.exitCode != 0) throw StateError('${r.stderr}');
      final files =
          dir
              .listSync()
              .whereType<File>()
              .where((x) => x.path.endsWith('.png'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      for (final x in files) {
        final i = img
            .decodePng(x.readAsBytesSync())!
            .convert(numChannels: 4, alpha: 255);
        yield PdfRaster(
          i.width,
          i.height,
          i.getBytes(order: img.ChannelOrder.rgba),
        );
      }
    } finally {
      dir.deleteSync(recursive: true);
    }
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
