// MH-14 Receive updates — integration tests (My Bookings and booking confirmation, fake API)
import 'package:client/features/booking/presentation/pages/booking_success_page.dart';
import 'package:client/features/hiker_portal/presentation/pages/my_bookings_page.dart';
import 'package:client/features/hiker_portal/presentation/widgets/booking_status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  const emailNotice = 'you will be notified at your registered email address';
  const hiker = 2;
  const employee = 1;
  const changedAt = '2026-12-01 09:00:00';

  late FakeApi api;
  final now = DateTime.now();
  final nextWeek = DateTime(now.year, now.month, now.day + 7, 12);

  setUp(() => api = FakeApi());

  Future<void> open(WidgetTester tester, [Map<String, dynamic> changes = const {}]) {
    api.bookings = [
      {...bookingJson(bID: 7, start: nextWeek), 'uID': hiker, 'status': 'active', ...changes},
    ];
    return pumpPage(tester, MyBookingsPage(api: api));
  }

  group('My Bookings', () {
    testWidgets('a booking never changed is shown as confirmed, without a change note', (tester) async {
      await open(tester);
      expect(find.text('● Confirmed'), findsOneWidget);
      expect(find.textContaining('Last updated'), findsNothing);
      expect(find.textContaining('by the hut'), findsNothing);
      expect(find.textContaining(emailNotice), findsOneWidget);
    });

    testWidgets('a booking changed by the hut says so, with the time of the change', (tester) async {
      await open(tester, {'updated_at': changedAt, 'updated_by': employee});
      expect(find.text('● Modified'), findsOneWidget);
      expect(find.text('Updated by the hut'), findsOneWidget);
      expect(find.text('Last updated: ${formatServerTimestamp(changedAt)}'), findsOneWidget);
      expect(find.text('Party size and table above show the updated details.'), findsOneWidget);
      expect(find.text('EDIT / CHANGE BOOKING'), findsOneWidget);
      expect(find.text('CANCEL BOOKING'), findsOneWidget);
    });

    testWidgets('a booking changed by the hiker is not attributed to the hut', (tester) async {
      await open(tester, {'updated_at': changedAt, 'updated_by': hiker});
      expect(find.text('● Modified'), findsOneWidget);
      expect(find.text('You updated this booking'), findsOneWidget);
      expect(find.text('Updated by the hut'), findsNothing);
    });

    testWidgets('a booking cancelled by the hut shows when and why', (tester) async {
      await open(tester, {
        'status': 'cancelled',
        'cancelled_at': changedAt,
        'cancelled_by': employee,
        'cancel_reason': 'Kitchen closed',
        'tables': <Map<String, dynamic>>[],
      });
      expect(find.text('● Cancelled'), findsOneWidget);
      expect(find.text('Cancelled by the hut'), findsOneWidget);
      expect(find.text('Cancelled on: ${formatServerTimestamp(changedAt)}'), findsOneWidget);
      expect(find.text('Reason: Kitchen closed'), findsOneWidget);
      expect(find.textContaining('Table released'), findsOneWidget);
    });

    testWidgets('a cancelled booking can be neither changed nor cancelled again', (tester) async {
      await open(tester, {'status': 'cancelled', 'cancelled_at': changedAt, 'cancel_reason': null});
      expect(find.text('EDIT / CHANGE BOOKING'), findsNothing);
      expect(find.text('MODIFICATION LOCKED'), findsNothing);
      expect(find.text('CANCEL BOOKING'), findsNothing);
      expect(find.textContaining('Reason:'), findsNothing);
      expect(find.textContaining(emailNotice), findsNothing);
    });
  });

  testWidgets('a booking never changed has no change note', (tester) async {
    await pumpPage(tester, const Scaffold(body: BookingChangeNote(booking: {'status': 'active'})));
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('the booking confirmation says that changes made by the hut are sent by email', (tester) async {
    await pumpPage(
      tester,
      BookingSuccessPage(
        api: api,
        booking: bookingJson(bID: 7, start: nextWeek),
        allocation: allocation,
        notificationSent: true,
      ),
    );
    expect(find.textContaining(emailNotice), findsOneWidget);
  });
}
