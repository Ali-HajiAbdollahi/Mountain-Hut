import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/error_messages.dart';
import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_date_format.dart';

/// Cancels a reservation after the warden confirms (MH-15). Returns true when
/// it was cancelled. [onRefresh] reloads the bookings, and is also called when
/// the reservation turns out to be cancelled already.
Future<bool> cancelStaffReservation(
  BuildContext context, {
  required MountainHutApi api,
  required Map<String, dynamic> booking,
  required Future<void> Function() onRefresh,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  Object? emailStatus;
  final cancelled = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CancelReservationDialog(
      booking: booking,
      onConfirm: (reason) async {
        final response = await api.cancelStaffBooking(
          booking['bID'] as int,
          reason: reason,
        );
        emailStatus = (response['notification'] as Map?)?['status'];
      },
    ),
  );

  if (cancelled == null) return false;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          !cancelled
              ? UserMessages.reservationAlreadyCancelled
              : switch (emailStatus) {
                  'accepted' => UserMessages.reservationCancelledEmailSent,
                  'failed' => UserMessages.reservationCancelledEmailFailed,
                  _ => UserMessages.reservationCancelled,
                },
        ),
      ),
    );
  await onRefresh();
  return cancelled;
}

/// Pops true when cancelled, false when it was cancelled already (409) and
/// null when the warden keeps the reservation.
class _CancelReservationDialog extends StatefulWidget {
  const _CancelReservationDialog({
    required this.booking,
    required this.onConfirm,
  });

  final Map<String, dynamic> booking;
  final Future<void> Function(String? reason) onConfirm;

  @override
  State<_CancelReservationDialog> createState() =>
      _CancelReservationDialogState();
}

class _CancelReservationDialogState extends State<_CancelReservationDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final reason = _reason.text.trim();
      await widget.onConfirm(reason.isEmpty ? null : reason);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.status == 409) {
        Navigator.of(context).pop(false);
        return;
      }
      setState(() {
        _busy = false;
        _error = ErrorMessages.resolve(
          e,
          fallback: UserMessages.reservationCancelFailed,
        );
      });
    }
  }

  String get _summary {
    final start = AppDateFormat.parseServerTime(widget.booking['start_time']);
    final when = start == null
        ? AppConstants.emptyValue
        : AppDateFormat.dateTime(start);
    return '${widget.booking['contact_name']} · '
        '${widget.booking['reference']}\n$when';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radiusCard),
      ),
      title: const Text('Cancel this reservation?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_summary, style: textTheme.titleMedium),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              'The tables are released and the hiker is notified by email.',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            TextField(
              controller: _reason,
              enabled: !_busy,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppConstants.spacingSm),
              Text(
                _error!,
                style: textTheme.bodySmall?.copyWith(color: AppColors.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Keep reservation'),
        ),
        FilledButton(
          onPressed: _busy ? null : _confirm,
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          child: _busy
              ? const SizedBox(
                  width: AppConstants.iconSizeMd,
                  height: AppConstants.iconSizeMd,
                  child: CircularProgressIndicator(
                    strokeWidth: AppConstants.progressStrokeWidth,
                    color: AppColors.surface,
                  ),
                )
              : const Text('Cancel reservation'),
        ),
      ],
    );
  }
}
