import 'dart:io';

import 'package:flutter/widgets.dart';

/// د ډیسک انځور — **یوازې د ښودلو په اندازه** حافظې ته راځي.
///
/// د تلیفون یو ۱۲ میګاپیکسله عکس په حافظه کې ۴۸ MB نیسي؛ که د شاګردانو
/// لیست شل داسې کرښې ښيي، یو عادي کمپیوټر پرې دروند شي — پداسې حال کې
/// چې پر پرده يې ۳۶ پیکسله ځای دی.
///
/// [size] د ښودلو لویه ضلع ده؛ درې ځله ډېر اخلو — د ډېر کثافت پردو او د
/// `cover` لپاره (چې کوچنۍ ضلع باید ډکه کړي). کوچنی انځور نه لویېږي.
ImageProvider sizedPhoto(File file, {required double size}) {
  final px = (size * 3).ceil();
  return ResizeImage(
    FileImage(file),
    width: px,
    height: px,
    policy: ResizeImagePolicy.fit,
  );
}
