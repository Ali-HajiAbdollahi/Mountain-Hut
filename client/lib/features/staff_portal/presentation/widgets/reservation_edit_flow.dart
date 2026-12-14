import 'package:flutter/material.dart';

import '../../../../core/errors/user_messages.dart';
import '../../../../core/network/mountain_hut_api.dart';
import 'reservation_edit_sheet.dart';
import 'reservation_table_selector.dart';

/// Edits a reservation from the staff portal. Returns true when saved.
/// [onRefresh] reloads the staff bookings list after a successful save.
Future<bool> editStaffReservation(
  BuildContext context, {
  required MountainHutApi api,
  required Map<String, dynamic> booking,
  required String hikerName,
  required Future<void> Function() onRefresh,
  List<TableOption> tables = const [],
}) async {
  final messenger = ScaffoldMessenger.of(context);
  // VERIFICARE la chiave dell'id prenotazione
  final id = ((booking['bookingID'] ?? booking['id']) as num?)?.toInt();
  if (id == null) {
    messenger.showSnackBar(
      const SnackBar(content: Text(UserMessages.reservationUpdateFailed)),
    );
    return false;
  }

  final saved = await showReservationEditSheet(
    context,
    booking: booking,
    hikerName: hikerName,
    tables: tables,
    onSave: (result) => api.updateStaffBooking(
      id,
      people: result.partySize,
      requirements: result.requirements,
      tableId: result.tableId,
    ),
  );
  if (saved != true) return false;

  messenger.showSnackBar(
    const SnackBar(content: Text(UserMessages.reservationUpdated)),
  );
  await onRefresh();
  return true;
}