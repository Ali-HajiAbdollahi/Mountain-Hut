import 'dart:async';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/navigation/app_navigation.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import 'hike_party_dialog.dart';
import 'overdue_tag.dart';

class ActiveHikesSection extends StatefulWidget {
  const ActiveHikesSection({
    required this.api,
    this.isWarden = false,
    this.header,
    super.key,
  });

  final MountainHutApi api;

  /// Shown above the hikes, scrolling with them in every state.
  final Widget? header;

  /// Only a warden can open the emergency details of an overdue hike.
  final bool isWarden;

  @override
  State<ActiveHikesSection> createState() => _ActiveHikesSectionState();
}

class _ActiveHikesSectionState extends State<ActiveHikesSection> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _hikes = [];

  Timer? _refreshTimer;
  bool _requestInProgress = false;

  @override
  void initState() {
    super.initState();
    _load();

    // Automatically refresh active hikes every 30 seconds.
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        _load(showLoading: false);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool showLoading = true}) async {
    if (_requestInProgress) return;
    _requestInProgress = true;

    if (showLoading && _hikes.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final hikes = await widget.api.listActiveHikes();
      if (!mounted) return;

      setState(() {
        _hikes = hikes;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;

      setState(() {
        if (_hikes.isEmpty) {
          _error = error.message;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        if (_hikes.isEmpty) {
          _error = 'Unable to load active hikes.';
        }
        _loading = false;
      });
    } finally {
      _requestInProgress = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [        if (widget.header != null) ...[
          widget.header!,
          const SizedBox(height: AppConstants.spacingLg),
        ], ..._stateChildren()],
      ),
    );
  }

  List<Widget> _stateChildren() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.all(AppConstants.spacingLg),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error != null) return [_buildError(_error!)];
    if (_hikes.isEmpty) return [_buildEmpty()];
    return [
      Text(
        '${_hikes.length} active ${_hikes.length == 1 ? 'hike' : 'hikes'}',
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: AppColors.text,
        ),
      ),
      const SizedBox(height: 12),
      ..._hikes.map(_buildHikeCard),
    ];
  }

  Widget _buildError(String message) {
    return Padding(
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 36),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _load, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return const Padding(
      padding: EdgeInsets.all(AppConstants.spacingLg),
      child: Column(
        children: [
          Icon(Icons.hiking, size: 48, color: AppColors.textSecondary),
          SizedBox(height: 12),
          Text(
            'No active hikes',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 6),
          Text(
            'Active hikes will appear here when hikers depart.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Future<void> _openEmergencyDetails(int hikeId) async {
    await Navigator.of(
      context,
    ).push(AppNavigation.emergencyDetails(api: widget.api, hikeId: hikeId));
    if (mounted) _load(showLoading: false);
  }

  Widget _buildActions(Map<String, dynamic> hike, int hikeId, bool isOverdue) {
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: AppConstants.spacingSm,
        children: [
          TextButton.icon(
            onPressed: () => showHikePartyDialog(
              context,
              api: widget.api,
              hikeId: hikeId,
              hikerName: hike['hiker_name']?.toString() ?? 'Unknown hiker',
            ),
            icon: const Icon(Icons.group_outlined),
            label: const Text('View party'),
          ),
          if (isOverdue && widget.isWarden)
            TextButton.icon(
              key: ValueKey('view-emergency-details-$hikeId'),
              onPressed: () => _openEmergencyDetails(hikeId),
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              icon: const Icon(Icons.emergency_outlined),
              label: const Text('View emergency details'),
            ),
        ],
      ),
    );
  }

  Widget _buildHikeCard(Map<String, dynamic> hike) {
    final waypoints = (hike['waypoints'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((point) => point['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList();
    final isOverdue = hike['overdue'] == true;
    final hikeId = (hike['hID'] as num?)?.toInt();

    return Card(
      key: hikeId == null ? null : ValueKey('active-hike-card-$hikeId'),
      margin: const EdgeInsets.only(bottom: 12),
      color: isOverdue ? AppColors.errorSurface : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radiusCard),
        side: BorderSide(
          color: isOverdue ? AppColors.danger : AppColors.lightBorder,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.person_outline, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hike['hiker_name']?.toString() ?? 'Unknown hiker',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (isOverdue)
                  OverdueTag(
                    key: hikeId == null
                        ? null
                        : ValueKey('overdue-badge-$hikeId'),
                  )
                else
                  const Icon(Icons.directions_walk, color: AppColors.success),
              ],
            ),
            const Divider(height: 24),
            _detail(
              Icons.flag_outlined,
              'Destination',
              hike['destination']?.toString() ?? 'Not specified',
            ),
            if ((hike['route']?.toString() ?? '').isNotEmpty)
              _detail(Icons.route, 'Route', hike['route'].toString()),
            _detail(
              Icons.schedule,
              'Expected return',
              hike['expected_return']?.toString() ?? 'Not specified',
              emphasize: isOverdue,
            ),
            if (waypoints.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'WAYPOINTS',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 6),
              ...waypoints.asMap().entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${entry.key + 1}. ${entry.value}',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (hikeId != null) _buildActions(hike, hikeId, isOverdue),
          ],
        ),
      ),
    );
  }

  Widget _detail(
    IconData icon,
    String label,
    String value, {
    bool emphasize = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          SizedBox(
            width: AppConstants.detailLabelWidth,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: emphasize ? AppColors.danger : AppColors.text,
                fontWeight: emphasize ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
