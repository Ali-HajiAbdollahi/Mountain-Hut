// MH-13 Change a reservation — E2E (real app + real backend)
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
  late Hiker sara;

  setUpAll(checkBackend);

  setUp(() async {
    day = await freshDay();
    slotId = await createSlot(day, '12:00', '13:00', tablesOf([4, 6]));
    marco = await newHiker('Marco Change');
    sara = await newHiker('Sara Change');
  });

  Future<int> bookAtTable(Hiker hiker, int people, int table,
      {List<Map<String, dynamic>> requirements = const []}) async {
    final id = ((await bookAs(hiker, slotId, people, requirements: requirements))['bID'] as num).toInt();
    await asUser(
      staffEmail,
      (api) => api.updateStaffBooking(id, tables: [{'table_no': table, 'seats': people}]),
    );
    return id;
  }

  Future<Map<int, int>> freeSeats() async {
    final slot = await MountainHutApi().getSlot(slotId);
    return {
      for (final table in (slot['tables'] as List).cast<Map<String, dynamic>>())
        (table['table_no'] as num).toInt(): (table['free_seats'] as num).toInt(),
    };
  }

  Future<void> openReservations(WidgetTester tester) async {
    await launchApp(tester);
    await signInFromNavigation(tester, staffEmail);
    await tap(tester, find.text('Dining'));
    await tap(tester, find.text('Reservations'));
    await tap(tester, find.byIcon(Icons.calendar_today_outlined));
    await typeInDatePicker(tester, day);
    await waitUntilGone(tester, find.byType(CircularProgressIndicator));
  }

  Finder reservationOf(Hiker hiker) =>
      find.ancestor(of: find.textContaining('${hiker.name} · '), matching: find.byType(ListTile));

  Future<void> edit(WidgetTester tester, Hiker hiker) async {
    await tap(tester, find.descendant(of: reservationOf(hiker), matching: find.byTooltip('Edit reservation')));
    await waitFor(tester, find.text('Edit reservation · ${hiker.name}'));
  }

  Future<void> save(WidgetTester tester) async {
    await tap(tester, find.text('Save changes'));
    await waitFor(tester, find.textContaining('Reservation updated'));
    await waitUntilGone(tester, find.byType(CircularProgressIndicator));
  }

  testWidgets('MH-13: the employee finds the reservations of the chosen day', (tester) async {
    await bookAtTable(marco, 3, 1);
    await bookAtTable(sara, 5, 2);

    await openReservations(tester);

    await waitFor(tester, reservationOf(marco));
    expect(find.text('12:00 – 13:00 · 3 people · Tables: 1'), findsOneWidget);
    expect(find.text('12:00 – 13:00 · 5 people · Tables: 2'), findsOneWidget);
  });

  testWidgets('MH-13: after a cancellation the employee moves a party to the table that became free', (tester) async {
    await bookAtTable(marco, 4, 2);
    final cancelled = await bookAtTable(sara, 4, 1);
    await asUser(sara.email, (api) => api.cancelBooking(cancelled));

    await openReservations(tester);
    expect(reservationOf(sara), findsNothing);
    await edit(tester, marco);
    for (var i = 0; i < 4; i++) {
      await tap(tester, find.byTooltip('Remove a person from table 2'));
      await tap(tester, find.byTooltip('Add a person to table 1'));
    }
    await save(tester);

    expect(find.text('12:00 – 13:00 · 4 people · Tables: 1'), findsOneWidget);
    expect(await freeSeats(), {1: 0, 2: 6});
  });

  testWidgets('MH-13: the employee adds people to a party and the hiker sees the new size', (tester) async {
    await bookAtTable(marco, 2, 1);

    await openReservations(tester);
    await edit(tester, marco);
    await tap(tester, find.byTooltip('Increase party size'));
    await tap(tester, find.byTooltip('Increase party size'));
    await save(tester);
    expect(find.textContaining('4 people'), findsOneWidget);

    await launchApp(tester);
    await signInFromNavigation(tester, marco.email);
    await tap(tester, find.text('My Bookings'));
    await waitFor(tester, find.textContaining('REF  #MH-'));
    expect(find.textContaining('4 Guests'), findsOneWidget);
    expect((await freeSeats()).values.reduce((a, b) => a + b), 6);
  });

  testWidgets('MH-13: a party cannot grow beyond the seats left in the slot', (tester) async {
    await bookAtTable(marco, 3, 1);
    await bookAtTable(sara, 6, 2);

    await openReservations(tester);
    await edit(tester, marco);
    await tap(tester, find.byTooltip('Increase party size'));

    final button = find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'Increase party size');
    expect(tester.widget<IconButton>(button).onPressed, isNull);
    await save(tester);
    expect(await freeSeats(), {1: 0, 2: 0});
  });

  testWidgets('MH-13: the employee changes and adds dietary restrictions and allergies', (tester) async {
    await bookAtTable(marco, 3, 1, requirements: [
      {'n_people': 1, 'description': 'Vegan', 'allergy': false},
    ]);

    await openReservations(tester);
    await edit(tester, marco);
    await type(tester, find.widgetWithText(TextFormField, 'Vegan'), 'Vegetarian');
    await tap(tester, find.text('Add Dietary Restriction'));
    await type(tester, find.byType(TextFormField).last, 'Peanuts');
    await tap(tester, find.byType(Switch).last);
    await save(tester);

    final booking = (await bookingsOf(marco)).single;
    final saved = [
      for (final r in (booking['requirements'] as List).cast<Map<String, dynamic>>())
        (r['description'], r['n_people'], r['allergy'] == true || r['allergy'] == 1),
    ];
    expect(saved, unorderedEquals([('Vegetarian', 1, false), ('Peanuts', null, true)]));
    expect(booking['n_people'], 3);
  });

  testWidgets('MH-13: closing the editor without saving leaves the reservation unchanged', (tester) async {
    await bookAtTable(marco, 2, 1);

    await openReservations(tester);
    await edit(tester, marco);
    await tap(tester, find.byTooltip('Increase party size'));
    await tap(tester, find.text('Cancel'));
    await waitUntilGone(tester, find.text('Edit reservation · ${marco.name}'));

    expect((await bookingsOf(marco)).single['n_people'], 2);
  });

  testWidgets('MH-13: a hiker cannot use the staff function to change a reservation', (tester) async {
    final id = await bookAtTable(marco, 2, 1);
    await expectLater(
      asUser(marco.email, (api) => api.updateStaffBooking(id, people: 3)),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
    );
    expect((await bookingsOf(marco)).single['n_people'], 2);
  });
}
