import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

class PartyMembersSummary extends StatelessWidget {
  const PartyMembersSummary({
    required this.hike,
    this.showNotSpecified = false,
    super.key,
  });

  final Map<String, dynamic> hike;
  final bool showNotSpecified;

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
            const Icon(
              Icons.group_outlined,
              size: AppConstants.iconSizeSm,
              color: AppColors.primary,
            ),
            const SizedBox(width: AppConstants.spacingTight),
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
              phone != null && phone!.isNotEmpty ? '$name · $phone' : name,
              style: Theme.of(context).textTheme.bodySmall,
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }
}
