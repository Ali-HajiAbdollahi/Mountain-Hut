// MH-24 Identify overdue hikers — E2E (real app + real backend)
// As an employee I am alerted when a hiker has not checked in by the expected time, so that I
// can assess the situation and initiate the appropriate safety procedure.
//
// The API refuses departures in the past, so the overdue hikes are written directly in the E2E
// database by the test-only helper of `npm run start:e2e` (localhost:3002). In the E2E backend
// the alerts are created within a second of the hike becoming 2, 3, 4… hours late.
import 'dart:convert';
import 'dart:math';

import 'package:client/core/navigation/app_bottom_navigation.dart';
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_controller.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_badge.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_hikers_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'helpers/e2e.dart';

final _tag = Random().nextInt(1 << 20).toRadixString(36);
final _twoHoursLate = 'Late Pass $_tag';
final _fourHoursLate = 'Lost Col $_tag';

/// Writes in the E2E database a hike of [hiker] whose expected return was [minutesLate] ago.
Future<int> _overdueHike(Hiker hiker, String destination, int minutesLate) async {
  final res = await http.post(
    Uri.parse('http://localhost:3002/overdue-hikes'),
    headers: {'content-type': 'application/json'},
    body: jsonEncode({'email': hiker.email, 'destination': destination, 'minutesLate': minutesLate}),
  );
  if (res.statusCode != 201) {
    fail('E2E helper not reachable (${res.statusCode}): start the backend with  npm run start:e2e');
  }
  return (jsonDecode(res.body)['hID'] as num).toInt();
}

Future<List<Map<String, dynamic>>> _alertsOf(String destination) async =>
    (await asUser(staffEmail, (api) => api.hikeAlerts())).where((a) => a['destination'] == destination).toList();

/// Waits until the server has created [count] alerts for the hike to [destination].
Future<void> _waitForAlerts(String destination, int count) async {
  final end = DateTime.now().add(const Duration(seconds: 20));
  while ((await _alertsOf(destination)).length < count) {
    if (DateTime.now().isAfter(end)) fail('No overdue alert was created for $destination');
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Hiker marco;
  late Hiker sara;
  late int twoHoursLateHike;

  setUpAll(() async {
    await checkBackend();
    marco = await newHiker('Marco $_tag');
    sara = await newHiker('Sara $_tag');
    twoHoursLateHike = await _overdueHike(marco, _twoHoursLate, 125);
    await _overdueHike(sara, _fourHoursLate, 245);
    await _waitForAlerts(_twoHoursLate, 1);
    await _waitForAlerts(_fourHoursLate, 3);
  });

  Finder inDialog(Finder finder) => find.descendant(of: find.byType(AlertDialog), matching: finder);
  Finder inList(Finder finder) => find.descendant(of: find.byType(OverdueHikersList), matching: finder);

  /// Keeps the app running for [seconds] real seconds (the app talks to a real server).
  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds * 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pump();
    }
  }

  /// Signs in as the seeded employee and opens Dining, where the alerts are checked.
  Future<void> openDining(WidgetTester tester) async {
    OverdueAlerts.instance.reset();
    await launchApp(tester);
    await signInFromNavigation(tester, staffEmail);
    await tap(tester, find.text('Dining'));
  }

  Future<void> closePopUpIfShown(WidgetTester tester) async {
    await wait(tester, 2);
    if (find.byType(AlertDialog).evaluate().isNotEmpty) await tap(tester, inDialog(find.text('Close')));
  }

  /// The "Acknowledge & Dismiss" button just below the name of [hiker] in the pop-up.
  Finder acknowledgeButtonOf(WidgetTester tester, String hiker) {
    final nameY = tester.getCenter(inDialog(find.text(hiker))).dy;
    final buttons = inDialog(find.widgetWithText(ElevatedButton, 'Acknowledge & Dismiss'));
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < buttons.evaluate().length; i++) {
      final distance = tester.getCenter(buttons.at(i)).dy - nameY;
      if (distance > 0 && distance < bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    return buttons.at(best);
  }

  testWidgets('MH-24: a pop-up alerts the employee when a hiker is more than 2 hours late', (tester) async {
    await openDining(tester);
    await waitFor(tester, find.text('OVERDUE HIKER ALERT'));

    expect(inDialog(find.text('Marco $_tag')), findsOneWidget);
    expect(inDialog(find.text(_twoHoursLate)), findsOneWidget);
    expect(inDialog(find.text('More than 2h overdue')), findsWidgets);
  });

  testWidgets('MH-24: after closing the pop-up, the badge and the Overdue Hikers list keep the hiker visible',
      (tester) async {
    await openDining(tester);
    await waitFor(tester, find.text('OVERDUE HIKER ALERT'));
    await tap(tester, inDialog(find.text('Close')));

    final badge = tester.widget<OverdueBadge>(
        find.descendant(of: find.byType(AppBottomNavigation), matching: find.byType(OverdueBadge)));
    expect(badge.count, greaterThanOrEqualTo(2));

    await tap(tester, find.text('Active Hikes'));
    await waitFor(tester, inList(find.text('Marco $_tag')));
    expect(inList(find.textContaining(_twoHoursLate)), findsOneWidget);
    expect(inList(find.text('More than 2h overdue')), findsWidgets);
    expect(find.byType(AlertDialog), findsNothing, reason: 'each alert opens the pop-up only once');
  });

  testWidgets('MH-24: a hiker 4 hours late appears once, with the highest delay', (tester) async {
    await openDining(tester);
    await waitFor(tester, find.text('OVERDUE HIKER ALERT'));

    expect(inDialog(find.text('Sara $_tag')), findsOneWidget);
    expect(inDialog(find.text('More than 4h overdue')), findsOneWidget);
    expect(inDialog(find.text(_fourHoursLate)), findsOneWidget);
  });

  testWidgets('MH-24: acknowledging the alert removes the hiker from the pop-up and from the server alerts',
      (tester) async {
    await openDining(tester);
    await waitFor(tester, find.text('OVERDUE HIKER ALERT'));
    await tap(tester, acknowledgeButtonOf(tester, 'Sara $_tag'));
    await waitUntilGone(tester, inDialog(find.text('Sara $_tag')));
    await closePopUpIfShown(tester);

    await tap(tester, find.text('Active Hikes'));
    await waitFor(tester, find.byType(OverdueHikersList));
    expect(inList(find.text('Sara $_tag')), findsNothing);
    expect(await _alertsOf(_fourHoursLate), isEmpty);
  });

  testWidgets('MH-24: once the hiker confirms the return, the alert disappears', (tester) async {
    await asUser(marco.email, (api) => api.confirmSafeArrival(twoHoursLateHike));
    expect(await _alertsOf(_twoHoursLate), isEmpty);

    await openDining(tester);
    await closePopUpIfShown(tester);
    await tap(tester, find.text('Active Hikes'));
    await waitFor(tester, find.byType(OverdueHikersList));
    expect(inList(find.text('Marco $_tag')), findsNothing);
  });

  testWidgets('MH-24: the alerts are reserved to the employees', (tester) async {
    await expectLater(
      asUser(sara.email, (api) => api.hikeAlerts()),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
    );
  });
}
