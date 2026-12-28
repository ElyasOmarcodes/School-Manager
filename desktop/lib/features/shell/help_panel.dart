import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'help_content.dart';
import '../../core/l10n/tr.dart';

/// «؟» — د همدې پاڼې لنډه لارښوونه.
Future<void> showPageHelp(
  BuildContext context, {
  required String title,
  required IconData icon,
  required Color color,
  required PageHelp help,
}) {
  final p = context.palette;
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.25),
    builder: (dialog) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Material(
          color: p.surface,
          elevation: 18,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          child: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, size: 20, color: color),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('بندول'),
                        onPressed: () => Navigator.of(dialog).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    help.about,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.7,
                      color: p.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < help.steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              tr('۱۲۳۴۵۶۷۸۹')[i],
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              help.steps[i],
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.7,
                                color: p.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (help.tip != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.lightbulb_rounded,
                            size: 17,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              help.tip!,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.65,
                                color: p.inkSoft,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
