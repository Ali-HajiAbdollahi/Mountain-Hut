import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/reservation_edit_draft.dart';

class ReservationGuestsEditor extends StatelessWidget {
  const ReservationGuestsEditor({
    required this.guests,
    required this.partySize,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
    super.key,
  });

  final List<ReservationGuest> guests;
  final int partySize;
  final VoidCallback onAdd;
  final ValueChanged<ReservationGuest> onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final full = guests.length >= partySize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Guest names are optional — partial lists are fine '
          '(${guests.length}/$partySize listed).',
          style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        for (final guest in guests)
          Padding(
            key: ObjectKey(guest),
            padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
            child: Container(
              padding: const EdgeInsets.all(AppConstants.spacingSm),
              decoration: BoxDecoration(
                color: AppColors.lightControl,
                borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                border: Border.all(color: AppColors.lightBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.person_outline, color: AppColors.primary),
                  const SizedBox(width: AppConstants.spacingSm),
                  Expanded(
                    child: TextFormField(
                      initialValue: guest.name,
                      autovalidateMode: AutovalidateMode.always,
                      decoration: const InputDecoration(
                        hintText: 'Guest name',
                        fillColor: AppColors.surface,
                        errorMaxLines: AppConstants.validationMessageMaxLines,
                      ),
                      onChanged: (value) {
                        guest.name = value;
                        onChanged();
                      },
                      validator: (value) =>
                          (value?.trim().length ?? 0) >
                              ReservationEditDraft.maxGuestNameLength
                          ? 'Name must be at most '
                                '${ReservationEditDraft.maxGuestNameLength} characters.'
                          : null,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      color: AppColors.danger,
                    ),
                    tooltip: 'Remove guest',
                    onPressed: () => onRemove(guest),
                  ),
                ],
              ),
            ),
          ),
        TextButton.icon(
          onPressed: full ? null : onAdd,
          icon: const Icon(Icons.add),
          label: const Text('Add Guest'),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
          ),
        ),
        if (full)
          Text(
            'Increase the party size to add more guests.',
            style: textTheme.bodySmall,
          ),
      ],
    );
  }
}
