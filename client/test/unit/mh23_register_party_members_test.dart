// MH-23 Register party members — unit tests (API client, hike draft)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/hike_registration/domain/entities/hike_draft.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_http.dart';

const _hike = {
  'hID': 7,
  'destination': 'Chiaretto Lake',
  'party_size': 5,
  'participants': [
    {'position': 1, 'name': 'Sara', 'phone': '123'},
  ],
};

HikeDraft _draft({
  int? partySize,
  List<String> participants = const [],
  List<HikeParticipant> details = const [],
}) =>
    HikeDraft(
      destination: 'Lake',
      routeDescription: 'Trail',
      passagePoints: const [],
      departureTime: DateTime(2027, 1, 1, 8),
      expectedReturnTime: DateTime(2027, 1, 1, 10),
      partySize: partySize,
      participants: participants,
      participantDetails: details,
    );

void main() {
  group('MountainHutApi.hikeDetails', () {
    test('reads the hike with its party with GET /api/hikes/:id', () async {
      final (:api, :requests) = apiWith((_) => jsonResponse({'hike': _hike}));
      final hike = await api.hikeDetails(7);

      expect(requests.single.method, 'GET');
      expect(requests.single.path, '/api/hikes/7');
      expect(hike['party_size'], 5);
      expect(hike['participants'], _hike['participants']);
    });

    test('a response without the hike is reported as invalid', () async {
      final (:api, requests: _) = apiWith((_) => jsonResponse({'status': 'ok'}));
      await expectLater(api.hikeDetails(7),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'INVALID_RESPONSE')));
    });

    test('a hike that is missing or not visible (404) becomes an ApiException', () async {
      final (:api, requests: _) = apiWith((_) => errorResponse(404, 'NOT_FOUND', 'Hike not found'));
      await expectLater(api.hikeDetails(99),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)));
    });
  });

  group('HikeDraft.toJson', () {
    test('serializes a separate size and trimmed optional participant phones', () {
      final draft = _draft(
        partySize: 5,
        participants: const [' Legacy '],
        details: const [
          HikeParticipant(name: ' Sara ', phone: ' 123 '),
          HikeParticipant(name: ' Luca ', phone: '  '),
          HikeParticipant(name: ' '),
        ],
      );
      expect(draft.toJson()['party_size'], 5);
      expect(draft.toJson()['participants'], [
        {'name': 'Legacy'},
        {'name': 'Sara', 'phone': '123'},
        {'name': 'Luca'},
      ]);
    });

    test('omits empty participant details even with a known size', () {
      final draft = _draft(partySize: 5, details: const [HikeParticipant(name: ' ')]);
      expect(draft.toJson()['party_size'], 5);
      expect(draft.toJson(), isNot(contains('participants')));
    });

    test('sends a partial list without a size', () {
      final json = _draft(details: const [HikeParticipant(name: 'Sara')]).toJson();
      expect(json, isNot(contains('party_size')));
      expect(json['participants'], [{'name': 'Sara'}]);
    });

    test('uses the same limits as the server', () {
      expect(HikeDraft.maxParticipants, 100);
      expect(HikeDraft.maxParticipantNameLength, 200);
      expect(HikeDraft.maxParticipantPhoneLength, 50);
    });
  });
}
