import 'code.dart';

/// هغه لینک چې والدینو ته ځي: `https://پوست‌بکس/j#4821903511726608`.
///
/// کوډ له `#` وروسته دی — براوزر دا برخه **هېڅکله** سرور ته نه لېږي، نو
/// حتی د پوست‌بکس خاوند هم کوډ نه ویني.
class InviteLink {
  /// د پوست‌بکس (یا په ښوونځي کې د کمپیوټر) پته؛ `null` = یوازې کوډ و.
  final Uri? base;
  final String code;
  const InviteLink(this.code, {this.base});

  /// `schoollink://` — هغه لینک چې براوزر پرې اپ پرانیزي.
  static const scheme = 'schoollink';

  String get url => '${trimBase(base!)}/j#$code';
  Uri get appUri => Uri(
    scheme: scheme,
    host: 'join',
    queryParameters: {'c': code, if (base != null) 'u': trimBase(base!)},
  );

  /// له هرې متنې لینک یا کوډ راباسي — سکین شوی QR، له واټساپه کاپي شوې
  /// ټوله کرښه، یا په لاس لیکل شوې شمېرې.
  static InviteLink? parse(String text) {
    final t = text.trim();
    for (final m in RegExp(r'[a-zA-Z][a-zA-Z0-9+.-]*://\S+').allMatches(t)) {
      final u = Uri.tryParse(m[0]!);
      if (u == null) continue;
      if (u.scheme == scheme) {
        final code = InviteCode.clean(u.queryParameters['c'] ?? '');
        if (code == null) continue;
        final b = Uri.tryParse(u.queryParameters['u'] ?? '');
        return InviteLink(code, base: _web(b) ? b : null);
      }
      final code = InviteCode.clean(u.fragment);
      if (code == null || !_web(u)) continue;
      final path = u.path.endsWith('/j')
          ? u.path.substring(0, u.path.length - 2)
          : '';
      return InviteLink(
        code,
        base: Uri(
          scheme: u.scheme,
          host: u.host,
          port: u.hasPort ? u.port : null,
          path: path,
        ),
      );
    }
    final code = InviteCode.clean(t);
    return code == null ? null : InviteLink(code);
  }

  static bool _web(Uri? u) =>
      u != null &&
      (u.scheme == 'https' || u.scheme == 'http') &&
      u.hasAuthority;

  static String trimBase(Uri u) {
    final s = u.toString();
    return s.endsWith('/') ? s.substring(0, s.length - 1) : s;
  }
}
