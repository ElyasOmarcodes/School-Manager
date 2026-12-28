import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/pdf_kit.dart';
import '../../core/widgets/form_kit.dart';
import '../../data/db/database.dart';
import '../welcome/welcome_frame.dart';
import 'auth_service.dart';
import 'recovery_code.dart';

/// «پاسورډ مو هېر شوی؟» — د هغه مدیر کارن‌نوم راګرځوي چې پاسورډ يې بدل
/// شو؛ `null` = لغوه.
Future<String?> showRecovery(BuildContext context, AuthService auth) async {
  final admins = await auth.admins();
  final ready = await auth.recoverySetAt() != null;
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    builder: (_) => ready && admins.isNotEmpty
        ? _RecoveryDialog(auth: auth, admins: admins)
        : const _NoCodeDialog(),
  );
}

/// نوی کوډ جوړوي او ښیي يې — د «کاروونکي» پاڼې تڼۍ.
Future<void> showRecoveryCode(
  BuildContext context,
  AuthService auth, {
  int? byId,
  String? byName,
}) async {
  final since = await auth.recoverySetAt();
  if (!context.mounted) return;
  final go = await confirmDialog(
    context,
    title: tr('نوی د ژغورنې کوډ جوړ شي؟'),
    detail: since == null
        ? tr('که د مدیر پاسورډ هېر شي، له دې کوډ سره نوی ټاکلی شئ.')
        : tr('د {0} کوډ به نور کار نه کوي.', [
            appLocale.serial(calendarDate(since)),
          ]),
    yes: tr('جوړ يې کړه'),
    danger: false,
    icon: Icons.lock_reset_rounded,
  );
  if (!go) return;
  final code = await auth.newRecoveryCode(byId: byId, byName: byName);
  final school = await auth.db.select(auth.db.schools).getSingleOrNull();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => AppDialog(
      icon: Icons.lock_reset_rounded,
      title: tr('د ژغورنې کوډ'),
      width: 480,
      viewOnly: true,
      child: RecoveryCodeBox(code: code, schoolName: school?.name ?? ''),
    ),
  );
}

/// کوډ لا نه دی جوړ شوی: رښتینې لار دا ده چې بل مدیر يې بدل کړي.
class _NoCodeDialog extends StatelessWidget {
  const _NoCodeDialog();

  @override
  Widget build(BuildContext context) => AppDialog(
    icon: Icons.lock_reset_rounded,
    title: tr('پاسورډ مو هېر شوی؟'),
    viewOnly: true,
    width: 460,
    child: Text(
      tr(
        'استاد یا کارمند یاست؟ له مدیره وغواړئ چې په «کاروونکي» پاڼه کې يې درته بدل کړي.\n\nمدیر یاست؟ بل مدیر يې همداسې بدلولی شي. په دې پروګرام کې لا د ژغورنې کوډ نه دی جوړ شوی — کله چې بیا ننوتئ، د «کاروونکي» په پاڼه کې يې جوړ کړئ.',
      ),
      style: TextStyle(
        fontSize: 13,
        height: 1.9,
        color: context.palette.inkSoft,
      ),
    ),
  );
}

class _RecoveryDialog extends StatefulWidget {
  final AuthService auth;
  final List<AppUser> admins;
  const _RecoveryDialog({required this.auth, required this.admins});

  @override
  State<_RecoveryDialog> createState() => _RecoveryDialogState();
}

class _RecoveryDialogState extends State<_RecoveryDialog> {
  final _code = TextEditingController();
  final _pass = TextEditingController();
  final _again = TextEditingController();
  late AppUser _admin = widget.admins.first;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _pass.dispose();
    _again.dispose();
    super.dispose();
  }

  bool get _ready =>
      RecoveryCode.complete(_code.text) &&
      _pass.text.length >= 8 &&
      _pass.text == _again.text;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.auth.recover(
      code: _code.text,
      admin: _admin,
      newPassword: _pass.text,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(_admin.username);
    } else {
      setState(() {
        _busy = false;
        _error = tr('دا کوډ سم نه دی. له کاغذه يې یو ځل بیا وګورئ.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    void changed(String _) => setState(() => _error = null);
    return AppDialog(
      icon: Icons.lock_reset_rounded,
      title: tr('پاسورډ مو هېر شوی؟'),
      hint: tr(
        'د ژغورنې هغه کوډ ولیکئ چې د پروګرام د جوړولو پر مهال درکړل شو.',
      ),
      width: 460,
      busy: _busy,
      error: _error,
      saveLabel: tr('پاسورډ بدل کړه'),
      onSave: _ready ? _save : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.admins.length > 1) ...[
            LabeledField(
              label: tr('د کوم مدیر پاسورډ؟'),
              child: DropdownButtonFormField<AppUser>(
                initialValue: _admin,
                items: [
                  for (final a in widget.admins)
                    DropdownMenuItem(value: a, child: Text(a.fullName)),
                ],
                onChanged: (v) => setState(() => _admin = v ?? _admin),
              ),
            ),
            const SizedBox(height: 14),
          ],
          LabeledField(
            label: tr('د ژغورنې کوډ'),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _code,
                autofocus: true,
                onChanged: changed,
                inputFormatters: [_CodeFormatter()],
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                ),
                decoration: const InputDecoration(
                  hintText: 'XXXX-XXXX-XXXX-XXXX',
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          PasswordBox(
            controller: _pass,
            label: tr('نوی پاسورډ'),
            newPassword: true,
            onChanged: changed,
          ),
          const SizedBox(height: 14),
          PasswordBox(
            controller: _again,
            label: s.passwordAgain,
            newPassword: true,
            onChanged: changed,
            onSubmitted: () => _ready ? _save() : null,
          ),
          if (_pass.text.isNotEmpty && _pass.text.length < 8)
            _Note(s.passwordTooShort)
          else if (_again.text.isNotEmpty && _again.text != _pass.text)
            _Note(s.passwordMismatch),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, top: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: AppColors.warning),
    ),
  );
}

/// `7kq2m9xa` ← `7KQ2-M9XA`: د لیکلو پر مهال پخپله ډلې جوړوي.
class _CodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var raw = RecoveryCode.plain(newValue.text);
    if (raw.length > RecoveryCode.length) {
      raw = raw.substring(0, RecoveryCode.length);
    }
    final text = [
      for (var i = 0; i < raw.length; i += 4)
        raw.substring(i, i + 4 > raw.length ? raw.length : i + 4),
    ].join('-');
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// نوی جوړ شوی کوډ — یو ځل، له کاپي او چاپ سره.
class RecoveryCodeBox extends StatelessWidget {
  final String code;
  final String schoolName;
  const RecoveryCodeBox({
    super.key,
    required this.code,
    required this.schoolName,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, size: 18, color: AppColors.warning),
              const SizedBox(width: 8),
              Text(
                tr('د ژغورنې کوډ'),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'که پاسورډ مو هېر شي، یوازې له همدې کوډ سره بېرته ننوتلی شئ. بیا نه ښودل کېږي — چاپ يې کړئ او په خوندي ځای کې يې وساتئ.',
            ),
            style: TextStyle(fontSize: 12.5, height: 1.8, color: p.inkSoft),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: p.line),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText(
                code,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: p.ink,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              TextButton.icon(
                onPressed: () => printRecoveryCode(code, schoolName),
                icon: const Icon(Icons.print_rounded, size: 17),
                label: Text(tr('چاپ')),
              ),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (context.mounted) showToast(context, tr('کاپي شو.'));
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(tr('کاپي')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// د کوډ یوه نیمه پاڼه — د مدیر د فایل لپاره.
Future<void> printRecoveryCode(String code, String schoolName) async {
  final bytes = await buildPdfDocument(
    schoolName: schoolName,
    title: tr('د ژغورنې کوډ'),
    subtitle: pdfNum(calendarDate(appNow())),
    format: PdfPageFormat.a5.landscape,
    body: (_) => [
      pw.SizedBox(height: 14),
      pw.Center(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 26, vertical: 16),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: pdfInk, width: 1.2),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Text(
            code,
            textDirection: pw.TextDirection.ltr,
            style: const pw.TextStyle(
              fontSize: 25,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 2,
              color: pdfInk,
            ),
          ),
        ),
      ),
      pw.SizedBox(height: 18),
      pw.Text(
        tr(
          'که د مدیر پاسورډ هېر شي: د ننوتلو په پاڼه کې «پاسورډ مو هېر شوی؟» وکېکاږئ او دا کوډ ولیکئ.',
        ),
        style: const pw.TextStyle(fontSize: 11, color: pdfInk, lineSpacing: 5),
      ),
      pw.SizedBox(height: 6),
      pw.Text(
        tr('دا پاڼه مه خپروئ: هر څوک چې دا کوډ ولري، د مدیر په نوم ننوتلی شي.'),
        style: const pw.TextStyle(fontSize: 11, color: pdfInk, lineSpacing: 5),
      ),
    ],
  );
  await Printing.layoutPdf(onLayout: (_) async => bytes);
}
