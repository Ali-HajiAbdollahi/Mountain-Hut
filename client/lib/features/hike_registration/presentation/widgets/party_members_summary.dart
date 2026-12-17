import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

class PartyMembersSummary extends StatelessWidget {
  const PartyMembersSummary({
    required this.hike,
    this.showNotSpecified = false,
    this.showHeaderIcon = true,
    this.listLayout = false,
    super.key,
  });

  final Map<String, dynamic> hike;
  final bool showNotSpecified;

  /// Hide the group icon when the surrounding screen already shows one.
  final bool showHeaderIcon;

  /// Full-width rows instead of floating chips.
  final bool listLayout;

  @override
  Widget build(BuildContext context) {
    final rawPeople = hike['participants'];
    final people = <({String name, String? phone})>[
      if (rawPeople is List)
        for (final person in rawPeople)
          if (person is Map &&
              person['name'] is String &&
              (person['name'] as String).trim().isNotEmpty)
            (
              name: (person['name'] as String).trim(),
              phone: person['phone'] is String
                  ? (person['phone'] as String).trim()
                  : null,
            ),
    ];
    final size = hike['party_size'];
    final count = size is int && size > 0 ? size : people.length;
    if (count == 0 && !showNotSpecified) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (showHeaderIcon) ...[
              const Icon(
                Icons.group_outlined,
                size: AppConstants.iconSizeSm,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppConstants.spacingTight),
            ],
            Expanded(
              child: Text(
                count > 0 ? 'PARTY MEMBERS · $count' : 'PARTY MEMBERS',
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: AppColors.secondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingXs),
        if (count == 0)
          Text('Not specified', style: Theme.of(context).textTheme.bodyMedium)
        else if (people.isEmpty)
          Text(
            'No member details provided',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          )
        else ...[
          if (people.length < count) ...[
            Text(
              '${people.length} of $count listed',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppConstants.spacingXs),
          ],
          if (listLayout)
            for (final person in people)
              Padding(
                padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
                child: _PartyMemberTile(name: person.name, phone: person.phone),
              )
          else
            Wrap(
              spacing: AppConstants.spacingSm,
              runSpacing: AppConstants.spacingSm,
              children: [
                for (final person in people)
                  _PartyMemberChip(name: person.name, phone: person.phone),
              ],
            ),
        ],
      ],
    );
  }
}

String _memberLabel(String name, String? phone) =>
    phone != null && phone.isNotEmpty ? '$name · $phone' : name;

class _PartyMemberTile extends StatelessWidget {
  const _PartyMemberTile({required this.name, this.phone});

  final String name;
  final String? phone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingCozy,
        vertical: AppConstants.spacingSm,
      ),
      decoration: BoxDecoration(
        color: AppColors.lightControl,
        borderRadius: BorderRadius.circular(AppConstants.radiusMd),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppConstants.spacingXs),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_outline,
              size: AppConstants.iconSizeMd,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: AppConstants.spacingCozy),
          Expanded(
            child: Text(
              _memberLabel(name, phone),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PartyMemberChip extends StatelessWidget {
  const _PartyMemberChip({required this.name, this.phone});

  final String name;
  final String? phone;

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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.person_outline,
            size: AppConstants.iconSizeSm,
            color: AppColors.primary,
          ),
          const SizedBox(width: AppConstants.spacingXs),
          Flexible(
            child: Text(
              _memberLabel(name, phone),
              style: Theme.of(context).textTheme.bodySmall,
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}
