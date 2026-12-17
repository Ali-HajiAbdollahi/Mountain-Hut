// MH-15 Cancel a reservation — integration tests (Reservations tab and navigation of the warden, fake API)
import 'dart:async';

import 'package:client/core/navigation/app_navigation.dart';
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/domain/entities/service_slot.dart';
import 'package:client/features/staff_portal/presentation/pages/active_hikes_page.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_controller.dart';
import 'package:client/features/staff_portal/presentation/widgets/staff_portal_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

class CancelApi extends FakeApi {
  Object? cancelStaffError;
  Completer<void>? cancelGate;
  Object? emailStatus = 'accepted';

  @override
  Future<List<Map<String, dynamic>>> listStaffBookingsByStatus({required String date, String? status}) async {
    calls.add(Call('listByStatus', {'date': date, 'status': status}));
    if (staffBookingsError != null) throw staffBookingsError!;
    return [
      for (final booking in staffBookings)
        if (status == null || booking['status'] == status) booking,
    ];
  }

  @override
  Future<Map<String, dynamic>> cancelStaffBooking(int id, {String? reason}) async {
    calls.add(Call('cancelStaffBooking', {'id': id, 'reason': reason}));
    if (cancelGate != null) await cancelGate!.future;
    if (cancelStaffError != null) throw cancelStaffError!;
    staffBookings = [
      for (final booking in staffBookings)
        if (booking['bID'] == id)
          {...booking, 'status': 'cancelled', 'cancel_reason': reason, 'tables': <Map<String, dynamic>>[]}
        else
          booking,
    ];
    return {'booking': {'bID': id}, 'notification': {'status': emailStatus}};
  }

  @override
  Future<List<Map<String, dynamic>>> hikeAlerts({int after = 0}) async => [];

  @override
  Future<Map<String, dynamic>> occupancy(String date, {String period = 'day'}) async =>
      {'period': period, 'from': '$date 00:00', 'to': '', 'slots': <Map<String, dynamic>>[]};
}

void main() {
  late CancelApi api;
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 12);

  setUp(() {
    OverdueAlerts.instance.reset();
    api = CancelApi()
      ..staffBookings = [
        {...bookingJson(bID: 7, start: tomorrow), 'status': 'active'},
        {...bookingJson(bID: 8, start: tomorrow, people: 2), 'contact_name': 'Sara Verdi', 'status': 'active'},
        {
          ...bookingJson(bID: 9, start: tomorrow, tables: const []),
          'contact_name': 'Luca Neri',
          'status': 'cancelled',
          'cancel_reason': 'Kitchen closed',
        },
      ];
  });
  tearDown(OverdueAlerts.instance.reset);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openList(WidgetTester tester, {bool isWarden = true}) async {
    await pumpPage(tester, Scaffold(body: StaffPortalBody(api: api, isWarden: isWarden)));
    await tap(tester, find.text('Reservations'));
  }

  Future<void> openDialog(WidgetTester tester) async {
    await openList(tester);
    await tap(tester, find.byKey(const ValueKey('cancel-reservation-7')));
  }

  Future<void> confirm(WidgetTester tester) =>
      tap(tester, find.widgetWithText(FilledButton, 'Cancel reservation'));

  Future<void> filterBy(WidgetTester tester, String name) =>
      tap(tester, find.byKey(ValueKey('reservation-filter-$name')));

  group('Cancelling a reservation', () {
    testWidgets('the warden confirms, with a reason, and the reservation leaves the active ones', (tester) async {
      await openDialog(tester);
      expect(find.text('Cancel this reservation?'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('Marco Bianchi · MH-7')),
        findsOneWidget,
      );
      expect(api.called('cancelStaffBooking'), isEmpty);

      await tester.enterText(find.widgetWithText(TextField, 'Reason (optional)'), ' Snow storm ');
      await confirm(tester);

      expect(api.called('cancelStaffBooking').single.args, {'id': 7, 'reason': 'Snow storm'});
      expect(find.text('Reservation cancelled. The hiker has been notified by email.'), findsOneWidget);
      expect(find.text('Marco Bianchi · MH-7'), findsNothing);
      expect(find.text('Sara Verdi · MH-8'), findsOneWidget);
    });

    testWidgets('the reason is optional', (tester) async {
      await openDialog(tester);
      await confirm(tester);
      expect(api.called('cancelStaffBooking').single.args, {'id': 7, 'reason': null});
    });

    testWidgets('the warden can change their mind and keep the reservation', (tester) async {
      await openDialog(tester);
      await tap(tester, find.text('Keep reservation'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(api.called('cancelStaffBooking'), isEmpty);
      expect(find.text('Marco Bianchi · MH-7'), findsOneWidget);
    });

    testWidgets('the request is sent only once while it is in progress', (tester) async {
      api.cancelGate = Completer<void>();
      await openDialog(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel reservation'));
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Keep reservation')).onPressed, isNull);

      api.cancelGate!.complete();
      await tester.pumpAndSettle();
      expect(api.called('cancelStaffBooking'), hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
    });

    for (final (status, message) in [
      ('failed', 'Reservation cancelled, but the email to the hiker could not be sent.'),
      ('skipped', 'Reservation cancelled.'),
    ]) {
      testWidgets('says whether the hiker was notified: $status', (tester) async {
        api.emailStatus = status;
        await openDialog(tester);
        await confirm(tester);
        expect(find.text(message), findsOneWidget);
      });
    }

    testWidgets('a reservation already cancelled is reported and the list is updated', (tester) async {
      api.cancelStaffError = const ApiException(409, 'CONFLICT', 'Booking already cancelled');
      await openDialog(tester);
      await confirm(tester);
      expect(find.text('This reservation was already cancelled.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(api.called('listByStatus'), hasLength(2));
    });

    testWidgets('an error keeps the dialog open, so that the warden can try again', (tester) async {
      api.cancelStaffError = Exception('offline');
      await openDialog(tester);
      await confirm(tester);
      expect(find.text("We couldn't cancel this reservation. Please try again."), findsOneWidget);

      api.cancelStaffError = null;
      await confirm(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Marco Bianchi · MH-7'), findsNothing);
    });

    testWidgets('the seats shown in Planning are loaded again after a cancellation', (tester) async {
      await openDialog(tester);
      await confirm(tester);
      final before = api.called('listSlots').length;
      await tap(tester, find.text('Planning'));
      expect(api.called('listSlots').length, greaterThan(before));
    });

    testWidgets('an employee who is not the warden can edit but not cancel', (tester) async {
      await openList(tester, isWarden: false);
      expect(find.byTooltip('Edit reservation'), findsWidgets);
      expect(find.byTooltip('Cancel reservation'), findsNothing);
      expect(find.byKey(const ValueKey('reservation-filter-cancelled')), findsNothing);
    });
  });

  group('Reservations seen by the warden', () {
    testWidgets('can be filtered by status', (tester) async {
      await openList(tester);
      expect(find.text('Luca Neri · MH-9'), findsNothing);

      await filterBy(tester, 'cancelled');
      expect(find.text('Luca Neri · MH-9'), findsOneWidget);
      expect(find.textContaining('Reason: Kitchen closed'), findsOneWidget);
      expect(find.byKey(const ValueKey('cancelled-badge-9')), findsOneWidget);
      expect(find.byTooltip('Edit reservation'), findsNothing);
      expect(find.byTooltip('Cancel reservation'), findsNothing);

      await filterBy(tester, 'all');
      await filterBy(tester, 'all');
      expect(find.byType(ListTile), findsNWidgets(3));
      expect(api.called('listByStatus').map((c) => c.args['status']), ['active', 'cancelled', null]);
    });

    testWidgets('can be searched by name or reference', (tester) async {
      await openList(tester);
      final search = find.byKey(const ValueKey('reservation-search'));
      await tester.enterText(search, 'sara');
      await tester.pumpAndSettle();
      expect(find.text('Sara Verdi · MH-8'), findsOneWidget);
      expect(find.text('Marco Bianchi · MH-7'), findsNothing);

      await tester.enterText(search, 'mh-7');
      await tester.pumpAndSettle();
      expect(find.text('Marco Bianchi · MH-7'), findsOneWidget);
      expect(find.text('Sara Verdi · MH-8'), findsNothing);

      await tester.enterText(search, 'nobody');
      await tester.pumpAndSettle();
      expect(find.text('No reservations match your search.'), findsOneWidget);

      await tap(tester, find.byTooltip('Clear search'));
      expect(find.byType(ListTile), findsNWidgets(2));
    });

    testWidgets('an empty day says what is missing for each filter', (tester) async {
      api.staffBookings = [];
      await openList(tester);
      expect(find.text('No active reservations on this day.'), findsOneWidget);
      await filterBy(tester, 'cancelled');
      expect(find.text('No cancelled reservations on this day.'), findsOneWidget);
      await filterBy(tester, 'all');
      expect(find.text('No reservations on this day.'), findsOneWidget);
    });

    testWidgets('another day can be opened, and then today again', (tester) async {
      await openList(tester);
      expect(find.byKey(const ValueKey('reservations-today')), findsNothing);
      await tap(tester, find.text(formatLongDate(now)));
      await tap(tester, find.byTooltip('Previous month'));
      await tap(tester, find.text('15'));
      await tap(tester, find.text('OK'));
      await tap(tester, find.byKey(const ValueKey('reservations-today')));
      expect(api.called('listByStatus').map((c) => c.args['date']), [
        formatYmd(now),
        formatYmd(DateTime(now.year, now.month - 1, 15)),
        formatYmd(now),
      ]);
    });
  });

  testWidgets('the warden reaches the reservations from every staff page', (tester) async {
    api.user = {'uID': 5, 'name': 'Walter Warden', 'email': 'warden@hut.it', 'role': 'warden'};
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: AppNavigation.navigatorKey,
      home: ActiveHikesPage(authRepository: FakeAuthRepository(), api: api, isWarden: true),
    ));
    await tester.pumpAndSettle();

    Future<void> expectCanCancel() async {
      await tap(tester, find.text('Dining'));
      await tap(tester, find.text('Reservations'));
      expect(find.byTooltip('Cancel reservation'), findsNWidgets(2));
    }

    await expectCanCancel();
    await tap(tester, find.text('Account'));
    expect(find.text('WARDEN ACCOUNT'), findsOneWidget);
    await expectCanCancel();
    await tap(tester, find.text('Active Hikes'));
    expect(find.text('ACTIVE HIKES'), findsOneWidget);
    await expectCanCancel();
    await tap(tester, find.byTooltip('Occupancy'));
    await tap(tester, find.text('Account'));
    expect(find.text('WARDEN ACCOUNT'), findsOneWidget);
    await expectCanCancel();
    await tap(tester, find.byTooltip('Occupancy'));
    await tap(tester, find.text('Active Hikes'));
    await expectCanCancel();
  });
}
