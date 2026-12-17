import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_bottom_navigation.dart';
import '../../../../core/navigation/app_navigation.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../widgets/occupancy_slot_card.dart';
import '../widgets/overdue_alert_controller.dart';

class OccupancyDashboardPage extends StatefulWidget {
  const OccupancyDashboardPage({
    required this.authRepository,
    required this.api,
    this.isWarden = false,
    super.key,
  });

  final AuthRepository authRepository;
  final MountainHutApi api;
  final bool isWarden;

  @override
  State<OccupancyDashboardPage> createState() => _OccupancyDashboardPageState();
}

class _OccupancyDashboardPageState extends State<OccupancyDashboardPage> {
  DateTime _date = DateTime.now();
  List<Map<String, dynamic>> _slots = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _displayDate(DateTime d) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdays[d.weekday - 1]}, '
        '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.occupancy(_fmt(_date));
      if (!mounted) return;
      final raw = data['slots'];
      setState(() {
        _slots = raw is List ? raw.cast<Map<String, dynamic>>() : const [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not reach the server.';
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    await _load();
  }

  int get _totalBooked => _slots.fold(
    0,
    (s, slot) => s + ((slot['booked_seats'] as num?)?.toInt() ?? 0),
  );

  int get _totalCapacity => _slots.fold(
    0,
    (s, slot) => s + ((slot['total_capacity'] as num?)?.toInt() ?? 0),
  );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return OverdueAlertController(
      api: widget.api,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('OCCUPANCY'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : _load,
              tooltip: 'Refresh',
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Date selector
            Container(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              color: AppColors.surface,
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_month,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OPERATIONAL DAY',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                        Text(_displayDate(_date), style: textTheme.labelLarge),
                      ],
                    ),
                  ),
                  TextButton(onPressed: _pickDate, child: const Text('Change')),
                ],
              ),
            ),

            // Summary strip
            if (!_loading && _error == null && _slots.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                color: AppColors.infoBadge,
                child: Row(
                  children: [
                    const Icon(
                      Icons.people,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$_totalBooked / $_totalCapacity seats booked '
                      'across ${_slots.length} slots',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),

            // Slot list
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? _ErrorBox(message: _error!, onRetry: _load)
                  : _slots.isEmpty
                  ? Center(
                      child: Text(
                        'No slots configured for this day.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(AppConstants.spacingMd),
                        itemCount: _slots.length,
                        itemBuilder: (_, i) =>
                            OccupancySlotCard(slot: _slots[i]),
                      ),
                    ),
            ),
          ],
        ),
        bottomNavigationBar: AppBottomNavigation(
          role: widget.isWarden
              ? AppNavigationRole.warden
              : AppNavigationRole.employee,
          selectedTab: AppNavigationTab.staffPortal,
          onStaffPortal: () => Navigator.of(context).maybePop(),
          onActiveHikes: () =>
              AppNavigation.navigatorKey.currentState?.pushReplacement(
                AppNavigation.activeHikes(
                  authRepository: widget.authRepository,
                  api: widget.api,
                  isWarden: widget.isWarden,
                ),
              ),
          onAccount: () =>
              AppNavigation.navigatorKey.currentState?.pushReplacement(
                widget.isWarden
                    ? AppNavigation.wardenAccount(
                        authRepository: widget.authRepository,
                        api: widget.api,
                      )
                    : AppNavigation.staffAccount(
                        authRepository: widget.authRepository,
                        api: widget.api,
                      ),
              ),
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.danger, size: 40),
            const SizedBox(height: AppConstants.spacingMd),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: AppConstants.spacingMd),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
