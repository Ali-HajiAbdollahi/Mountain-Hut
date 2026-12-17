// MH-12 Monitor occupancy — unit tests (API client + slot card)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/presentation/widgets/occupancy_slot_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_http.dart';

// One slot as returned by GET /api/occupancy (docs/api-occupancy.md)
Map<String, dynamic> _slot({int total = 10, int booked = 4, String start = '12:00', String end = '13:00'}) => {
      'tsID': 1,
      'start_time': '2026-12-03 $start',
      'end_time': '2026-12-03 $end',
      'total_capacity': total,
      'booked_seats': booked,
      'remaining_seats': total - booked,
    };

final _day = {
  'period': 'day',
  'from': '2026-12-03 00:00',
  'to': '2026-12-04 00:00',
  'slots': [_slot()],
};

void main() {
  group('MountainHutApi.occupancy', () {
    test('asks for the occupancy of a day with GET /api/occupancy', () async {
      final (:api, :requests) = apiWith((_) => jsonResponse(_day));
      await api.occupancy('2026-12-03');

      expect(requests.single.method, 'GET');
      expect(requests.single.path, '/api/occupancy');
      expect(requests.single.query, {'date': '2026-12-03', 'period': 'day'});
    });

    test('can ask for a whole week', () async {
      final (:api, :requests) = apiWith((_) => jsonResponse({..._day, 'period': 'week'}));
      await api.occupancy('2026-12-03', period: 'week');
      expect(requests.single.query['period'], 'week');
    });

    test('returns the answer of the server unchanged', () async {
      final (:api, requests: _) = apiWith((_) => jsonResponse(_day));
      expect(await api.occupancy('2026-12-03'), _day);
    });

    for (final (status, code) in [(400, 'VALIDATION_ERROR'), (401, 'UNAUTHENTICATED'), (403, 'FORBIDDEN')]) {
      test('turns a $status answer into an ApiException', () async {
        final (:api, requests: _) = apiWith((_) => errorResponse(status, code, 'message'));
        await expectLater(
          api.occupancy('2026-12-03'),
          throwsA(isA<ApiException>()
              .having((e) => e.status, 'status', status)
              .having((e) => e.code, 'code', code)),
        );
      });
    }
  });

  group('OccupancySlotCard', () {
    Future<void> show(WidgetTester tester, Map<String, dynamic> slot) =>
        tester.pumpWidget(MaterialApp(home: Scaffold(body: OccupancySlotCard(slot: slot))));

    /// The number shown under a label ("BOOKED", "FREE", "TOTAL").
    String stat(WidgetTester tester, String label) {
      final box = find.ancestor(of: find.text(label), matching: find.byType(Column)).first;
      final texts = find.descendant(of: box, matching: find.byType(Text)).evaluate().map((e) => (e.widget as Text).data);
      return texts.firstWhere((t) => t != label)!;
    }

    double fill(WidgetTester tester) =>
        tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value!;

    testWidgets('shows the time of the slot', (tester) async {
      await show(tester, _slot(start: '19:00', end: '20:30'));
      expect(find.text('19:00 – 20:30'), findsOneWidget);
    });

    testWidgets('shows booked, free and total seats', (tester) async {
      await show(tester, _slot(total: 10, booked: 4));
      expect(stat(tester, 'BOOKED'), '4');
      expect(stat(tester, 'FREE'), '6');
      expect(stat(tester, 'TOTAL'), '10');
    });

    testWidgets('shows how full the slot is', (tester) async {
      await show(tester, _slot(total: 10, booked: 4));
      expect(fill(tester), 0.4);
      expect(find.text('40% occupied'), findsOneWidget);
    });

    for (final (booked, label) in [(0, 'AVAILABLE'), (7, 'AVAILABLE'), (8, 'ALMOST FULL'), (9, 'ALMOST FULL'), (10, 'FULL')]) {
      testWidgets('with $booked of 10 seats booked the slot is $label', (tester) async {
        await show(tester, _slot(total: 10, booked: booked));
        expect(find.text(label), findsOneWidget);
      });
    }

    testWidgets('a slot without tables shows zero seats and an empty bar', (tester) async {
      await show(tester, _slot(total: 0, booked: 0));
      expect(stat(tester, 'TOTAL'), '0');
      expect(stat(tester, 'FREE'), '0');
      expect(fill(tester), 0);
      expect(find.text('0% occupied'), findsOneWidget);
    });

    testWidgets('shows what it can when the times are missing', (tester) async {
      await show(tester, {..._slot(), 'start_time': null, 'end_time': '12:00'});
      expect(find.text(' – 12:00'), findsOneWidget);
    });
  });
}
