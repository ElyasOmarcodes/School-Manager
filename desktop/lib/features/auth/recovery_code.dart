import 'dart:math';

import '../../core/utils/numerals.dart';

/// **د ژغورنې کوډ:** `7KQ2-M9XA-…` — څلور ډلې، د کاغذ لپاره.
///
/// بې له `I`، `O`، `0` او `1`: په لاس لیکل شوی کوډ باید سم ولوستل شي.
/// ۱۶ توري × ۵ بټه = ۸۰ بټه — په اټکل نه موندل کېږي.
class RecoveryCode {
  const RecoveryCode._();

  static const _letters = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const length = 16;

  static String create([Random? random]) {
    final r = random ?? Random.secure();
    final raw = List.generate(length, (_) => _letters[r.nextInt(32)]).join();
    return [
      for (var i = 0; i < length; i += 4) raw.substring(i, i + 4),
    ].join('-');
  }

  /// لکه څنګه چې پرتله کېږي: کوچني توري، واټنونه او ختیځې شمېرې مهمې نه دي.
  static String plain(String typed) => Numerals.toLatin(
    typed,
  ).toUpperCase().replaceAll(RegExp('[^$_letters]'), '');

  static bool complete(String typed) => plain(typed).length == length;
}
