import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import 'overdue_alert_modal.dart';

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

    return Card(
      color: AppColors.surface,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      borderOnForeground: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.radiusCard),
        side: const BorderSide(color: AppColors.danger),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(count: hikers.length),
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
              child: Column(
                children: [
                  for (var index = 0; index < hikers.length; index++) ...[
                    if (index > 0)
                      const Divider(height: 1, color: AppColors.lightBorder),
                    _HikerRow(hiker: hikers[index], onTap: onSelectHiker),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.errorSurface,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingCozy,
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.danger,
            size: AppConstants.iconSizeLg,
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Text(
              'Overdue Hikers',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingSm,
                vertical: AppConstants.spacingXs,
              ),
              decoration: const ShapeDecoration(
                color: AppColors.danger,
                shape: StadiumBorder(),
              ),
              child: Text(
                count > 99 ? '99+' : '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HikerRow extends StatelessWidget {
  const _HikerRow({required this.hiker, required this.onTap});

  final OverdueHikerItem hiker;
  final ValueChanged<OverdueHikerItem>? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final name = (hiker['hiker_name'] as String?) ?? 'Unknown hiker';
    final destination = (hiker['destination'] as String?) ?? '—';
    final expected = (hiker['expected_return'] as String?) ?? '—';
    final color = escalationColor(hiker);

    return InkWell(
      onTap: onTap == null ? null : () => onTap!(hiker),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingCozy,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppConstants.spacingSm),
              decoration: const BoxDecoration(
                color: AppColors.errorSurface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                color: color,
                size: AppConstants.iconSizeLg,
              ),
            ),
            const SizedBox(width: AppConstants.spacingCozy),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$destination · expected back $expected',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppConstants.spacingSm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingSm,
                vertical: AppConstants.spacingXs,
              ),
              decoration: const ShapeDecoration(
                color: AppColors.errorSurface,
                shape: StadiumBorder(),
              ),
              child: Text(
                overdueLabel(hiker),
                style: textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
