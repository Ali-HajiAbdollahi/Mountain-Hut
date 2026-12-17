// MH-14 Receive updates — E2E (real app + real backend)
import 'dart:convert';

import 'package:client/core/network/api_client.dart';
import 'package:client/core/network/api_endpoints.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'helpers/e2e.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const emailNotice = 'you will be notified at your registered email address';

  late DateTime day;
  late int slotId;
  late Hiker marco;

  setUpAll(checkBackend);

  setUp(() async {
    day = await freshDay();
    slotId = await createSlot(day, '12:00', '13:00', tablesOf([4, 6]));
    marco = await newHiker('Marco Updates');
  });

  Future<void> asStaff(String email, String method, String path, Map<String, dynamic> body) async {
    final client = createApiClient();
    String? cookie;
    Future<http.Response> send(String method, String path, [Map<String, dynamic>? body]) async {
      final request = http.Request(method, Uri.parse('${ApiEndpoints.baseUrl}$path'));
      if (!isBrowserClient && cookie != null) request.headers['Cookie'] = cookie!;
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await http.Response.fromStream(await client.send(request));
      cookie = response.headers['set-cookie']?.split(';').first ?? cookie;
      expect(response.statusCode, inInclusiveRange(200, 299), reason: '$method $path: ${response.body}');
      return response;
    }

    await send('POST', ApiEndpoints.sessions, {'email': email, 'password': password});
    try {
      await send(method, path, body);
    } finally {
      await send('DELETE', ApiEndpoints.currentSession);
    }
  }

  Future<void> hutChanges(int id, Map<String, dynamic> changes) =>
      asStaff(staffEmail, 'PATCH', '/staff/bookings/$id', changes);

  Future<void> hutCancels(int id, String reason) =>
      asStaff(wardenEmail, 'POST', '/staff/bookings/$id/cancel', {'reason': reason});

  Future<int> book(Hiker hiker, int people) async =>
      ((await bookAs(hiker, slotId, people))['bID'] as num).toInt();

  Future<void> openMyBookings(WidgetTester tester, Hiker hiker) async {
    await launchApp(tester);
    await signInFromNavigation(tester, hiker.email);
    await tap(tester, find.text('My Bookings'));
    await waitFor(tester, find.textContaining('REF  #MH-'));
  }

  Future<void> bookThroughTheApp(WidgetTester tester) async {
    await launchApp(tester);
    await signInFromNavigation(tester, marco.email);
    await waitFor(tester, find.text('My Bookings'));
    await chooseSearchDate(tester, day);
    await setGuests(tester, 4);
    await checkAvailability(tester);
    await tap(tester, find.text('Proceed to Reservation'));
    await tap(tester, find.text('CONFIRM RESERVATION'));
    await waitFor(tester, find.text('Your table is reserved!'));
  }

  testWidgets('MH-14: after booking, the hiker is told that changes made by the hut are sent by email',
      (tester) async {
    await bookThroughTheApp(tester);
    expect(find.textContaining(emailNotice), findsOneWidget);

    await tap(tester, find.text('View in My Bookings'));
    await waitFor(tester, find.text('● Confirmed'));
    expect(find.textContaining(emailNotice), findsOneWidget);
    expect(find.textContaining('Last updated'), findsNothing);
  });

  testWidgets('MH-14: the hiker sees that the hut modified the reservation, with the new details', (tester) async {
    final id = await book(marco, 2);
    await hutChanges(id, {
      'n_people': 5,
      'tables': [{'table_no': 2, 'seats': 5}],
    });

    await openMyBookings(tester, marco);

    expect(find.text('● Modified'), findsOneWidget);
    expect(find.text('Updated by the hut'), findsOneWidget);
    expect(find.textContaining('Last updated: '), findsOneWidget);
    expect(find.textContaining('5 Guests'), findsOneWidget);
    expect(find.textContaining('Table 2'), findsOneWidget);
  });

  testWidgets('MH-14: the hiker sees that the hut cancelled the reservation, when and why', (tester) async {
    final id = await book(marco, 2);
    await hutCancels(id, 'Kitchen closed');

    await openMyBookings(tester, marco);

    expect(find.text('● Cancelled'), findsOneWidget);
    expect(find.text('Cancelled by the hut'), findsOneWidget);
    expect(find.textContaining('Cancelled on: '), findsOneWidget);
    expect(find.text('Reason: Kitchen closed'), findsOneWidget);
    expect(find.text('EDIT / CHANGE BOOKING'), findsNothing);
    expect(find.text('CANCEL BOOKING'), findsNothing);
  });

  testWidgets('MH-14: after a cancellation by the hut the hiker can book the same slot again', (tester) async {
    final id = await book(marco, 2);
    await hutCancels(id, 'Booked by mistake');

    await bookThroughTheApp(tester);
    await tap(tester, find.text('View in My Bookings'));
    await waitFor(tester, find.text('● Confirmed'));
    expect(find.text('● Cancelled'), findsOneWidget);
    expect(find.textContaining('4 Guests'), findsOneWidget);
  });

  testWidgets('MH-14: a change made by the hiker is not shown as made by the hut', (tester) async {
    final id = await book(marco, 2);
    await asUser(marco.email, (api) => api.updateBooking(id, people: 3));

    await openMyBookings(tester, marco);

    expect(find.text('● Modified'), findsOneWidget);
    expect(find.text('You updated this booking'), findsOneWidget);
    expect(find.text('Updated by the hut'), findsNothing);
  });

  testWidgets('MH-14: only the hiker whose reservation changed sees the update', (tester) async {
    final sara = await newHiker('Sara Updates');
    final id = await book(marco, 2);
    await book(sara, 2);
    await hutChanges(id, {'n_people': 3});

    await openMyBookings(tester, sara);
    expect(find.text('● Confirmed'), findsOneWidget);
    expect(find.text('Updated by the hut'), findsNothing);

    await openMyBookings(tester, marco);
    expect(find.text('Updated by the hut'), findsOneWidget);
  });
}
