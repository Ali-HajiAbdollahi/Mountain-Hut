// MH-25 Access emergency details — E2E (real app + real backend)
import 'dart:convert';
import 'dart:math';

import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'helpers/e2e.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Hiker marco;
  late int hikeId;

  Future<int> overdueHike(Hiker hiker, Map<String, dynamic> details) async {
    final res = await http.post(
      Uri.parse('http://localhost:3002/overdue-hikes'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': hiker.email, 'destination': 'Monte Rosa', 'minutesLate': 30, ...details}),
    );
    expect(res.statusCode, 201, reason: 'E2E helper: start the backend with  npm run start:e2e');
    return (jsonDecode(res.body)['hID'] as num).toInt();
  }

  setUpAll(checkBackend);

  setUp(() async {
    marco = await newHiker('Marco ${Random().nextInt(1 << 20)}');
    hikeId = await overdueHike(marco, {
      'waypoints': ['Blue lake', 'Old bridge'],
      'partySize': 3,
      'participants': [
        {'name': 'Sara Party', 'phone': '+39 333 1111111'},
        {'name': 'Luca Party'},
      ],
    });
  });

  Future<void> closePopUpIfShown(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await tester.pump();
    }
    final close = find.descendant(of: find.byType(AlertDialog), matching: find.text('Close'));
    if (close.evaluate().isNotEmpty) await tap(tester, close);
  }

  Future<void> openActiveHikes(WidgetTester tester, String email) async {
    OverdueAlerts.instance.reset();
    await launchApp(tester);
    await signInFromNavigation(tester, email);
    await waitFor(tester, find.text('Active Hikes'));
    await closePopUpIfShown(tester);
    await tap(tester, find.text('Active Hikes'));
    await waitFor(tester, find.byKey(ValueKey('active-hike-card-$hikeId')));
    await closePopUpIfShown(tester);
  }

  Finder emergencyButton(int id) => find.byKey(ValueKey('view-emergency-details-$id'));

  Finder inSection(String name, String text) => find.descendant(
        of: find.byKey(ValueKey('emergency-$name-section')),
        matching: find.text(text),
      );

  Future<void> openDetails(WidgetTester tester) async {
    await openActiveHikes(tester, wardenEmail);
    await tap(tester, emergencyButton(hikeId));
    await waitFor(tester, find.text('EMERGENCY DETAILS'));
  }

  testWidgets('MH-25: the warden reads the route, the party and the contacts of an overdue hiker', (tester) async {
    await openDetails(tester);
    await waitFor(tester, inSection('contact', marco.name));

    expect(inSection('contact', marco.email), findsOneWidget);
    expect(inSection('contact', '+39 333 0000000'), findsOneWidget);
    for (final text in ['Monte Rosa', 'via the old trail', '1. Blue lake', '2. Old bridge']) {
      expect(inSection('route', text), findsOneWidget);
    }
    for (final text in ['3', '1. Sara Party', '+39 333 1111111', '2. Luca Party', 'Phone not provided']) {
      expect(inSection('party', text), findsOneWidget);
    }
  });

  testWidgets('MH-25: the emergency contact given at registration reaches the warden', (tester) async {
    final hiker = (email: uniqueEmail(), name: 'Luca ${Random().nextInt(1 << 20)}');
    await launchApp(tester);
    await tap(tester, find.text('Log In'));
    await tap(tester, find.text('Register as New Hiker'));
    await type(tester, fieldWithHint('Elena Rostova'), hiker.name);
    await type(tester, fieldWithHint('elena.rostova@alps.org'), hiker.email);
    await type(tester, fieldWithHint('+43 664 1234567'), '+39 333 2222222');
    await type(tester, fieldWithHint('e.g. Registered mountain guide'), 'Allergic to penicillin');
    await type(tester, fieldWithHint('Anna Rostova'), 'Giulia Contact');
    await type(tester, fieldWithHint('+43 664 7654321'), '+39 333 9990000');
    await type(tester, fieldWithHint('••••••••••••'), password);
    await tap(tester, find.text('Create Account'));
    await waitFor(tester, find.text('My Bookings'));

    hikeId = await overdueHike(hiker, {});
    await openDetails(tester);

    await waitFor(tester, inSection('contact', hiker.name));
    expect(inSection('contact', 'Allergic to penicillin'), findsOneWidget);
    expect(inSection('person', 'Giulia Contact'), findsOneWidget);
    expect(inSection('person', '+39 333 9990000'), findsOneWidget);
  });

  testWidgets('MH-25: the warden sees which information the hiker did not give', (tester) async {
    hikeId = await overdueHike(marco, {'destination': 'Lost Col'});
    await openDetails(tester);

    await waitFor(tester, inSection('route', 'Lost Col'));
    expect(inSection('person', 'No emergency contact provided'), findsOneWidget);
    expect(inSection('route', 'No waypoints recorded'), findsOneWidget);
    expect(inSection('party', 'Not specified'), findsOneWidget);
    expect(inSection('party', 'No additional participants listed'), findsOneWidget);
  });

  testWidgets('MH-25: once the hiker confirms the return, the hike is no longer an emergency', (tester) async {
    await asUser(marco.email, (api) => api.confirmSafeArrival(hikeId));

    await expectLater(
      asUser(wardenEmail, (api) => api.hikeEmergencyDetails(hikeId)),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)),
    );
    final active = await asUser(wardenEmail, (api) => api.listActiveHikes());
    expect(active.map((hike) => hike['hID']), isNot(contains(hikeId)));
  });

  testWidgets('MH-25: an employee sees the overdue hike but not its emergency details', (tester) async {
    await openActiveHikes(tester, staffEmail);
    expect(find.byKey(ValueKey('overdue-badge-$hikeId')), findsOneWidget);
    expect(find.text('View emergency details'), findsNothing);

    await expectLater(
      asUser(staffEmail, (api) => api.hikeEmergencyDetails(hikeId)),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
    );
  });

  testWidgets('MH-25: a hiker cannot read the emergency details', (tester) async {
    await expectLater(
      asUser(marco.email, (api) => api.hikeEmergencyDetails(hikeId)),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
    );
  });
}
