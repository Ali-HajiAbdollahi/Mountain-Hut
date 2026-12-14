import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import 'reservation_edit_flow.dart';

class StaffBookingsSection extends StatefulWidget {
  const StaffBookingsSection({required this.api, super.key});

  final MountainHutApi api;

  @override
  State<StaffBookingsSection> createState() => _StaffBookingsSectionState();
}

class _StaffBookingsSectionState extends State<StaffBookingsSection> {
  late Future<List<Map<String, dynamic>>> _bookings;

  @override
  void initState() {
    super.initState();
    _bookings = widget.api.listStaffBookings();
  }

  /// Reloads the list; also used as the refresh callback after an edit.
  Future<void> _reload() async {
    final future = widget.api.listStaffBookings();
    if (mounted) setState(() => _bookings = future);
    try {
      await future;
    } catch (_) {
      // The error is shown by the FutureBuilder below.
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _bookings,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(AppConstants.spacingLg),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                error is ApiException
                    ? error.message
                    : 'Unable to load the reservations.',
                style: textTheme.bodySmall?.copyWith(color: AppColors.danger),
              ),
              const SizedBox(height: AppConstants.spacingSm),
              TextButton(onPressed: _reload, child: const Text('Retry')),
            ],
          );
        }

        final bookings = snapshot.data!;
        if (bookings.isEmpty) {
          return Text(
            'No reservations to show.',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          );
        }

        return Column(
          children: [
            for (final booking in bookings)
              Padding(
                padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
                child: Container(
                  padding: const EdgeInsets.all(AppConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: AppColors.lightControl,
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    border: Border.all(color: AppColors.lightBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.restaurant_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: AppConstants.spacingSm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _hikerName(booking),
                              style: textTheme.labelLarge,
                            ),
                            Text(
                              '${booking['n_people'] ?? '—'} people',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: AppColors.primary,
                        ),
                        tooltip: 'Edit reservation',
                        onPressed: () => editStaffReservation(
                          context,
                          api: widget.api,
                          booking: booking,
                          hikerName: _hikerName(booking),
                          onRefresh: _reload,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  // VERIFICARE la chiave con la risposta reale del server.
  String _hikerName(Map<String, dynamic> booking) =>
      (booking['hiker_name'] ?? booking['name'] ?? 'Guest').toString();
}
