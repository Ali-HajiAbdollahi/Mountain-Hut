// MH-25 Access emergency details — unit tests (API client, emergency details, user role)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/auth/domain/entities/user_role.dart';
import 'package:client/features/staff_portal/domain/entities/emergency_details.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_http.dart';

Map<String, dynamic> _emergency() => {
  'hID': 7,
  'destination': 'Monte Rosa',
  'route': 'South ridge',
  'departure_time': '2026-12-01 08:00',
  'expected_return': '2026-12-01 14:00',
  'overdue': true,
  'hiker': {'uID': 2, 'name': 'Marco Bianchi', 'email': 'marco@mail.it', 'phone': '3332220000'},
  'waypoints': [
    {'position': 2, 'name': 'Old bridge'},
    {'position': 1, 'name': 'Blue lake'},
  ],
  'party_size': 3,
  'participants': [
    {'position': 2, 'name': 'Luca'},
    {'position': 1, 'name': 'Sara', 'phone': '3335550000'},
  ],
};

void main() {
  group('MountainHutApi.hikeEmergencyDetails', () {
    test('asks for the details with GET /api/hikes/:id/emergency', () async {
      final (:api, :requests) = apiWith((_) => jsonResponse(_emergency()));
      expect(await api.hikeEmergencyDetails(7), _emergency());
      expect(requests.single.method, 'GET');
      expect(requests.single.path, '/api/hikes/7/emergency');
    });

    test('turns a refusal into an ApiException', () async {
      final (:api, requests: _) = apiWith(
        (_) => errorResponse(403, 'FORBIDDEN', 'Warden required'),
      );
      await expectLater(
        api.hikeEmergencyDetails(7),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
    });
  });

  group('MountainHutApi.register', () {
    Future<Object?> sent({String? notes, String? contactName, String? contactPhone}) async {
      final (:api, :requests) = apiWith((_) => jsonResponse({'uID': 2}, 201));
      await api.register(
        name: 'Marco Bianchi', email: 'marco@mail.it', phone: '3332220000', password: 'password123',
        notes: notes, emergencyContactName: contactName, emergencyContactPhone: contactPhone,
      );
      return requests.single.json;
    }

    const required = {
      'name': 'Marco Bianchi', 'email': 'marco@mail.it', 'phone': '3332220000', 'password': 'password123',
    };

    test('sends the notes and the emergency contact', () async {
      expect(await sent(notes: ' Mountain guide ', contactName: 'Giulia', contactPhone: '3339990000'), {
        ...required,
        'notes': 'Mountain guide',
        'emergency_contact_name': 'Giulia',
        'emergency_contact_phone': '3339990000',
      });
    });

    test('leaves them out when they are missing or blank', () async {
      expect(await sent(), required);
      expect(await sent(notes: ' ', contactName: '', contactPhone: ' '), required);
    });
  });

  group('EmergencyDetails', () {
    test('reads the route, the party and the contact of the hiker', () {
      final details = EmergencyDetails.fromJson(_emergency());
      expect(
        (details.hikeId, details.destination, details.route, details.departureTime, details.expectedReturn),
        (7, 'Monte Rosa', 'South ridge', '2026-12-01 08:00', '2026-12-01 14:00'),
      );
      expect(
        (details.hiker.uId, details.hiker.name, details.hiker.email, details.hiker.phone),
        (2, 'Marco Bianchi', 'marco@mail.it', '3332220000'),
      );
      expect(details.partySize, 3);
    });

    test('reads the notes and the emergency contact, when given', () {
      final json = _emergency();
      final details = EmergencyDetails.fromJson({
        ...json,
        'hiker': {...json['hiker'] as Map<String, dynamic>, 'notes': 'Mountain guide'},
        'emergency_contact': {'name': 'Giulia Bianchi', 'phone': '3339990000'},
      });
      expect(details.hiker.notes, 'Mountain guide');
      expect((details.emergencyContact?.name, details.emergencyContact?.phone), ('Giulia Bianchi', '3339990000'));
      expect(EmergencyDetails.fromJson(json).emergencyContact, isNull);
    });

    test('keeps waypoints and participants in their order', () {
      final details = EmergencyDetails.fromJson(_emergency());
      expect(details.waypoints.map((w) => w.name), ['Blue lake', 'Old bridge']);
      expect(details.participants.map((p) => (p.name, p.phone)), [('Sara', '3335550000'), ('Luca', null)]);
    });

    test('accepts a hike without the optional information', () {
      final details = EmergencyDetails.fromJson({
        ..._emergency(),
        'hiker': {'uID': 2, 'name': 'Marco Bianchi', 'email': 'marco@mail.it', 'phone': null},
        'waypoints': null,
        'party_size': null,
        'participants': null,
      });
      expect(details.hiker.phone, isNull);
      expect(details.partySize, isNull);
      expect(details.waypoints, isEmpty);
      expect(details.participants, isEmpty);
    });
  });

  test('UserRole recognises the role of the user', () {
    expect(UserRole.fromUser({'role': 'warden'})?.isWarden, isTrue);
    expect(UserRole.fromUser({'role': 'employee'})?.isEmployee, isTrue);
    expect(UserRole.fromUser({'role': 'hiker'})?.isHiker, isTrue);
    expect(UserRole.fromUser({'role': 'admin'}), isNull);
    expect(UserRole.fromUser(null), isNull);
  });
}
