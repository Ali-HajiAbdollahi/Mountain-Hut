// MH-12 Monitor occupancy — E2E (real app + real backend)
// As an employee I can see the booked and remaining capacity of every time slot,
// so that I can monitor demand and prepare accordingly.
//
// The slots and the bookings are created through the API on a day without slots, then the
// employee opens the occupancy dashboard from Dining and chooses that day.
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/presentation/widgets/occupancy_slot_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers/e2e.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late DateTime day;
  late DateTime emptyDay;
  late Hiker marco;
  late Hiker sara;
  late int saraLunchBooking;

  setUpAll(() async {
    await checkBackend();
    day = await freshDay();
    marco = await newHiker('Marco Occupancy');
    sara = await newHiker('Sara Occupancy');

    await createSlot(day, '07:00', '07:30', tablesOf([4]));
    final lunch = await createSlot(day, '12:00', '13:00', tablesOf([4, 6]));
    final dinner = await createSlot(day, '19:00', '20:30', tablesOf([4, 4]));

    await bookAs(marco, lunch, 3);
    saraLunchBooking = ((await bookAs(sara, lunch, 4))['bID'] as num).toInt();
    await bookAs(marco, dinner, 4);
    await bookAs(sara, dinner, 4);
    emptyDay = await freshDay();
  });

  Future<void> openDashboard(WidgetTester tester, DateTime date) async {
    await launchApp(tester);
    await signInFromNavigation(tester, staffEmail);
    await tap(tester, find.text('Dining'));
    await tap(tester, find.byTooltip('Occupancy'));
    await waitFor(tester, find.text('OCCUPANCY'));
    await tap(tester, find.text('Change'));
    await typeInDatePicker(tester, date);
    await waitUntilGone(tester, find.byType(CircularProgressIndicator));
  }

  Finder cardOf(String time) => find.ancestor(of: find.text(time), matching: find.byType(OccupancySlotCard));

  bool cardShows(String time, String text) =>
      find.descendant(of: cardOf(time), matching: find.text(text)).evaluate().isNotEmpty;

  /// The number shown under [label] ("BOOKED", "FREE", "TOTAL") in the card of the slot at [time].
  String stat(WidgetTester tester, String time, String label) {
    final box = find.ancestor(
      of: find.descendant(of: cardOf(time), matching: find.text(label)),
      matching: find.byType(Column),
    ).first;
    return find
        .descendant(of: box, matching: find.byType(Text))
        .evaluate()
        .map((e) => (e.widget as Text).data)
        .firstWhere((text) => text != label)!;
  }

  testWidgets('MH-12: the employee opens the occupancy dashboard from Dining and sees every slot of the day',
      (tester) async {
    await openDashboard(tester, day);

    expect(find.byType(OccupancySlotCard), findsNWidgets(3));
    final times = ['07:00 – 07:30', '12:00 – 13:00', '19:00 – 20:30'];
    final tops = [for (final t in times) tester.getTopLeft(cardOf(t)).dy];
    expect(tops, orderedEquals([...tops]..sort()), reason: 'slots ordered by start time');
    expect(find.text('15 / 22 seats booked across 3 slots'), findsOneWidget);
  });

  testWidgets('MH-12: each slot shows the seats booked, the seats still free and how full it is', (tester) async {
    await openDashboard(tester, day);

    expect(stat(tester, '12:00 – 13:00', 'BOOKED'), '7');
    expect(stat(tester, '12:00 – 13:00', 'FREE'), '3');
    expect(stat(tester, '12:00 – 13:00', 'TOTAL'), '10');
    expect(cardShows('12:00 – 13:00', '70% occupied'), isTrue);
    expect(cardShows('12:00 – 13:00', 'AVAILABLE'), isTrue);

    expect(stat(tester, '19:00 – 20:30', 'FREE'), '0');
    expect(cardShows('19:00 – 20:30', '100% occupied'), isTrue);
    expect(cardShows('19:00 – 20:30', 'FULL'), isTrue);

    expect(stat(tester, '07:00 – 07:30', 'BOOKED'), '0');
    expect(stat(tester, '07:00 – 07:30', 'TOTAL'), '4');
    expect(cardShows('07:00 – 07:30', '0% occupied'), isTrue);
  });

  testWidgets('MH-12: the dashboard shows the same figures as the server', (tester) async {
    await openDashboard(tester, day);
    final server = await asUser(staffEmail, (api) => api.occupancy(ymd(day)));
    final lunch = (server['slots'] as List).cast<Map<String, dynamic>>()
        .firstWhere((s) => (s['start_time'] as String).endsWith('12:00'));
    expect(stat(tester, '12:00 – 13:00', 'BOOKED'), '${lunch['booked_seats']}');
    expect(stat(tester, '12:00 – 13:00', 'FREE'), '${lunch['remaining_seats']}');
    expect(stat(tester, '12:00 – 13:00', 'TOTAL'), '${lunch['total_capacity']}');
  });

  testWidgets('MH-12: after a cancellation the dashboard shows the seats released', (tester) async {
    await openDashboard(tester, day);
    expect(stat(tester, '12:00 – 13:00', 'BOOKED'), '7');

    await asUser(sara.email, (api) => api.cancelBooking(saraLunchBooking));
    await openDashboard(tester, day);

    expect(stat(tester, '12:00 – 13:00', 'BOOKED'), '3');
    expect(stat(tester, '12:00 – 13:00', 'FREE'), '7');
    expect(cardShows('12:00 – 13:00', '30% occupied'), isTrue);
  });

  testWidgets('MH-12: a day without slots says so', (tester) async {
    await openDashboard(tester, emptyDay);
    expect(find.text('No slots configured for this day.'), findsOneWidget);
    expect(find.byType(OccupancySlotCard), findsNothing);
  });

  testWidgets('MH-12: the occupancy is reserved to the employees', (tester) async {
    await expectLater(
      asUser(marco.email, (api) => api.occupancy(ymd(day))),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
    );
  });
}
