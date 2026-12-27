import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/form_kit.dart';

typedef CloseAnswer = ({CloseAction action, bool remember, bool autostart});

/// لومړی ځل چې کړکۍ بندېږي. `null` = کارن پښېمانه شو.
Future<CloseAnswer?> askHowToClose(BuildContext context) =>
    showDialog<CloseAnswer>(
      context: context,
      builder: (_) => const _CloseDialog(),
    );

Future<bool> confirmUnsaved(BuildContext context) => confirmDialog(
  context,
  icon: Icons.edit_note_rounded,
  title: tr('یوه کړکۍ لا خلاصه ده'),
  detail: tr(
    'هغه څه چې پکې لیکلي مو دي او لا مو نه دي ثبت کړي، ورک به شي. پروګرام بند شي؟',
  ),
  yes: tr('هو، بند يې کړه'),
);

class _CloseDialog extends StatefulWidget {
  const _CloseDialog();
  @override
  State<_CloseDialog> createState() => _CloseDialogState();
}

class _CloseDialogState extends State<_CloseDialog> {
  CloseAction _action = CloseAction.background;
  bool _remember = true;
  bool _autostart = true;

  @override
  Widget build(BuildContext context) {
    final background = _action == CloseAction.background;
    return AppDialog(
      icon: Icons.power_settings_new_rounded,
      title: tr('پروګرام څنګه بند شي؟'),
      hint: tr('دا یوازې یو ځل پوښتل کېږي — وروسته يې له تنظیماتو بدلولی شئ.'),
      width: 560,
      saveLabel: background ? tr('شا ته يې پرېږده') : tr('بشپړ يې بند کړه'),
      onSave: () => Navigator.pop(context, (
        action: _action,
        remember: _remember,
        autostart: background && _autostart,
      )),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Option(
            icon: Icons.mark_chat_unread_rounded,
            color: AppColors.success,
            title: tr('شا ته دې کار کوي'),
            badge: tr('وړاندیز'),
            detail: tr(
              'کړکۍ پټېږي، خو والدینو ته خبرتیاوې رسېږي او ورځنی بیک‌اپ اخیستل کېږي. د ساعت تر څنګ نښه يې هر وخت بېرته پرانیزي.',
            ),
            selected: background,
            onTap: () => setState(() => _action = CloseAction.background),
          ),
          const SizedBox(height: 10),
          _Option(
            icon: Icons.power_off_rounded,
            color: AppColors.danger,
            title: tr('بشپړ دې بند شي'),
            detail: tr(
              'معلومات خوندي کېږي او پروګرام پای ته رسېږي. تر بیا پرانیستلو پورې موبایلونو ته نوي خبرونه نه لېږل کېږي.',
            ),
            selected: !background,
            onTap: () => setState(() => _action = CloseAction.exit),
          ),
          const SizedBox(height: 12),
          _Check(
            value: _remember,
            label: tr('دا ځواب یاد وساته'),
            onChanged: (v) => setState(() => _remember = v),
          ),
          if (background)
            _Check(
              value: _autostart,
              label: tr('کله چې کمپیوټر چالان شي، پروګرام دې هم پیل شي'),
              onChanged: (v) => setState(() => _autostart = v),
            ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String detail;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  const _Option({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.07) : p.surface,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.6) : p.line,
              width: 1.4,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 24, color: selected ? color : p.muted),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                        if (badge != null)
                          Text(
                            badge!,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  const _Check({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChanged(!value),
    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
    child: Row(
      children: [
        Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: context.palette.inkSoft),
          ),
        ),
      ],
    ),
  );
}
