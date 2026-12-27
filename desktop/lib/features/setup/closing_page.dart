import 'package:flutter/material.dart';

import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';

/// وروستۍ شېبه: بیک‌اپ اخیستل کېږي او ډیټابیس تړل کېږي.
class ClosingPage extends StatelessWidget {
  const ClosingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.ground,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.verified_user_rounded,
              size: 44,
              color: AppColors.success,
            ),
            const SizedBox(height: 14),
            Text(
              tr('معلومات خوندي کېږي…'),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr('یوه شېبه — پروګرام پخپله بندېږي.'),
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
            const SizedBox(height: 18),
            const SizedBox(width: 160, child: LinearProgressIndicator()),
          ],
        ),
      ),
    );
  }
}
