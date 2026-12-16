import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/reservation_edit_draft.dart';
import '../../domain/entities/service_slot.dart';
import 'reservation_edit_flow.dart';

/// The active reservations of a day, which the staff can change (MH-13).
class StaffBookingsSection extends StatefulWidget {
  const StaffBookingsSection({required this.api, super.key});

  final MountainHutApi api;

  @override
  State<StaffBookingsSection> createState() => _StaffBookingsSectionState();
}

class _StaffBookingsSectionState extends State<StaffBookingsSection> {
  DateTime _date = DateTime.now();
  List<Map<String, dynamic>> _bookings = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final date = _date;
    setState(() {
      _loading = true;
      _error = null;
    });
    List<Map<String, dynamic>> bookings = const [];
    String? error;
    try {
      bookings = await widget.api.listStaffBookings(date: formatYmd(date));
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = UserMessages.reservationsLoadFailed;
    }
    // Ignore the answer if another day was chosen in the meantime.
    if (!mounted || date != _date) return;
    setState(() {
      _bookings = bookings;
      _error = error;
      _loading = false;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2, now.month, now.day),
    );
    if (picked == null || !mounted) return;
    _date = picked;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(formatLongDate(_date)),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: _loading ? null : _load,
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingMd),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null) ...[
          Text(
            _error!,
            style: textTheme.bodySmall?.copyWith(color: AppColors.danger),
          ),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ] else if (_bookings.isEmpty)
          const Text('No reservations on this day.')
        else
          for (final booking in _bookings)
            _BookingTile(
              booking: booking,
              onEdit: () => editStaffReservation(
                context,
                api: widget.api,
                booking: booking,
                onRefresh: _load,
              ),
            ),
      ],
    );
  }
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({required this.booking, required this.onEdit});

  final Map<String, dynamic> booking;
  final VoidCallback onEdit;

  String _time(String key) => booking[key].toString().substring(11, 16);

  /// The server refuses changes once the meal has started.
  bool get _started => !DateTime.parse(
    booking['start_time'].toString().replaceFirst(' ', 'T'),
  ).isAfter(DateTime.now());

  String get _details {
    final people = booking['n_people'];
    final tables = seatsByTable(booking['tables']).keys.join(', ');
    return '${_time('start_time')} – ${_time('end_time')} · '
        '$people ${people == 1 ? 'person' : 'people'} · Tables: $tables';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      child: ListTile(
        leading: const Icon(
          Icons.restaurant_outlined,
          color: AppColors.primary,
        ),
        title: Text('${booking['contact_name']} · ${booking['reference']}'),
        subtitle: Text(_details),
        trailing: _started
            ? const Text('Already started')
            : IconButton(
                icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
                tooltip: 'Edit reservation',
                onPressed: onEdit,
              ),
      ),
    );
  }
}
