import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/reservation_edit_draft.dart';
import 'reservation_dietary_editor.dart';
import 'reservation_table_selector.dart';

typedef SaveReservationCallback =
    Future<void> Function(ReservationChanges changes);

/// Opens the staff reservation edit sheet. Resolves to `true` when saved.
Future<bool?> showReservationEditSheet(
  BuildContext context, {
  required Map<String, dynamic> booking,
  required SaveReservationCallback onSave,
  required List<TableOption> tables,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  builder: (_) => ReservationEditSheet(
    booking: booking,
    onSave: onSave,
    tables: tables,
  ),
);

class ReservationEditSheet extends StatefulWidget {
  const ReservationEditSheet({
    required this.booking,
    required this.onSave,
    required this.tables,
    super.key,
  });

  final Map<String, dynamic> booking;
  final SaveReservationCallback onSave;
  final List<TableOption> tables;

  @override
  State<ReservationEditSheet> createState() => _ReservationEditSheetState();
}

class _ReservationEditSheetState extends State<ReservationEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final ReservationEditDraft _draft;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _draft = ReservationEditDraft.fromBooking(widget.booking, widget.tables);
  }

  /// Rebuilds the sheet after an edit and hides any stale error.
  void _changed() => setState(() => _error = null);

  void _setPartySize(int size) {
    _draft.setPartySize(size);
    _changed();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final message = _draft.validate();
    if (message != null) {
      setState(() => _error = message);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_draft.changes);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = UserMessages.reservationUpdateFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingMd,
              AppConstants.spacingMd,
              AppConstants.spacingSm,
              AppConstants.spacingSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Edit reservation · ${widget.booking['contact_name']}',
                    style: textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppConstants.spacingMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Party size', style: textTheme.labelLarge),
                    const SizedBox(height: AppConstants.spacingSm),
                    _PartySizeStepper(
                      value: _draft.partySize,
                      canDecrease: _draft.partySize > 1,
                      canIncrease: _draft.partySize < _draft.maxPartySize,
                      onChanged: _setPartySize,
                    ),
                    if (_draft.partySize != _draft.originalSize)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: AppConstants.spacingXs,
                        ),
                        child: Text(
                          'Was ${_draft.originalSize}',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    // --- MH-226: dietary restrictions & allergies ---
                    const SizedBox(height: AppConstants.spacingLg),
                    Text(
                      'Dietary restrictions & allergies',
                      style: textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppConstants.spacingSm),
                    ReservationDietaryEditor(
                      needs: _draft.needs,
                      partySize: _draft.partySize,
                      onAdd: () =>
                          setState(() => _draft.needs.add(DietaryNeed())),
                      onRemove: (need) =>
                          setState(() => _draft.needs.remove(need)),
                      onChanged: _changed,
                    ),
                    // --- MH-227: table reassignment ---
                    const SizedBox(height: AppConstants.spacingLg),
                    Text('Tables', style: textTheme.labelLarge),
                    const SizedBox(height: AppConstants.spacingSm),
                    ReservationTableSelector(
                      draft: _draft,
                      onSeats: (table, seats) {
                        _draft.setSeats(table, seats);
                        _changed();
                      },
                      onReset: () {
                        _draft.resetSeats();
                        _changed();
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: AppConstants.spacingMd),
                      Container(
                        padding: const EdgeInsets.all(AppConstants.spacingCozy),
                        color: AppColors.errorSurface,
                        child: Text(
                          _error!,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingCozy),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: AppConstants.progressStrokeWidth,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save changes'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PartySizeStepper extends StatelessWidget {
  const _PartySizeStepper({
    required this.value,
    required this.canDecrease,
    required this.canIncrease,
    required this.onChanged,
  });

  final int value;
  final bool canDecrease;
  final bool canIncrease;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.spacingSm),
      decoration: BoxDecoration(
        color: AppColors.lightControl,
        borderRadius: BorderRadius.circular(AppConstants.radiusMd),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            color: AppColors.primary,
            tooltip: 'Decrease party size',
            onPressed: canDecrease ? () => onChanged(value - 1) : null,
          ),
          Text(
            '$value ${value == 1 ? 'person' : 'people'}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            color: AppColors.primary,
            tooltip: 'Increase party size',
            onPressed: canIncrease ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}
