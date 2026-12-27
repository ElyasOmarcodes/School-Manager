import 'numerals.dart';

/// **یو لټون د ټول پروګرام لپاره.** کارن باید د لیک په کوچنیو توپیرونو
/// کې بند پاتې نه شي:
///
///   • **هره کلیمه جلا:** «احمد نوري»، «نوري احمد» او «احمد محمود» (نوم
///     او د پلار نوم) ټول هماغه شاګرد مومي — پخوا یوازې یوه کلیمه لیکل
///     کېدای شوه؛
///   • ي/ی/ې/ۍ، ك/ک، ګ/گ، ة/ه، أ/ا یو دي؛ نیم‌واټن او زورونه نه شمېرل کېږي؛
///   • ختیځې او لاتیني شمېرې یو دي (۱۴۰۵-۰۰۰۱).
///
/// په SQL کې `hit(متن, ?)` ده — د ډیټابیس د پرانیستلو پر مهال ثبتېږي.
String foldText(String s) {
  final b = StringBuffer();
  for (final r in Numerals.toLatin(s).toLowerCase().runes) {
    switch (r) {
      case 0x64A || 0x649 || 0x6D0 || 0x6CD || 0x626: // ي ى ې ۍ ئ
        b.write('ی');
      case 0x643: // ك
        b.write('ک');
      case 0x6AB: // ګ
        b.write('گ');
      case 0x629 || 0x6C0 || 0x6C2: // ة ۀ
        b.write('ه');
      case 0x623 || 0x625 || 0x622 || 0x671: // أ إ آ ٱ
        b.write('ا');
      case 0x624: // ؤ
        b.write('و');
      case 0x200C || 0x200D || 0x200E || 0x200F || 0x640: // نیم‌واټن، تطویل
      case >= 0x64B && <= 0x65F: // زور، زېر، پېښ…
        break;
      default:
        b.writeCharCode(r);
    }
  }
  return b.toString();
}

String? _lastQuery;
List<String> _lastWords = const [];

List<String> _words(String query) {
  if (query == _lastQuery) return _lastWords;
  _lastQuery = query;
  return _lastWords = foldText(
    query,
  ).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
}

/// ایا د [query] ټولې کلیمې په [text] کې شته؟ تش لټون هر څه مومي.
bool textHit(String text, String query) {
  final words = _words(query);
  if (words.isEmpty) return true;
  final t = foldText(text);
  return words.every(t.contains);
}
