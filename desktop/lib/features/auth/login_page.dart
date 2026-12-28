import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/utils/photo_image.dart';
import '../../core/widgets/form_kit.dart';
import '../welcome/welcome_frame.dart';
import 'auth_service.dart';
import 'recovery_dialog.dart';

class LoginPage extends StatefulWidget {
  final AuthService auth;
  final String schoolName;
  final String? logoPath;
  final ValueChanged<Session> onSignedIn;

  /// هغه کس چې وروستی ځل په دې کمپیوټر کې ننوتلی و — یوازې پاسورډ پاتې دی.
  final String? lastUser;
  final ThemeMode? themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;

  const LoginPage({
    super.key,
    required this.auth,
    required this.schoolName,
    required this.onSignedIn,
    this.logoPath,
    this.lastUser,
    this.themeMode,
    this.onThemeChanged,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final _user = TextEditingController(text: widget.lastUser ?? '');
  final _pass = TextEditingController();
  final _passFocus = FocusNode();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    final result = await widget.auth.signIn(_user.text, _pass.text);
    if (!mounted) return;

    final s = S.of(context);
    switch (result) {
      case SignInOk(:final session):
        widget.onSignedIn(session);
      case SignInWrong():
        setState(() {
          _busy = false;
          _error = s.wrongCredentials;
          _pass.clear();
        });
        _passFocus.requestFocus();
      case SignInLocked():
        setState(() {
          _busy = false;
          _error = s.accountLocked;
        });
    }
  }

  Future<void> _forgot() async {
    final name = await showRecovery(context, widget.auth);
    if (name == null || !mounted) return;
    _user.text = name;
    _pass.clear();
    setState(() => _error = null);
    _passFocus.requestFocus();
    showToast(context, tr('پاسورډ بدل شو — اوس ورسره ننوځئ.'));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = context.palette;
    final known = (widget.lastUser ?? '').isNotEmpty;

    return WelcomeFrame(
      themeMode: widget.themeMode,
      onThemeChanged: widget.onThemeChanged,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: FadeSlideIn(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SchoolMark(logoPath: widget.logoPath),
                ),
                const SizedBox(height: 24),
                Text(
                  widget.schoolName,
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    height: 1.45,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('ښه راغلاست — خپل حساب ته ننوځئ.'),
                  style: TextStyle(fontSize: 13.5, color: p.muted),
                ),
                const SizedBox(height: 30),
                TextField(
                  controller: _user,
                  autofocus: !known,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _passFocus.requestFocus(),
                  decoration: InputDecoration(
                    labelText: s.username,
                    prefixIcon: const Icon(
                      Icons.person_outline_rounded,
                      size: 19,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                PasswordBox(
                  controller: _pass,
                  label: s.password,
                  focusNode: _passFocus,
                  autofocus: known,
                  onSubmitted: _submit,
                ),
                AnimatedSize(
                  duration: AppMotion.fast,
                  curve: AppMotion.standard,
                  child: _error == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 16,
                                color: AppColors.danger,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.danger,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(s.signIn),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: _forgot,
                    child: Text(tr('پاسورډ مو هېر شوی؟')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// د ښوونځي خپله نښه؛ که نه وي، د پروګرام.
class SchoolMark extends StatelessWidget {
  final String? logoPath;
  final double size;
  const SchoolMark({super.key, this.logoPath, this.size = 60});

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      Icons.auto_stories_rounded,
      color: Colors.white,
      size: size * 0.48,
    );
    final file = (logoPath ?? '').isEmpty ? null : File(logoPath!);
    final logo = file != null && file.existsSync()
        ? Image(
            image: sizedPhoto(file, size: size),
            fit: BoxFit.contain,
          )
        : null;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: logo == null ? null : Colors.white,
        gradient: logo == null
            ? const LinearGradient(
                colors: AppColors.gradIndigo,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        borderRadius: BorderRadius.circular(size * 0.29),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.26),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: logo ?? icon,
    );
  }
}
