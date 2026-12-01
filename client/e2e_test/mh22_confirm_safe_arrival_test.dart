// MH-22 Confirm safe arrival — E2E (real app + real backend)
// As a hiker I can mark my hike as safely completed, so that the hut knows no follow-up
// action is required. A hike can also be completed before it starts: it is then cancelled.
//
// The server refuses departures in the past, so the hike used for the arrival and the hike
// that is cancelled both start at T0, a few minutes after the start of the file: the
// cancellation happens before T0, the arrival after it. The kept hike starts tomorrow.
// Each test looks for its own hikes by a unique destination.
import 'dart:math';

import 'package:client/features/hike_registration/presentation/widgets/my_hike_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers/e2e.dart';

final _tag = Random().nextInt(1 << 20).toRadixString(36);
final _keptHike = 'Keep Col $_tag';
final _cancelledHike = 'Cancel Lake $_tag';
final _arrivalHike = 'Arrival Peak $_tag';

String _at(DateTime t) => '${ymd(t)} ${two(t.hour)}:${two(t.minute)}';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late DateTime t0;
  late Hiker marco;

  Future<void> register(String destination, DateTime departure, Duration length) =>
      asUser(marco.email, (api) => api.registerHike({
            'destination': destination,
            'route': 'via the east ridge',
            'departure_time': _at(departure),
            'expected_return': _at(departure.add(length)),
          }));

  setUpAll(() async {
    await checkBackend();
    final now = DateTime.now();
    t0 = DateTime(now.year, now.month, now.day, now.hour, now.minute + 3);
    final tomorrow = t0.add(const Duration(days: 1));
    marco = await newHiker('Marco $_tag');
    await register(_keptHike, tomorrow, const Duration(hours: 4));
    await register(_cancelledHike, t0, const Duration(hours: 5));
    await register(_arrivalHike, t0, const Duration(hours: 6));
  });

  /// Keeps the app running until [moment] (plus a few seconds of margin) has passed.
  Future<void> waitUntil(WidgetTester tester, DateTime moment) async {
    final end = moment.add(const Duration(seconds: 3));
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(seconds: 1));
      await tester.pump();
    }
  }

  Future<void> openMyHikes(WidgetTester tester) async {
    await launchApp(tester);
    await signInFromNavigation(tester, marco.email);
    await tap(tester, find.text('Hikes'));
    await waitFor(tester, find.text(_keptHike));
  }

  Finder cardOf(String destination) =>
      find.ancestor(of: find.text(destination), matching: find.byType(MyHikeCard));

  Finder inCard(String destination, String text) =>
      find.descendant(of: cardOf(destination), matching: find.text(text));

  Finder inDialog(String text) => find.descendant(of: find.byType(Dialog), matching: find.text(text));

  Future<List<String>> myOpenHikes() async =>
      (await asUser(marco.email, (api) => api.myOpenHikes())).map((h) => h['destination'] as String).toList();

  Future<List<String>> activeHikes() async =>
      (await asUser(staffEmail, (api) => api.listActiveHikes())).map((h) => h['destination'] as String).toList();

  testWidgets('MH-22: a hike that has not started is shown as upcoming, with Cancel Hike', (tester) async {
    await openMyHikes(tester);
    expect(inCard(_keptHike, 'Upcoming'), findsOneWidget);
    expect(inCard(_keptHike, 'Cancel Hike'), findsOneWidget);
    expect(inCard(_keptHike, 'Confirm Safe Arrival'), findsNothing);
  });

  testWidgets('MH-22: the hiker can change their mind: "Keep Hike" leaves the hike open', (tester) async {
    await openMyHikes(tester);
    await tap(tester, inCard(_keptHike, 'Cancel Hike'));
    await waitFor(tester, find.text('Cancel this hike?'));
    await tap(tester, inDialog('Keep Hike'));

    expect(find.byType(Dialog), findsNothing);
    expect(cardOf(_keptHike), findsOneWidget);
    expect(await myOpenHikes(), contains(_keptHike));
  });

  testWidgets('MH-22: the hiker cancels a hike before it starts', (tester) async {
    await openMyHikes(tester);
    expect(DateTime.now().isBefore(t0), isTrue, reason: 'the hike must be cancelled before its departure');
    await tap(tester, inCard(_cancelledHike, 'Cancel Hike'));
    await waitFor(tester, find.text('Cancel this hike?'));
    await tap(tester, inDialog('Cancel Hike'));

    await waitFor(tester, find.text('Your hike has been cancelled.'));
    await waitUntilGone(tester, cardOf(_cancelledHike));
    expect(cardOf(_keptHike), findsOneWidget);

    final open = await myOpenHikes();
    expect(open, isNot(contains(_cancelledHike)));
    expect(open, contains(_keptHike));
  });

  testWidgets('MH-22: after departure the hiker confirms the safe arrival and the staff stop monitoring the hike',
      (tester) async {
    await waitUntil(tester, t0);
    expect(await activeHikes(), contains(_arrivalHike), reason: 'the hike has started: the staff monitor it');

    await openMyHikes(tester);
    await waitFor(tester, cardOf(_arrivalHike));
    expect(inCard(_arrivalHike, 'In Progress'), findsOneWidget);
    expect(inCard(_arrivalHike, 'Cancel Hike'), findsNothing);

    await tap(tester, inCard(_arrivalHike, 'Confirm Safe Arrival'));
    await waitFor(tester, find.text('Confirm safe arrival?'));
    await tap(tester, inDialog('Confirm'));

    await waitFor(tester, find.text('Your safe arrival has been confirmed.'));
    await waitUntilGone(tester, cardOf(_arrivalHike));
    expect(await myOpenHikes(), isNot(contains(_arrivalHike)));
    expect(await activeHikes(), isNot(contains(_arrivalHike)));
  });

  testWidgets('MH-22: a cancelled hike does not become active when its departure time passes', (tester) async {
    await waitUntil(tester, t0);
    expect(await activeHikes(), isNot(contains(_cancelledHike)));
  });
}
