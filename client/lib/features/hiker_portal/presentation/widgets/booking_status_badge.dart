import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

enum BookingState { confirmed, modified, cancelled }

/// Derives the state shown to the hiker from the booking returned by the API:
/// `status` / `cancelled_at` for cancellations, `updated_at` for changes.
BookingState bookingStateOf(Map<String, dynamic> booking) {
  if (booking['status'] == 'cancelled' || booking['cancelled_at'] != null) {
    return BookingState.cancelled;
  }
  if (booking['updated_at'] != null) return BookingState.modified;
  return BookingState.confirmed;
}

/// True when the last change was made by someone other than the booking owner.
bool wasChangedByHut(Map<String, dynamic> booking) {
  final by = booking['updated_by'];
  final owner = booking['uID'];
  return by != null && owner != null && by.toString() != owner.toString();
}

/// Server timestamps are UTC ('YYYY-MM-DD HH:MM:SS'): shown in local time.
String? formatServerTimestamp(Object? value) {
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty) return null;
  final iso = text.replaceFirst(' ', 'T');
  final parsed = DateTime.tryParse(iso.endsWith('Z') ? iso : '${iso}Z');
  if (parsed == null) return text;
  final local = parsed.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

class BookingStatusBadge extends StatelessWidget {
  const BookingStatusBadge({required this.booking, super.key});

  final Map<String, dynamic> booking;

  @override
  Widget build(BuildContext context) {
    final (label, background, foreground) = switch (bookingStateOf(booking)) {
      BookingState.confirmed => (
        '● Confirmed',
        AppColors.successBadge,
        AppColors.tertiary,
      ),
      BookingState.modified => (
        '● Modified',
        AppColors.infoBadge,
        AppColors.primary,
      ),
      BookingState.cancelled => (
        '● Cancelled',
        AppColors.errorSurface,
        AppColors.danger,
      ),
    };

    return Container(
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Explains what changed: who modified or cancelled the booking and when.
/// Renders nothing for a booking that was never changed.
class BookingChangeNote extends StatelessWidget {
  const BookingChangeNote({required this.booking, super.key});

  final Map<String, dynamic> booking;

  @override
  Widget build(BuildContext context) {
    final state = bookingStateOf(booking);
    if (state == BookingState.confirmed) return const SizedBox.shrink();

    final cancelled = state == BookingState.cancelled;
    final byHut = wasChangedByHut(booking);
    final when = formatServerTimestamp(
      cancelled ? booking['cancelled_at'] : booking['updated_at'],
    );
    final reason = booking['cancel_reason']?.toString().trim() ?? '';
    final color = cancelled ? AppColors.danger : AppColors.primary;
    final title = cancelled
        ? 'Cancelled by the hut'
        : byHut
        ? 'Updated by the hut'
        : 'You updated this booking';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingSm),
      color: cancelled ? AppColors.errorSurface : AppColors.infoBadge,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            cancelled ? Icons.event_busy_outlined : Icons.update,
            color: color,
            size: AppConstants.iconSizeMd,
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                if (when != null)
                  Text(
                    '${cancelled ? 'Cancelled on' : 'Last updated'}: $when',
                    style: const TextStyle(fontSize: 11),
                  ),
                if (cancelled && reason.isNotEmpty)
                  Text('Reason: $reason', style: const TextStyle(fontSize: 11)),
                if (!cancelled && byHut)
                  const Text(
                    'Party size and table above show the updated details.',
                    style: TextStyle(fontSize: 11),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
