import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

/// Tells the hiker that changes or cancellations made by the hut are sent
/// to the email address of their account.
class EmailChangesNotice extends StatelessWidget {
  const EmailChangesNotice({this.compact = false, super.key});

  /// Smaller text, for use inside a booking card.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingSm),
      color: AppColors.infoSurface,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.mail_outline,
            color: AppColors.primary,
            size: compact ? AppConstants.iconSizeMd : AppConstants.iconSizeLg,
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Text(
              'If the hut modifies or cancels this reservation, '
              'you will be notified at your registered email address.',
              style: compact ? const TextStyle(fontSize: 12) : null,
            ),
          ),
        ],
      ),
    );
  }
}
