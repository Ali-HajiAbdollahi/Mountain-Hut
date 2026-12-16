import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/reservation_edit_draft.dart';

class ReservationDietaryEditor extends StatelessWidget {
  const ReservationDietaryEditor({
    required this.needs,
    required this.partySize,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
    super.key,
  });

  final List<DietaryNeed> needs;
  final int partySize;
  final VoidCallback onAdd;
  final ValueChanged<DietaryNeed> onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (needs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
            child: Text(
              'No dietary restrictions or allergies.',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        for (final need in needs)
          Padding(
            key: ObjectKey(need),
            padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
            child: Container(
              padding: const EdgeInsets.all(AppConstants.spacingSm),
              decoration: BoxDecoration(
                color: AppColors.lightControl,
                borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                border: Border.all(color: AppColors.lightBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: need.description,
                          maxLength: ReservationEditDraft.maxDescriptionLength,
                          autovalidateMode: AutovalidateMode.always,
                          decoration: const InputDecoration(
                            hintText: 'e.g. Gluten-free, peanut allergy',
                            fillColor: AppColors.surface,
                            counterText: '',
                            errorMaxLines:
                                AppConstants.validationMessageMaxLines,
                          ),
                          onChanged: (value) {
                            need.description = value;
                            onChanged();
                          },
                          validator: (value) => (value?.trim().isEmpty ?? true)
                              ? 'Describe the restriction.'
                              : null,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.remove_circle_outline,
                          color: AppColors.danger,
                        ),
                        tooltip: 'Remove restriction',
                        onPressed: () => onRemove(need),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppConstants.spacingTight),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          // The key rebuilds the field when the party size
                          // changes, so the initial value stays in sync.
                          key: ValueKey(
                            'people-${identityHashCode(need)}-$partySize-${need.people}',
                          ),
                          initialValue: need.people,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            fillColor: AppColors.surface,
                          ),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('People not specified'),
                            ),
                            for (var i = 1; i <= partySize; i++)
                              DropdownMenuItem<int?>(
                                value: i,
                                child: Text(
                                  '$i ${i == 1 ? 'person' : 'people'}',
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            need.people = value;
                            onChanged();
                          },
                        ),
                      ),
                      const SizedBox(width: AppConstants.spacingSm),
                      Text('Allergy', style: textTheme.bodySmall),
                      Switch(
                        value: need.allergy,
                        activeThumbColor: AppColors.primary,
                        onChanged: (value) {
                          need.allergy = value;
                          onChanged();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        TextButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add),
          label: const Text('Add Dietary Restriction'),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
          ),
        ),
      ],
    );
  }
}
