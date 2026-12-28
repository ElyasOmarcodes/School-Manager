import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/clock.dart';
import 'motion_scenes.dart';
import 'motion_stage.dart';

/// **د ننوتلو او پیل د پاڼو ګډ چوکاټ:** یوې خوا ته کار، بلې خوا ته د
/// پروګرام خوځنده معرفي. په تنګه کړکۍ کې یوازې کار پاتې کېږي.
class WelcomeFrame extends StatelessWidget {
  final Widget child;
  final ThemeMode? themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;

  /// د معرفي د کارولو تر ټولو کم پلنوالی.
  static const wideFrom = 960.0;

  const WelcomeFrame({
    super.key,
    required this.child,
    this.themeMode,
    this.onThemeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.surface,
      body: LayoutBuilder(
        builder: (context, box) {
          final form = Padding(
            padding: const EdgeInsets.fromLTRB(30, 20, 30, 18),
            child: Column(
              children: [
                _TopBar(themeMode: themeMode, onThemeChanged: onThemeChanged),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: child,
                    ),
                  ),
                ),
                const _Foot(),
              ],
            ),
          );
          if (box.maxWidth < wideFrom) return form;
          return Row(
            children: [
              Expanded(flex: 9, child: form),
              const Expanded(
                flex: 11,
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: MotionBackdrop(child: _Story()),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Story extends StatelessWidget {
  const _Story();

  @override
  Widget build(BuildContext context) {
    // دا ویجیټ `const` دی: بې له دې کرښې به د ژبې له بدلون سره سرلیکونه
    // په پخوانۍ ژبه پاتې کېدل.
    S.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(34, 28, 34, 24),
      child: Column(
        children: [
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: MotionBrand(),
          ),
          const SizedBox(height: 22),
          Expanded(child: MotionStage(scenes: motionScenes())),
        ],
      ),
    );
  }
}

/// ژبې تل په خپل نوم ښکاري: څوک چې روانه ژبه نه پېژني، خپله پیدا کوي.
class _TopBar extends StatelessWidget {
  final ThemeMode? themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;
  const _TopBar({required this.themeMode, required this.onThemeChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scope = LocaleScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        // د ژبو ترتیب له ژبې سره نه اوړي.
        Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            children: [
              for (final l in AppLocale.values)
                Semantics(
                  selected: l == scope.locale,
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => scope.setLocale(l),
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: l == scope.locale
                            ? tint.withValues(alpha: 0.12)
                            : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        l.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: l == scope.locale
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: l == scope.locale ? tint : p.muted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Spacer(),
        if (onThemeChanged != null)
          IconButton(
            tooltip: dark ? tr('روښانه بڼه') : tr('تیاره بڼه'),
            onPressed: () =>
                onThemeChanged!(dark ? ThemeMode.light : ThemeMode.dark),
            icon: Icon(
              dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 18,
              color: p.muted,
            ),
          ),
      ],
    );
  }
}

class _Foot extends StatelessWidget {
  const _Foot();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = TextStyle(fontSize: 11.5, color: p.muted);
    return Row(
      children: [
        Icon(Icons.event_rounded, size: 14, color: p.muted),
        const SizedBox(width: 6),
        Text(context.cal.full(appNow()), style: style),
        const SizedBox(width: 20),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(Icons.lock_outline_rounded, size: 14, color: p.muted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  tr('معلومات په همدې کمپیوټر کې دي'),
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// د پاسورډ خانه: د لیدلو تڼۍ، او د هغو دوو شیانو خبرداری چې تر ټولو ډېر
/// د «غلط پاسورډ» لامل کېږي — Caps Lock، او د کیبورډ پښتو توري.
class PasswordBox extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final bool newPassword;

  const PasswordBox({
    super.key,
    required this.controller,
    required this.label,
    this.focusNode,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.newPassword = false,
  });

  @override
  State<PasswordBox> createState() => _PasswordBoxState();
}

class _PasswordBoxState extends State<PasswordBox> {
  bool _visible = false;
  bool _caps = false;

  static final _arabic = RegExp('[\u0600-\u06ff]');

  void _look() {
    final caps = HardwareKeyboard.instance.lockModesEnabled.contains(
      KeyboardLockMode.capsLock,
    );
    if (caps != _caps) setState(() => _caps = caps);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hint = _caps
        ? tr('Caps Lock لګېدلی دی — توري لوی لیکل کېږي.')
        : _arabic.hasMatch(widget.controller.text)
        ? tr('کیبورډ اوس پښتو/عربي توري لیکي (د بدلولو لپاره: Alt + Shift).')
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, _) {
            _look();
            return KeyEventResult.ignored;
          },
          onFocusChange: (_) => _look(),
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            autofocus: widget.autofocus,
            obscureText: !_visible,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (v) {
              setState(() {});
              widget.onChanged?.call(v);
            },
            onSubmitted: (_) => widget.onSubmitted?.call(),
            decoration: InputDecoration(
              labelText: widget.label,
              prefixIcon: Icon(
                widget.newPassword
                    ? Icons.key_rounded
                    : Icons.lock_outline_rounded,
                size: 19,
              ),
              suffixIcon: ExcludeFocus(
                child: IconButton(
                  tooltip: _visible ? tr('پټ يې کړه') : tr('ویې ښیه'),
                  onPressed: () => setState(() => _visible = !_visible),
                  icon: Icon(
                    _visible
                        ? Icons.visibility_off_rounded
                        : Icons.visibility_rounded,
                    size: 18,
                    color: p.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, top: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.keyboard_rounded,
                  size: 14,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hint,
                    style: TextStyle(fontSize: 11.5, color: p.inkSoft),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
