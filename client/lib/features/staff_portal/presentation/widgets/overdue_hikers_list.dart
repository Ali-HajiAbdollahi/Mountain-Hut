import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import 'overdue_alert_modal.dart';
import 'overdue_badge.dart';

typedef OverdueHikerItem = Map<String, dynamic>;

/// The hikers who are overdue (one row per hike), still visible after the
/// pop-up has been closed, until the alert is acknowledged.
class OverdueHikersList extends StatelessWidget {
  const OverdueHikersList({
    required this.hikers,
    this.onSelectHiker,
    super.key,
  });

  final List<OverdueHikerItem> hikers;
  final ValueChanged<OverdueHikerItem>? onSelectHiker;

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
            Material(
              color: Colors.transparent,
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: hikers.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, index) {
                  final hiker = hikers[index];
                  final name =
                      (hiker['hiker_name'] as String?) ?? 'Unknown hiker';
                  final destination = (hiker['destination'] as String?) ?? '—';
                  final expected = (hiker['expected_return'] as String?) ?? '—';

                  return ListTile(
                    dense: true,
                    onTap: onSelectHiker == null
                        ? null
                        : () => onSelectHiker!(hiker),
                    leading: Icon(
                      Icons.warning_amber_rounded,
                      color: escalationColor(hiker),
                      size: 20,
                    ),
                    title: Text(name, style: textTheme.bodyMedium),
                    subtitle: Text(
                      '$destination · expected back $expected',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    trailing: Text(
                      overdueLabel(hiker),
                      style: textTheme.labelSmall?.copyWith(
                        color: escalationColor(hiker),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
