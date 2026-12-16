import 'package:flutter/material.dart';

import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import '../../domain/entities/reservation_edit_draft.dart';
import 'reservation_edit_sheet.dart';

/// Edits a reservation from the staff portal. Returns true when saved.
/// [onRefresh] reloads the staff bookings list after a successful save.
Future<bool> editStaffReservation(
  BuildContext context, {
  required MountainHutApi api,
  required Map<String, dynamic> booking,
  required Future<void> Function() onRefresh,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void show(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  final List<TableOption> tables;
  try {
    final slot = await api.getSlot(booking['tsID'] as int);
    tables = TableOption.forBooking(slot, booking);
  } on ApiException catch (e) {
    show(e.message);
    return false;
  } catch (_) {
    show(UserMessages.reservationsLoadFailed);
    return false;
  }
  if (!context.mounted) return false;

  Object? emailStatus;
  final saved = await showReservationEditSheet(
    context,
    booking: booking,
    tables: tables,
    onSave: (changes) async {
      final response = await api.updateStaffBooking(
        booking['bID'] as int,
        people: changes.partySize,
        requirements: changes.requirements,
        tables: changes.tables,
      );
      emailStatus = (response['notification'] as Map?)?['status'];
    },
  );
  if (saved != true) return false;

  show(switch (emailStatus) {
    'accepted' => UserMessages.reservationUpdatedEmailSent,
    'failed' => UserMessages.reservationUpdatedEmailFailed,
    _ => UserMessages.reservationUpdated,
  });
  await onRefresh();
  return true;
}
