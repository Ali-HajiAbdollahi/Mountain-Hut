import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tab_selector_button.dart';
import '../../domain/entities/reservation_edit_draft.dart';
import '../../domain/entities/service_slot.dart';
import 'cancel_reservation_flow.dart';
import 'reservation_edit_flow.dart';

enum _StatusFilter {
  active('Active', Icons.event_available, 'active'),
  cancelled('Cancelled', Icons.event_busy_outlined, 'cancelled'),
  all('All', Icons.list_alt, null);

  const _StatusFilter(this.label, this.icon, this.query);

  final String label;
  final IconData icon;

  /// The `status` the server filters by; null asks for every reservation.
  final String? query;
}

/// The reservations of a day, which the staff can change (MH-13). A warden
/// ([isWarden]) can also cancel them (MH-15), see the cancelled ones and look
/// for a name or a reference.
class StaffBookingsSection extends StatefulWidget {
  const StaffBookingsSection({
    required this.api,
    this.isWarden = false,
    this.onChanged,
    super.key,
  });

  final MountainHutApi api;
  final bool isWarden;

  /// Called after a reservation was changed or cancelled.
  final VoidCallback? onChanged;

  @override
  State<StaffBookingsSection> createState() => _StaffBookingsSectionState();
}

class _StaffBookingsSectionState extends State<StaffBookingsSection> {
  final _search = TextEditingController();
  DateTime _date = DateTime.now();
  _StatusFilter _filter = _StatusFilter.active;
  List<Map<String, dynamic>> _bookings = const [];
  bool _loading = true;
  String? _error;
  int _loadSequence = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _isToday {
    final now = DateTime.now();
    return _date.year == now.year &&
        _date.month == now.month &&
        _date.day == now.day;
  }

  Future<void> _load() async {
    final sequence = ++_loadSequence;
    setState(() {
      _loading = true;
      _error = null;
    });
    List<Map<String, dynamic>> bookings = const [];
    String? error;
    try {
      bookings = widget.isWarden
          ? await widget.api.listStaffBookingsByStatus(
              date: formatYmd(_date),
              status: _filter.query,
            )
          : await widget.api.listStaffBookings(date: formatYmd(_date));
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = UserMessages.reservationsLoadFailed;
    }
    // Ignore the answer if another day or filter was chosen in the meantime.
    if (!mounted || sequence != _loadSequence) return;
    setState(() {
      _bookings = bookings;
      _error = error;
      _loading = false;
    });
  }

  Future<void> _changed() async {
    await _load();
    widget.onChanged?.call();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      // The warden also looks at past days, with their cancelled reservations.
      firstDate: widget.isWarden
          ? DateTime(now.year - 2, now.month, now.day)
          : DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2, now.month, now.day),
    );
    if (picked == null || !mounted) return;
    _date = picked;
    await _load();
  }

  Future<void> _goToToday() async {
    _date = DateTime.now();
    await _load();
  }

  Future<void> _selectFilter(_StatusFilter filter) async {
    if (filter == _filter) return;
    _filter = filter;
    await _load();
  }

  List<Map<String, dynamic>> get _visible {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return _bookings;
    return [
      for (final booking in _bookings)
        if ('${booking['contact_name']}'.toLowerCase().contains(query) ||
            '${booking['reference']}'.toLowerCase().contains(query))
          booking,
    ];
  }

  String get _emptyMessage {
    if (_search.text.trim().isNotEmpty) return UserMessages.noReservationsMatch;
    if (!widget.isWarden) return UserMessages.noReservations;
    return switch (_filter) {
      _StatusFilter.active => UserMessages.noActiveReservations,
      _StatusFilter.cancelled => UserMessages.noCancelledReservations,
      _StatusFilter.all => UserMessages.noReservations,
    };
  }

  Widget _filters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppConstants.spacingXs),
          color: AppColors.background,
          child: Row(
            children: [
              for (final filter in _StatusFilter.values) ...[
                if (filter != _StatusFilter.values.first)
                  const SizedBox(width: AppConstants.spacingXs),
                Expanded(
                  child: TabSelectorButton(
                    key: ValueKey('reservation-filter-${filter.name}'),
                    icon: filter.icon,
                    label: filter.label,
                    selected: _filter == filter,
                    onTap: () => _selectFilter(filter),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        TextField(
          key: const ValueKey('reservation-search'),
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Search by name or reference',
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    key: const ValueKey('reservation-search-clear'),
                    icon: const Icon(Icons.close),
                    tooltip: 'Clear search',
                    onPressed: () {
                      _search.clear();
                      setState(() {});
                    },
                  ),
          ),
        ),
        const SizedBox(height: AppConstants.spacingMd),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final visible = _visible;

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
            if (widget.isWarden && !_isToday)
              TextButton(
                key: const ValueKey('reservations-today'),
                onPressed: _loading ? null : _goToToday,
                child: const Text('Today'),
              ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: _loading ? null : _load,
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingMd),
        if (widget.isWarden) _filters(),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null) ...[
          Text(
            _error!,
            style: textTheme.bodySmall?.copyWith(color: AppColors.danger),
          ),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ] else if (visible.isEmpty)
          Text(_emptyMessage)
        else
          for (final booking in visible)
            _BookingTile(
              booking: booking,
              isWarden: widget.isWarden,
              onEdit: () => editStaffReservation(
                context,
                api: widget.api,
                booking: booking,
                onRefresh: _changed,
              ),
              onCancel: () => cancelStaffReservation(
                context,
                api: widget.api,
                booking: booking,
                onRefresh: _changed,
              ),
            ),
      ],
    );
  }
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({
    required this.booking,
    required this.isWarden,
    required this.onEdit,
    required this.onCancel,
  });

  final Map<String, dynamic> booking;
  final bool isWarden;
  final VoidCallback onEdit;
  final VoidCallback onCancel;

  String _time(String key) => booking[key].toString().substring(11, 16);

  bool get _cancelled => booking['status'] == 'cancelled';

  /// The server refuses changes once the meal has started.
  bool get _started => !DateTime.parse(
    booking['start_time'].toString().replaceFirst(' ', 'T'),
  ).isAfter(DateTime.now());

  String get _details {
    final people = booking['n_people'];
    final head =
        '${_time('start_time')} – ${_time('end_time')} · '
        '$people ${people == 1 ? 'person' : 'people'}';
    if (_cancelled) return head;
    final tables = seatsByTable(booking['tables']).keys.join(', ');
    return '$head · Tables: $tables';
  }

  Widget _editButton() => IconButton(
    icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
    tooltip: 'Edit reservation',
    onPressed: onEdit,
  );

  Widget _trailing(BuildContext context) {
    if (_cancelled) {
      return Container(
        key: ValueKey('cancelled-badge-${booking['bID']}'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingSm,
          vertical: AppConstants.spacingXs,
        ),
        decoration: BoxDecoration(
          color: AppColors.errorSurface,
          borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        ),
        child: Text(
          'Cancelled',
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: AppColors.danger),
        ),
      );
    }
    if (!isWarden) {
      return _started ? const Text('Already started') : _editButton();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_started) _editButton(),
        IconButton(
          key: ValueKey('cancel-reservation-${booking['bID']}'),
          icon: const Icon(Icons.event_busy_outlined, color: AppColors.danger),
          tooltip: 'Cancel reservation',
          onPressed: onCancel,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final reason = '${booking['cancel_reason'] ?? ''}'.trim();
    final lines = [
      _details,
      if (isWarden && !_cancelled && _started) 'Already started',
      if (_cancelled && reason.isNotEmpty) 'Reason: $reason',
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      child: ListTile(
        leading: Icon(
          _cancelled ? Icons.event_busy_outlined : Icons.restaurant_outlined,
          color: _cancelled ? AppColors.danger : AppColors.primary,
        ),
        title: Text('${booking['contact_name']} · ${booking['reference']}'),
        subtitle: Text(lines.join('\n')),
        trailing: _trailing(context),
      ),
    );
  }
}
