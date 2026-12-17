// MH-15 Cancel a reservation — E2E (real app + real backend)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers/e2e.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late DateTime day;
  late int slotId;
  late Hiker marco;
  late int bookingId;

  setUpAll(checkBackend);

  setUp(() async {
    day = await freshDay();
    slotId = await createSlot(day, '12:00', '13:00', tablesOf([4]));
    marco = await newHiker('Marco Cancel');
    bookingId = ((await bookAs(marco, slotId, 4))['bID'] as num).toInt();
  });

  Future<Object?> freeSeats() async => (await slotsOn(day)).single['free_seats'];

  Finder reservationOf(Hiker hiker) => find.textContaining('${hiker.name} · ');

  Future<void> openReservations(WidgetTester tester, String email) async {
    await launchApp(tester);
    await signInFromNavigation(tester, email);
    await tap(tester, find.text('Dining'));
    await tap(tester, find.text('Reservations'));
    await tap(tester, find.byIcon(Icons.calendar_today_outlined));
    await typeInDatePicker(tester, day);
    await waitFor(tester, reservationOf(marco));
  }

  Future<void> openCancelDialog(WidgetTester tester) async {
    await openReservations(tester, wardenEmail);
    await tap(tester, find.byKey(ValueKey('cancel-reservation-$bookingId')));
    await waitFor(tester, find.text('Cancel this reservation?'));
  }

  Future<void> confirm(WidgetTester tester) async {
    await tap(tester, find.widgetWithText(FilledButton, 'Cancel reservation'));
    await waitFor(tester, find.textContaining('Reservation cancelled'));
    await waitUntilGone(tester, find.byType(CircularProgressIndicator));
  }

  testWidgets('MH-15: the warden cancels a reservation and finds it among the cancelled ones', (tester) async {
    await openCancelDialog(tester);
    await type(tester, find.widgetWithText(TextField, 'Reason (optional)'), 'Snow storm');
    await confirm(tester);
    expect(reservationOf(marco), findsNothing);

    await tap(tester, find.byKey(const ValueKey('reservation-filter-cancelled')));
    await waitFor(tester, reservationOf(marco));
    expect(find.textContaining('Reason: Snow storm'), findsOneWidget);
    expect(find.byTooltip('Cancel reservation'), findsNothing);
  });

  testWidgets('MH-15: the hiker sees that the reservation was cancelled', (tester) async {
    await openCancelDialog(tester);
    await type(tester, find.widgetWithText(TextField, 'Reason (optional)'), 'Snow storm');
    await confirm(tester);

    await launchApp(tester);
    await signInFromNavigation(tester, marco.email);
    await tap(tester, find.text('My Bookings'));
    await waitFor(tester, find.text('● Cancelled'));
    expect(find.text('Cancelled by the hut'), findsOneWidget);
    expect(find.text('Reason: Snow storm'), findsOneWidget);
  });

  testWidgets('MH-15: the seats of a cancelled reservation can be booked by another hiker', (tester) async {
    final sara = await newHiker('Sara Cancel');
    expect(await freeSeats(), 0);

    await openCancelDialog(tester);
    await confirm(tester);
    expect(await freeSeats(), 4);

    await bookAs(sara, slotId, 4);
    expect(await freeSeats(), 0);
  });

  testWidgets('MH-15: nothing changes if the warden keeps the reservation', (tester) async {
    await openCancelDialog(tester);
    await tap(tester, find.text('Keep reservation'));
    await waitUntilGone(tester, find.byType(AlertDialog));

    expect(reservationOf(marco), findsOneWidget);
    expect((await bookingsOf(marco)).single['status'], 'active');
    expect(await freeSeats(), 0);
  });

  testWidgets('MH-15: an employee who is not the warden cannot cancel a reservation', (tester) async {
    await openReservations(tester, staffEmail);
    expect(find.byTooltip('Edit reservation'), findsOneWidget);
    expect(find.byTooltip('Cancel reservation'), findsNothing);

    for (final email in [staffEmail, marco.email]) {
      await expectLater(
        asUser(email, (api) => api.cancelStaffBooking(bookingId)),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
    }
    expect((await bookingsOf(marco)).single['status'], 'active');
  });
}
