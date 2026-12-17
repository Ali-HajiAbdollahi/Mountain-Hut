// MH-12 Monitor occupancy — integration tests (OccupancyDashboardPage + slot cards, fake API)
import 'dart:async';

import 'package:client/core/navigation/app_navigation.dart';
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/presentation/pages/occupancy_dashboard_page.dart';
import 'package:client/features/staff_portal/presentation/pages/staff_dashboard_page.dart';
import 'package:client/features/staff_portal/presentation/widgets/occupancy_slot_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// Fake API that answers GET /api/occupancy like the server (docs/api-occupancy.md).
class OccupancyApi extends FakeApi {
  List<Map<String, dynamic>> occupancySlots = [];
  Object? occupancyError;
  Completer<void>? occupancyGate;
  final askedDates = <String>[];

  @override
  Future<Map<String, dynamic>> occupancy(String date, {String period = 'day'}) async {
    askedDates.add(date);
    if (occupancyGate != null) await occupancyGate!.future;
    if (occupancyError != null) throw occupancyError!;
    return {'period': period, 'from': '$date 00:00', 'to': '', 'slots': List.of(occupancySlots)};
  }
}

Map<String, dynamic> _slot(int tsID, String start, String end, {required int total, required int booked}) => {
      'tsID': tsID,
      'start_time': '2026-12-03 $start',
      'end_time': '2026-12-03 $end',
      'total_capacity': total,
      'booked_seats': booked,
      'remaining_seats': total - booked,
    };

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  late OccupancyApi api;

  setUp(() {
    api = OccupancyApi();
  });

  Future<void> open(WidgetTester tester) =>
      pumpPage(tester, OccupancyDashboardPage(authRepository: FakeAuthRepository(), api: api));

  Finder cardWith(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(OccupancySlotCard));

  group('From the staff portal', () {
    Future<void> openDining(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        navigatorKey: AppNavigation.navigatorKey,
        home: StaffDashboardPage(authRepository: FakeAuthRepository(), api: api),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('the Occupancy button of Dining opens the dashboard', (tester) async {
      await openDining(tester);
      await tester.tap(find.byTooltip('Occupancy'));
      await tester.pumpAndSettle();
      expect(find.text('OCCUPANCY'), findsOneWidget);
      expect(api.askedDates, hasLength(1));
    });

    testWidgets('Dining in the bottom navigation leads back to the staff portal', (tester) async {
      await openDining(tester);
      await tester.tap(find.byTooltip('Occupancy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dining'));
      await tester.pumpAndSettle();
      expect(find.text('OCCUPANCY'), findsNothing);
      expect(find.text('DINING'), findsOneWidget);
    });
  });

  group('Opening the dashboard', () {
    testWidgets('shows the occupancy of today', (tester) async {
      await open(tester);
      final today = DateTime.now();
      expect(api.askedDates, [_ymd(today)]);
      expect(find.text('OCCUPANCY'), findsOneWidget);
      expect(find.text('OPERATIONAL DAY'), findsOneWidget);
      expect(find.textContaining('${today.year}'), findsWidgets);
    });

    testWidgets('shows a loading indicator until the server answers', (tester) async {
      api.occupancyGate = Completer();
      await tester.pumpWidget(MaterialApp(
          home: OccupancyDashboardPage(authRepository: FakeAuthRepository(), api: api)));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.refresh)).onPressed, isNull);

      api.occupancyGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('keeps the staff bottom navigation', (tester) async {
      await open(tester);
      for (final item in ['Dining', 'Active Hikes', 'Account']) {
        expect(find.text(item), findsOneWidget, reason: item);
      }
    });
  });

  group('Booked and remaining capacity of every slot', () {
    testWidgets('shows one card per slot, in the order of the server', (tester) async {
      api.occupancySlots = [
        _slot(1, '12:00', '13:00', total: 10, booked: 4),
        _slot(2, '19:00', '20:30', total: 20, booked: 20),
      ];
      await open(tester);
      expect(find.byType(OccupancySlotCard), findsNWidgets(2));
      final first = tester.getTopLeft(cardWith('12:00 – 13:00'));
      final second = tester.getTopLeft(cardWith('19:00 – 20:30'));
      expect(first.dy, lessThan(second.dy));
    });

    testWidgets('each card shows the seats booked and free and how full the slot is', (tester) async {
      api.occupancySlots = [
        _slot(1, '12:00', '13:00', total: 10, booked: 4),
        _slot(2, '19:00', '20:30', total: 20, booked: 20),
      ];
      await open(tester);

      final lunch = cardWith('12:00 – 13:00');
      expect(find.descendant(of: lunch, matching: find.text('40% occupied')), findsOneWidget);
      expect(find.descendant(of: lunch, matching: find.text('AVAILABLE')), findsOneWidget);
      expect(find.descendant(of: lunch, matching: find.text('6')), findsOneWidget);

      final dinner = cardWith('19:00 – 20:30');
      expect(find.descendant(of: dinner, matching: find.text('100% occupied')), findsOneWidget);
      expect(find.descendant(of: dinner, matching: find.text('FULL')), findsOneWidget);
    });

    testWidgets('sums up the seats booked over the whole day', (tester) async {
      api.occupancySlots = [
        _slot(1, '12:00', '13:00', total: 10, booked: 4),
        _slot(2, '19:00', '20:30', total: 20, booked: 20),
      ];
      await open(tester);
      expect(find.text('24 / 30 seats booked across 2 slots'), findsOneWidget);
    });

    testWidgets('says so when the day has no slots', (tester) async {
      await open(tester);
      expect(find.text('No slots configured for this day.'), findsOneWidget);
      expect(find.byType(OccupancySlotCard), findsNothing);
      expect(find.textContaining('seats booked across'), findsNothing);
    });
  });

  group('Choosing another day', () {
    testWidgets('loads the occupancy of the chosen day', (tester) async {
      await open(tester);
      final next = DateTime.now().add(const Duration(days: 3));
      api.occupancySlots = [_slot(1, '12:00', '13:00', total: 10, booked: 2)];

      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      final month = next.month.toString().padLeft(2, '0');
      final day = next.day.toString().padLeft(2, '0');
      await tester.enterText(
          find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), '$month/$day/${next.year}');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(api.askedDates.last, _ymd(next));
      expect(find.byType(OccupancySlotCard), findsOneWidget);
    });

    testWidgets('does not reload when the date picker is closed without a choice', (tester) async {
      await open(tester);
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(api.askedDates, hasLength(1));
    });
  });

  group('Refreshing and errors', () {
    testWidgets('the refresh button reads the occupancy again', (tester) async {
      await open(tester);
      api.occupancySlots = [_slot(1, '12:00', '13:00', total: 10, booked: 9)];
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(api.askedDates, hasLength(2));
      expect(find.text('ALMOST FULL'), findsOneWidget);
    });

    testWidgets('shows the message of the server and lets the employee retry', (tester) async {
      api.occupancyError = const ApiException(403, 'FORBIDDEN', 'Operation not allowed');
      await open(tester);
      expect(find.text('Operation not allowed'), findsOneWidget);
      expect(find.byType(OccupancySlotCard), findsNothing);

      api.occupancyError = null;
      api.occupancySlots = [_slot(1, '12:00', '13:00', total: 10, booked: 4)];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Operation not allowed'), findsNothing);
      expect(find.byType(OccupancySlotCard), findsOneWidget);
    });

    testWidgets('shows a generic message when the server cannot be reached', (tester) async {
      api.occupancyError = StateError('network down');
      await open(tester);
      expect(find.text('Could not reach the server.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('does not show the summary while there is an error', (tester) async {
      api.occupancySlots = [_slot(1, '12:00', '13:00', total: 10, booked: 4)];
      await open(tester);
      api.occupancyError = const ApiException(500, 'INTERNAL_ERROR', 'Internal server error');
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(find.textContaining('seats booked across'), findsNothing);
      expect(find.text('Internal server error'), findsOneWidget);
    });
  });
}
