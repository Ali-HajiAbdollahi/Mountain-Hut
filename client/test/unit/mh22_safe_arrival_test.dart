import 'dart:async';

import 'package:client/core/errors/error_messages.dart';
import 'package:client/core/errors/user_messages.dart';
import 'package:client/core/utils/app_date_format.dart';
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../helpers/mock_http.dart';

void main() {
  test('lists owned hikes using the session endpoint', () async {
    final (:api, :requests) = apiWith(
      (_) => jsonResponse([
        {'hID': 3},
      ]),
    );
    addTearDown(api.close);
    expect(await api.myOpenHikes(), [
      {'hID': 3},
    ]);
    expect(requests.single.path, '/api/hikes/mine');
  });
  test('completion sends an empty body and returns the saved hike', () async {
    final (:api, :requests) = apiWith(
      (_) => jsonResponse({
        'hike': {'hID': 3},
      }),
    );
    addTearDown(api.close);
    expect(await api.confirmSafeArrival(3), {'hID': 3});
    expect(requests.single.path, '/api/hikes/3/complete');
    expect(requests.single.method, 'POST');
    expect(requests.single.json, {});
  });
  for (final value in [null, [], 'invalid']) {
    test('rejects malformed completion response $value', () async {
      final (:api, requests: _) = apiWith((_) => jsonResponse({'hike': value}));
      addTearDown(api.close);
      await expectLater(
        api.confirmSafeArrival(3),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'INVALID_RESPONSE'),
        ),
      );
    });
  }
  test('formats server times and handles missing values', () {
    expect(
      AppDateFormat.dateTime(DateTime(2026, 1, 2, 3, 4)),
      '02/01/2026 03:04',
    );
    expect(
      AppDateFormat.parseServerTime('2026-01-02 03:04'),
      DateTime(2026, 1, 2, 3, 4),
    );
    for (final value in ['bad', null, 123]) {
      expect(AppDateFormat.parseServerTime(value), isNull);
    }
  });
  test('maps API and transport failures to user messages', () {
    for (final item in [
      (
        const ApiException(200, 'INVALID_RESPONSE', 'secret'),
        UserMessages.invalidResponse,
      ),
      (const ApiException(400, 'TIMEOUT', 'secret'), UserMessages.timeout),
      (const ApiException(400, 'DATABASE_BUSY', 'secret'), UserMessages.busy),
      (const ApiException(401, 'X', 'secret'), UserMessages.sessionExpired),
      (const ApiException(403, 'X', 'secret'), UserMessages.forbidden),
      (const ApiException(404, 'X', 'secret'), UserMessages.generic),
      (const ApiException(409, 'X', 'secret'), UserMessages.conflict),
      (const ApiException(500, 'X', 'secret'), UserMessages.serverError),
      (const ApiException(400, 'X', 'secret'), UserMessages.generic),
      (TimeoutException('secret'), UserMessages.timeout),
      (http.ClientException('secret'), UserMessages.network),
      (StateError('secret'), UserMessages.generic),
    ]) {
      expect(ErrorMessages.resolve(item.$1), item.$2);
    }
    expect(
      ErrorMessages.resolve(StateError('x'), fallback: 'fallback'),
      'fallback',
    );
    expect(
      ErrorMessages.resolve(
        const ApiException(404, 'X', 'x'),
        notFound: 'missing',
      ),
      'missing',
    );
    expect(
      ErrorMessages.resolve(
        const ApiException(409, 'X', 'x'),
        conflict: 'changed',
      ),
      'changed',
    );
  });
}
