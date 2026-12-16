// MH-13 Change a reservation — integration tests (Reservations tab of the staff portal, fake API)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/domain/entities/service_slot.dart';
import 'package:client/features/staff_portal/presentation/widgets/staff_portal_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  late FakeApi api;
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 12);

  setUp(() {
    api = FakeApi()
      ..staffBookings = [
        bookingJson(
          bID: 7,
          start: tomorrow,
          requirements: [{'rID': 1, 'n_people': 1, 'description': 'Vegan', 'allergy': false}],
        ),
      ]
      ..slotDetails = {
        'tables': [
          {'table_no': 1, 'seats': 4, 'free_seats': 4},
          {'table_no': 2, 'seats': 6, 'free_seats': 2},
        ],
      };
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openList(WidgetTester tester) async {
    await pumpPage(tester, Scaffold(body: StaffPortalBody(api: api)));
    await tap(tester, find.text('Reservations'));
  }

  Future<void> openSheet(WidgetTester tester) async {
    await openList(tester);
    await tap(tester, find.byTooltip('Edit reservation'));
  }

  Future<void> save(WidgetTester tester) => tap(tester, find.text('Save changes'));

  Map<String, Object?> sent() => api.called('updateStaffBooking').single.args;

  group('Reservations of the day', () {
    testWidgets('are loaded when the tab is opened, starting from today', (tester) async {
      await pumpPage(tester, Scaffold(body: StaffPortalBody(api: api)));
      expect(api.called('listStaffBookings'), isEmpty);

      await tap(tester, find.text('Reservations'));
      expect(api.called('listStaffBookings').single.args, {'date': formatYmd(now)});
      expect(find.text('Marco Bianchi · MH-7'), findsOneWidget);
      expect(find.text('12:00 – 13:00 · 4 people · Tables: 2'), findsOneWidget);
    });

    testWidgets('another day can be chosen', (tester) async {
      await openList(tester);
      await tap(tester, find.text(formatLongDate(now)));
      await tap(tester, find.byTooltip('Next month'));
      await tap(tester, find.text('15'));
      await tap(tester, find.text('OK'));
      expect(api.called('listStaffBookings').last.args,
          {'date': formatYmd(DateTime(now.year, now.month + 1, 15))});
    });

    testWidgets('a meal that has started can no longer be changed', (tester) async {
      api.staffBookings = [bookingJson(start: now.subtract(const Duration(minutes: 5)), people: 1)];
      await openList(tester);
      expect(find.text('Already started'), findsOneWidget);
      expect(find.textContaining('1 person ·'), findsOneWidget);
      expect(find.byTooltip('Edit reservation'), findsNothing);
    });

    testWidgets('a day without reservations says so', (tester) async {
      api.staffBookings = [];
      await openList(tester);
      expect(find.text('No reservations on this day.'), findsOneWidget);
    });

    testWidgets('an error is shown and can be retried', (tester) async {
      api.staffBookingsError = const ApiException(403, 'FORBIDDEN', 'Employee required');
      await openList(tester);
      expect(find.text('Employee required'), findsOneWidget);

      api.staffBookingsError = Exception('offline');
      await tap(tester, find.text('Retry'));
      expect(find.text("We couldn't load the reservations. Please try again."), findsOneWidget);

      api.staffBookingsError = null;
      await tap(tester, find.text('Retry'));
      expect(find.text('Marco Bianchi · MH-7'), findsOneWidget);
    });
  });

  group('Editing a reservation', () {
    testWidgets('adds people to the party and reloads the list', (tester) async {
      await openSheet(tester);
      expect(api.called('getSlot').single.args, {'id': 3});
      await tap(tester, find.byTooltip('Increase party size'));
      expect(find.text('5 people'), findsOneWidget);
      expect(find.text('Was 4'), findsOneWidget);
      expect(find.textContaining('assigned automatically'), findsOneWidget);
      await save(tester);

      expect(sent(), {'id': 7, 'people': 5, 'requirements': null, 'tables': null});
      expect(find.text('Edit reservation · Marco Bianchi'), findsNothing);
      expect(find.text('Reservation updated. The hiker has been notified by email.'), findsOneWidget);
      expect(api.called('listStaffBookings'), hasLength(2));
    });

    testWidgets('moves people to another table, seating the whole party', (tester) async {
      await openSheet(tester);
      await tap(tester, find.byTooltip('Remove a person from table 2'));
      expect(find.text('3 of 4 people seated'), findsOneWidget);
      await save(tester);
      expect(find.text('Assign exactly 4 seats: 3 assigned now.'), findsOneWidget);
      expect(api.called('updateStaffBooking'), isEmpty);

      await tap(tester, find.byTooltip('Add a person to table 1'));
      expect(find.text('3 of 4 seats free'), findsOneWidget);
      await save(tester);
      expect(sent()['tables'], [{'table_no': 1, 'seats': 1}, {'table_no': 2, 'seats': 3}]);
    });

    testWidgets('the table changes can be undone', (tester) async {
      await openSheet(tester);
      await tap(tester, find.byTooltip('Remove a person from table 2'));
      await tap(tester, find.text('Undo table changes'));
      expect(find.text('Undo table changes'), findsNothing);
      await save(tester);
      expect(find.text('There are no changes to save.'), findsOneWidget);
    });

    testWidgets('changes and adds dietary restrictions and allergies', (tester) async {
      await openSheet(tester);
      await tester.enterText(find.widgetWithText(TextFormField, 'Vegan'), 'Vegetarian');
      await tap(tester, find.text('Add Dietary Restriction'));
      await tester.enterText(find.byType(TextFormField).last, 'Peanuts');
      await tap(tester, find.byType(Switch).last);
      await tap(tester, find.text('People not specified').last);
      await tap(tester, find.text('2 people').last);
      await save(tester);
      expect(sent()['requirements'], [
        {'n_people': 1, 'description': 'Vegetarian', 'allergy': false},
        {'n_people': 2, 'description': 'Peanuts', 'allergy': true},
      ]);
    });

    testWidgets('removes the dietary restrictions', (tester) async {
      await openSheet(tester);
      await tap(tester, find.byTooltip('Remove restriction'));
      expect(find.text('No dietary restrictions or allergies.'), findsOneWidget);
      await save(tester);
      expect(sent()['requirements'], isEmpty);
    });

    testWidgets('a restriction without a description is not sent', (tester) async {
      await openSheet(tester);
      await tap(tester, find.text('Add Dietary Restriction'));
      await save(tester);
      expect(find.text('Describe the restriction.'), findsOneWidget);
      expect(api.called('updateStaffBooking'), isEmpty);
    });

    testWidgets('a refusal of the server is shown and the sheet stays open', (tester) async {
      api.updateStaffBookingError = const ApiException(409, 'CONFLICT', 'Not enough free seats');
      await openSheet(tester);
      await tap(tester, find.byTooltip('Increase party size'));
      await save(tester);
      expect(find.text('Not enough free seats'), findsOneWidget);

      api.updateStaffBookingError = Exception('offline');
      await save(tester);
      expect(find.text("We couldn't update this reservation. Please try again."), findsOneWidget);
      expect(find.text('Edit reservation · Marco Bianchi'), findsOneWidget);
    });

    for (final (status, message) in [
      ('failed', 'Reservation updated, but the email to the hiker could not be sent.'),
      ('skipped', 'Reservation updated.'),
    ]) {
      testWidgets('says whether the hiker was notified: $status', (tester) async {
        api.updateNotification = {'status': status};
        await openSheet(tester);
        await tap(tester, find.byTooltip('Decrease party size'));
        await save(tester);
        expect(find.text(message), findsOneWidget);
      });
    }

    for (final (name, button) in [('Cancel', find.text('Cancel')), ('Close', find.byTooltip('Close'))]) {
      testWidgets('closing the sheet with "$name" saves nothing', (tester) async {
        await openSheet(tester);
        await tap(tester, find.byTooltip('Increase party size'));
        await tap(tester, button);
        expect(find.text('Edit reservation · Marco Bianchi'), findsNothing);
        expect(api.called('updateStaffBooking'), isEmpty);
      });
    }

    testWidgets('the sheet does not open if the tables cannot be loaded', (tester) async {
      api.slotDetailsError = const ApiException(404, 'NOT_FOUND', 'Slot not found');
      await openSheet(tester);
      expect(find.text('Slot not found'), findsOneWidget);

      api.slotDetailsError = Exception('offline');
      await tap(tester, find.byTooltip('Edit reservation'));
      expect(find.text("We couldn't load the reservations. Please try again."), findsOneWidget);
      expect(find.text('Save changes'), findsNothing);
    });
  });
}
