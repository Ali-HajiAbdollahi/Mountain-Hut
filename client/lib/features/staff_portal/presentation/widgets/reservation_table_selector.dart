import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/reservation_edit_draft.dart';

/// Assigns the party to one or more tables (MH-227).
class ReservationTableSelector extends StatelessWidget {
  const ReservationTableSelector({
    required this.draft,
    required this.onSeats,
    required this.onReset,
    super.key,
  });

  final ReservationEditDraft draft;
  final void Function(int table, int seats) onSeats;
  final VoidCallback onReset;

  String get _summary {
    if (draft.manualSeating) {
      return '${draft.assignedSeats} of ${draft.partySize} people seated';
    }
    return draft.partySize == draft.originalSize
        ? 'Change the seats to move people to other tables.'
        : 'The tables will be assigned automatically, unless you choose them.';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final complete =
        !draft.manualSeating || draft.assignedSeats == draft.partySize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _summary,
          style: textTheme.bodySmall?.copyWith(
            color: complete ? AppColors.textSecondary : AppColors.danger,
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        for (final table in draft.options)
          _TableRow(
            table: table,
            seats: draft.seats[table.number] ?? 0,
            onChanged: (seats) => onSeats(table.number, seats),
          ),
        if (draft.manualSeating)
          TextButton(
            onPressed: onReset,
            child: const Text('Undo table changes'),
          ),
      ],
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.table,
    required this.seats,
    required this.onChanged,
  });

  final TableOption table;
  final int seats;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final left = table.available - seats;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingCozy,
          vertical: AppConstants.spacingXs,
        ),
        decoration: BoxDecoration(
          color: AppColors.lightControl,
          borderRadius: BorderRadius.circular(AppConstants.radiusMd),
          border: Border.all(
            color: seats > 0 ? AppColors.primary : AppColors.lightBorder,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Table ${table.number}', style: textTheme.labelLarge),
                  Text(
                    '$left of ${table.capacity} seats free',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.remove_circle_outline),
              color: AppColors.primary,
              tooltip: 'Remove a person from table ${table.number}',
              onPressed: seats > 0 ? () => onChanged(seats - 1) : null,
            ),
            Text('$seats', style: textTheme.titleMedium),
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              color: AppColors.primary,
              tooltip: 'Add a person to table ${table.number}',
              onPressed: left > 0 ? () => onChanged(seats + 1) : null,
            ),
          ],
        ),
      ),
    );
  }
}
