import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

class TableOption {
  const TableOption({
    required this.id,
    required this.label,
    required this.capacity,
    required this.taken,
  });

  final int id;
  final String label;
  final int capacity;

  /// Seats already booked at this table in the slot (this reservation included).
  final int taken;

  /// VERIFICARE le chiavi con la risposta di GET /timeslots/:id e slotDao.js.
  factory TableOption.fromJson(Map<String, dynamic> json) {
    final id = ((json['tableID'] ?? json['id']) as num).toInt();
    return TableOption(
      id: id,
      label: json['name']?.toString() ?? 'Table $id',
      capacity: (json['capacity'] as num?)?.toInt() ?? 0,
      taken: (json['booked_seats'] as num?)?.toInt() ?? 0,
    );
  }

  /// Free seats if this reservation moved here. On the table it already
  /// occupies, its own seats count as free.
  int seatsFreeFor({
    required int? currentTableId,
    required int currentPartySize,
  }) => capacity - taken + (id == currentTableId ? currentPartySize : 0);
}

class ReservationTableSelector extends StatelessWidget {
  const ReservationTableSelector({
    required this.tables,
    required this.selectedId,
    required this.currentTableId,
    required this.currentPartySize,
    required this.partySize,
    required this.onSelected,
    super.key,
  });

  final List<TableOption> tables;
  final int? selectedId;
  final int? currentTableId;
  final int currentPartySize;
  final int partySize;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        for (final table in tables)
          Builder(
            builder: (_) {
              final left = table.seatsFreeFor(
                currentTableId: currentTableId,
                currentPartySize: currentPartySize,
              );
              final fits = left >= partySize;
              final selected = table.id == selectedId;
              final isCurrent = table.id == currentTableId;

              return Padding(
                padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                  onTap: fits ? () => onSelected(table.id) : null,
                  child: Container(
                    padding: const EdgeInsets.all(AppConstants.spacingCozy),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary.withValues(alpha: 0.08)
                          : AppColors.lightControl,
                      borderRadius: BorderRadius.circular(
                        AppConstants.radiusMd,
                      ),
                      border: Border.all(
                        color: selected
                            ? AppColors.primary
                            : AppColors.lightBorder,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: fits
                              ? AppColors.primary
                              : AppColors.textSecondary,
                          size: AppConstants.iconSizeLg,
                        ),
                        const SizedBox(width: AppConstants.spacingCozy),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isCurrent
                                    ? '${table.label} (current)'
                                    : table.label,
                                style: textTheme.labelLarge,
                              ),
                              Text(
                                fits
                                    ? '$left of ${table.capacity} seats free'
                                    : 'Only $left seats free — not enough for $partySize',
                                style: textTheme.bodySmall?.copyWith(
                                  color: fits
                                      ? AppColors.textSecondary
                                      : AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
