import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import 'overdue_badge.dart';

typedef OverdueHikerItem = Map<String, dynamic>;

class OverdueHikersList extends StatelessWidget {
  const OverdueHikersList({
    required this.hikers,
    this.onSelectHiker,
    super.key,
  });

  final List<OverdueHikerItem> hikers;
  final ValueChanged<OverdueHikerItem>? onSelectHiker;

  DateTime? _parseReturnTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  }

  String _timeLabel(String? raw) {
    if (raw == null || raw.length < 16) return raw ?? '—';
    return raw.substring(11, 16);
  }

  String _elapsedLabel(String? raw) {
    final expected = _parseReturnTime(raw);
    if (expected == null) return 'Overdue';
    final diff = DateTime.now().difference(expected);
    if (diff.isNegative) return 'Just overdue';
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    if (hours == 0) return '$minutes' 'm overdue';
    return '$hours' 'h $minutes' 'm overdue';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMd,
              vertical: 10,
            ),
            color: AppColors.errorSurface,
            child: Row(
              children: [
                OverdueBadge(
                  count: hikers.length,
                  child: const Icon(
                    Icons.directions_walk,
                    color: AppColors.danger,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Overdue Hikers',
                    style: textTheme.labelLarge?.copyWith(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${hikers.length}',
                  style: textTheme.labelLarge?.copyWith(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (hikers.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              child: Text(
                'No overdue hikers right now.',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: hikers.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) {
                final hiker = hikers[index];
                final name = (hiker['hiker_name'] as String?) ?? 'Unknown hiker';
                final returnRaw = hiker['expected_return_time'] as String?;
                final phone = (hiker['hiker_phone'] as String?) ?? '—';

                return ListTile(
                  dense: true,
                  onTap: onSelectHiker == null
                      ? null
                      : () => onSelectHiker!(hiker),
                  leading: const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.danger,
                    size: 20,
                  ),
                  title: Text(name, style: textTheme.bodyMedium),
                  subtitle: Text(
                    'Return ${_timeLabel(returnRaw)} · $phone',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  trailing: Text(
                    _elapsedLabel(returnRaw),
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
