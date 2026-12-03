import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

class OccupancySlotCard extends StatelessWidget {
  const OccupancySlotCard({required this.slot, super.key});

  final Map<String, dynamic> slot;

  int get _booked => (slot['booked_seats'] as num?)?.toInt() ?? 0;
  int get _capacity => (slot['total_capacity'] as num?)?.toInt() ?? 0;
  int get _free => (_capacity - _booked).clamp(0, _capacity);
  double get _fill => _capacity == 0 ? 0 : (_booked / _capacity).clamp(0, 1);

  String _timeLabel(String? raw) {
    if (raw == null || raw.length < 16) return raw ?? '';
    return raw.substring(11, 16);
  }

  Color get _statusColor {
    if (_fill >= 1.0) return AppColors.danger;
    if (_fill >= 0.8) return Colors.orange;
    return AppColors.success;
  }

  String get _statusLabel {
    if (_fill >= 1.0) return 'FULL';
    if (_fill >= 0.8) return 'ALMOST FULL';
    return 'AVAILABLE';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final startLabel = _timeLabel(slot['start_time'] as String?);
    final endLabel = _timeLabel(slot['end_time'] as String?);

    return Container(
      margin: const EdgeInsets.only(bottom: AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: AppColors.background,
            child: Row(
              children: [
                const Icon(Icons.schedule,
                    size: 16, color: AppColors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$startLabel – $endLabel',
                    style: textTheme.labelLarge,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  color: _statusColor.withValues(alpha: 0.15),
                  child: Text(
                    _statusLabel,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: _statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Numbers row
                Row(
                  children: [
                    Expanded(
                      child: _StatBox(
                        label: 'Booked',
                        value: '$_booked',
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatBox(
                        label: 'Free',
                        value: '$_free',
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatBox(
                        label: 'Total',
                        value: '$_capacity',
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Progress bar
                ClipRRect(
                  child: LinearProgressIndicator(
                    value: _fill,
                    minHeight: 10,
                    backgroundColor: AppColors.lightBorder,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(_statusColor),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${(_fill * 100).round()}% occupied',
                  style: textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      color: AppColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.secondary,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}