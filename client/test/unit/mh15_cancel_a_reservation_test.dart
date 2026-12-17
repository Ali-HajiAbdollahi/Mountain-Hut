// MH-15 Cancel a reservation — unit tests (API client)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_http.dart';

void main() {
  group('MountainHutApi.cancelStaffBooking', () {
    test('sends POST /api/staff/bookings/:id/cancel with the reason', () async {
      final answer = {'booking': {'bID': 7, 'status': 'cancelled'}, 'notification': {'status': 'accepted'}};
      final (:api, :requests) = apiWith((_) => jsonResponse(answer));
      expect(await api.cancelStaffBooking(7, reason: '  Kitchen closed '), answer);
      expect(requests.single.method, 'POST');
      expect(requests.single.path, '/api/staff/bookings/7/cancel');
      expect(requests.single.json, {'reason': 'Kitchen closed'});
    });

    for (final reason in [null, '', '   ']) {
      test('does not send a missing reason: ${reason == null ? 'null' : '"$reason"'}', () async {
        final (:api, :requests) = apiWith((_) => jsonResponse({'booking': {}}));
        await api.cancelStaffBooking(7, reason: reason);
        expect(requests.single.json, isEmpty);
      });
    }

    test('turns a refusal into an ApiException', () async {
      final (:api, requests: _) = apiWith((_) => errorResponse(403, 'FORBIDDEN', 'Warden required'));
      await expectLater(
        api.cancelStaffBooking(7),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
    });
  });

  test('listStaffBookingsByStatus filters by day and, if given, by status', () async {
    final (:api, :requests) = apiWith((_) => jsonResponse([{'bID': 7}]));
    expect(await api.listStaffBookingsByStatus(date: '2026-12-05', status: 'cancelled'), [{'bID': 7}]);
    await api.listStaffBookingsByStatus(date: '2026-12-05');
    expect(requests.map((r) => r.path).toSet(), {'/api/staff/bookings'});
    expect(requests.map((r) => r.query), [
      {'date': '2026-12-05', 'status': 'cancelled'},
      {'date': '2026-12-05'},
    ]);
  });
}
