import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_date_format.dart';
import 'party_members_summary.dart';

/// One open hike of the signed-in hiker, with the action that closes it.
class MyHikeCard extends StatelessWidget {
  const MyHikeCard({
    required this.hike,
    required this.upcoming,
    required this.busy,
    required this.actionEnabled,
    required this.onAction,
    this.overdue = false,
    super.key,
  });

  static const String upcomingLabel = 'Upcoming';
  static const String inProgressLabel = 'In Progress';
  static const String overdueLabel = 'Overdue';
  static const String cancelLabel = 'Cancel Hike';
  static const String confirmLabel = 'Confirm Safe Arrival';
  static const String waitLabel = 'Please wait…';
  static const String untitledHike = 'Untitled hike';

  final Map<String, dynamic> hike;
  final bool upcoming;
  final bool overdue;
  final bool busy;
  final bool actionEnabled;
  final VoidCallback onAction;

  String? _text(String key) {
    final value = hike[key];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  List<String> _names(String key) {
    final value = hike[key];
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map &&
            item['name'] is String &&
            (item['name'] as String).trim().isNotEmpty)
          (item['name'] as String).trim(),
    ];
  }

  String _time(String key) {
    final time = AppDateFormat.parseServerTime(hike[key]);
    return time == null
        ? AppConstants.emptyValue
        : AppDateFormat.dateTime(time);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const gap = AppConstants.spacingSm + AppConstants.spacingXs;
    final route = _text('route');
    final waypoints = _names('waypoints');

    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: AppColors.pageBackground,
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionLabel(icon: Icons.place, text: 'DESTINATION'),
                    const SizedBox(height: AppConstants.spacingXs),
                    Text(
                      _text('destination') ?? untitledHike,
                      style: textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              _StatusPill(upcoming: upcoming, overdue: overdue),
            ],
          ),
          const SizedBox(height: gap),
          Container(
            padding: const EdgeInsets.all(gap),
            decoration: BoxDecoration(
              color: AppColors.lightControl,
              borderRadius: BorderRadius.circular(AppConstants.radiusMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ScheduleItem(
                  icon: Icons.play_circle_outline,
                  label: 'Departure time',
                  value: _time('departure_time'),
                ),
                const SizedBox(height: gap),
                _ScheduleItem(
                  icon: Icons.flag_outlined,
                  label: 'Expected return time',
                  value: _time('expected_return'),
                  emphasize: overdue,
                ),
              ],
            ),
          ),
          if (route != null) ...[
            const SizedBox(height: gap),
            const _SectionLabel(icon: Icons.route, text: 'ROUTE DESCRIPTION'),
            const SizedBox(height: AppConstants.spacingXs),
            Text(route, style: textTheme.bodyMedium),
          ],
          if (waypoints.isNotEmpty) ...[
            const SizedBox(height: gap),
            const _SectionLabel(
              icon: Icons.location_on_outlined,
              text: 'INTERMEDIATE PASSAGE POINTS',
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Wrap(
              spacing: AppConstants.spacingSm,
              runSpacing: AppConstants.spacingSm,
              children: [
                for (var i = 0; i < waypoints.length; i++)
                  _WaypointChip(order: i + 1, name: waypoints[i]),
              ],
            ),
          ],
          const SizedBox(height: gap),
          PartyMembersSummary(hike: hike),
          const Divider(
            height: AppConstants.spacingLg,
            color: AppColors.lightBorder,
          ),
          _ActionButton(
            upcoming: upcoming,
            busy: busy,
            enabled: actionEnabled,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.upcoming, required this.overdue});

  final bool upcoming;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final color = overdue
        ? AppColors.danger
        : upcoming
        ? AppColors.primary
        : AppColors.success;
    final background = overdue
        ? AppColors.errorSurface
        : upcoming
        ? AppColors.infoBadge
        : AppColors.successBadge;
    final label = overdue
        ? MyHikeCard.overdueLabel
        : upcoming
        ? MyHikeCard.upcomingLabel
        : MyHikeCard.inProgressLabel;
    final text = Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingSm,
        vertical: AppConstants.spacingXs / 2,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
      ),
      child: overdue
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: AppConstants.iconSizeSm,
                  color: color,
                ),
                const SizedBox(width: AppConstants.spacingXs),
                text,
              ],
            )
          : text,
    );
  }
}

class _ScheduleItem extends StatelessWidget {
  const _ScheduleItem({
    required this.icon,
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: AppConstants.iconSizeLg, color: AppColors.primary),
        const SizedBox(width: AppConstants.spacingSm + AppConstants.spacingXs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                value,
                style: emphasize
                    ? textTheme.titleMedium?.copyWith(
                        color: AppColors.danger,
                        fontWeight: FontWeight.bold,
                      )
                    : textTheme.titleMedium,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: AppConstants.iconSizeSm, color: AppColors.primary),
        const SizedBox(width: AppConstants.spacingTight),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: AppColors.secondary),
          ),
        ),
      ],
    );
  }
}

class _WaypointChip extends StatelessWidget {
  const _WaypointChip({required this.order, required this.name});

  final int order;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingSm + AppConstants.spacingXs,
        vertical: AppConstants.spacingTight,
      ),
      decoration: BoxDecoration(
        color: AppColors.lightControl,
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Text(
        '$order. $name',
        style: Theme.of(context).textTheme.bodySmall,
        softWrap: true,
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.upcoming,
    required this.busy,
    required this.enabled,
    required this.onPressed,
  });

  final bool upcoming;
  final bool busy;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppConstants.radiusMd),
    );
    final icon = busy
        ? const SizedBox(
            width: AppConstants.iconSizeMd,
            height: AppConstants.iconSizeMd,
            child: CircularProgressIndicator(
              strokeWidth: AppConstants.progressStrokeWidth,
            ),
          )
        : Icon(
            upcoming ? Icons.cancel_outlined : Icons.check_circle_outline,
            size: AppConstants.iconSizeMd,
          );
    final label = Text(
      busy
          ? MyHikeCard.waitLabel
          : upcoming
          ? MyHikeCard.cancelLabel
          : MyHikeCard.confirmLabel,
    );
    final onTap = enabled ? onPressed : null;

    return SizedBox(
      width: double.infinity,
      child: upcoming
          ? OutlinedButton.icon(
              onPressed: onTap,
              icon: icon,
              label: label,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                backgroundColor: AppColors.errorSurface,
                side: BorderSide(
                  color: enabled ? AppColors.danger : AppColors.disabled,
                ),
                shape: shape,
              ),
            )
          : ElevatedButton.icon(
              onPressed: onTap,
              icon: icon,
              label: label,
              style: ElevatedButton.styleFrom(shape: shape),
            ),
    );
  }
}
