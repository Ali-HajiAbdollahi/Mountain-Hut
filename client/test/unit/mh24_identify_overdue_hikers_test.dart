// MH-24 Identify overdue hikers — unit tests (API client, shared alert store, labels)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/core/theme/app_colors.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_controller.dart';
import 'package:client/features/staff_portal/presentation/widgets/overdue_alert_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../helpers/mock_http.dart';

// One alert as returned by GET /api/hikes/alerts (docs/api-overdue-alerts.md)
Map<String, dynamic> _alert({
  int id = 42,
  int hID = 7,
  int hours = 2,
  String hiker = 'Marco Rossi',
}) => {
  'alert_id': id,
  'hID': hID,
  'threshold_hours': hours,
  'created_at': '2026-12-01T15:00:00.000Z',
  'hiker_name': hiker,
  'destination': 'Mountain Pass',
  'route': 'North trail',
  'departure_time': '2026-12-01 09:00',
  'expected_return': '2026-12-01 14:00',
};

void main() {
  group('MountainHutApi.hikeAlerts', () {
    test(
      'asks for the unacknowledged alerts with GET /api/hikes/alerts',
      () async {
        final (:api, :requests) = apiWith(
          (_) =>
              jsonResponse({'alerts': [], 'nextCursor': 0, 'hasMore': false}),
        );
        await api.hikeAlerts();
        expect(requests.single.method, 'GET');
        expect(requests.single.path, '/api/hikes/alerts');
        expect(requests.single.query, {'after': '0'});
      },
    );

    test('returns the alerts of the page', () async {
      final (:api, requests: _) = apiWith(
        (_) => jsonResponse({
          'alerts': [_alert()],
          'nextCursor': 42,
          'hasMore': false,
        }),
      );
      expect(await api.hikeAlerts(), [_alert()]);
    });

    for (final body in [
      {'alerts': 'none'},
      <Object>[],
    ]) {
      test('rejects a malformed answer: $body', () async {
        final (:api, requests: _) = apiWith((_) => jsonResponse(body));
        await expectLater(
          api.hikeAlerts(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'INVALID_RESPONSE',
            ),
          ),
        );
      });
    }

    test('turns an error answer into an ApiException', () async {
      final (:api, requests: _) = apiWith(
        (_) => errorResponse(403, 'FORBIDDEN', 'Operation not allowed'),
      );
      await expectLater(
        api.hikeAlerts(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
    });
  });

  group('MountainHutApi.acknowledgeHikeAlert', () {
    test('acknowledges an alert with POST /api/hikes/alerts/:id/ack', () async {
      final (:api, :requests) = apiWith((_) => http.Response('', 204));
      await api.acknowledgeHikeAlert(42);
      expect(requests.single.method, 'POST');
      expect(requests.single.path, '/api/hikes/alerts/42/ack');
    });

    test('turns an unknown alert into an ApiException', () async {
      final (:api, requests: _) = apiWith(
        (_) => errorResponse(404, 'NOT_FOUND', 'Overdue alert not found'),
      );
      await expectLater(
        api.acknowledgeHikeAlert(99),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
      );
    });
  });

  group('OverdueAlerts (shared by pop-up, badge and list)', () {
    final store = OverdueAlerts.instance;
    setUp(store.reset);
    tearDown(store.reset);

    test('starts empty', () {
      expect(store.alerts, isEmpty);
      expect(store.hikes, isEmpty);
      expect(store.count, 0);
    });

    test('keeps the alerts received and notifies the listeners', () {
      var notified = 0;
      void listener() => notified++;
      store.addListener(listener);
      addTearDown(() => store.removeListener(listener));

      store.update([_alert(id: 1), _alert(id: 2, hID: 8)]);
      expect(store.alerts.map(alertIdOf), [1, 2]);
      expect(notified, 1);
    });

    test('counts each overdue hike once, keeping its most recent alert', () {
      store.update([
        _alert(id: 1, hID: 7, hours: 2),
        _alert(id: 2, hID: 7, hours: 3),
        _alert(id: 3, hID: 8, hours: 2),
      ]);
      expect(store.count, 2);
      final hike7 = store.hikes.firstWhere((a) => a['hID'] == 7);
      expect(hike7['threshold_hours'], 3);
      expect(alertIdOf(hike7), 2);
    });

    test('removes an acknowledged alert', () {
      store.update([_alert(id: 1, hID: 7), _alert(id: 2, hID: 8)]);
      store.remove(1);
      expect(store.alerts.map(alertIdOf), [2]);
      expect(store.count, 1);
    });

    test('gives each alert to the pop-up only once', () {
      store.update([_alert(id: 1), _alert(id: 2, hID: 8)]);
      expect(store.takeUnseen().map(alertIdOf), [1, 2]);
      expect(store.takeUnseen(), isEmpty);
    });

    test('gives the next hourly alert of the same hike as a new one', () {
      store.update([_alert(id: 1, hours: 2)]);
      store.takeUnseen();
      store.update([_alert(id: 1, hours: 2), _alert(id: 5, hours: 3)]);
      expect(store.takeUnseen().map(alertIdOf), [5]);
    });

    test('forgets everything on reset (e.g. after logout)', () {
      store.update([_alert(id: 1)]);
      store.takeUnseen();
      store.reset();
      expect(store.alerts, isEmpty);
      store.update([_alert(id: 1)]);
      expect(store.takeUnseen().map(alertIdOf), [1]);
    });
  });

  group('Alert labels', () {
    test('reads the alert ID from alert_id', () {
      expect(alertIdOf(_alert(id: 42)), 42);
      expect(alertIdOf({}), 0);
    });

    test(
      'describes how long the hiker is overdue from the threshold of the alert',
      () {
        expect(overdueLabel(_alert(hours: 2)), 'More than 2h overdue');
        expect(overdueLabel(_alert(hours: 6)), 'More than 6h overdue');
        expect(thresholdOf({}), 2);
      },
    );

    test('uses a darker red from 4 hours of delay', () {
      expect(escalationColor(_alert(hours: 3)), AppColors.danger);
      expect(escalationColor(_alert(hours: 4)), const Color(0xFF7B0000));
    });
  });
}
