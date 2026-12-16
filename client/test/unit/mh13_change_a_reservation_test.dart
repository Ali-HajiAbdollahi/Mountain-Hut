// MH-13 Change a reservation — unit tests (API client and edit draft)
import 'package:client/core/network/mountain_hut_api.dart';
import 'package:client/features/staff_portal/domain/entities/reservation_edit_draft.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';
import '../helpers/mock_http.dart';

void main() {
  group('MountainHutApi', () {
    test('listStaffBookings asks for the active reservations of a day', () async {
      final (:api, :requests) = apiWith((_) => jsonResponse([{'bID': 7}]));
      expect(await api.listStaffBookings(date: '2026-12-05'), [{'bID': 7}]);
      expect(requests.single.path, '/api/staff/bookings');
      expect(requests.single.query, {'date': '2026-12-05', 'status': 'active'});
    });

    test('updateStaffBooking sends PATCH with the changed fields only', () async {
      final (:api, :requests) = apiWith((_) => jsonResponse({'booking': {}, 'notification': {}}));
      await api.updateStaffBooking(7, people: 5);
      await api.updateStaffBooking(
        7,
        requirements: [{'n_people': null, 'description': 'Vegan', 'allergy': false}],
        tables: [{'table_no': 2, 'seats': 5}],
      );

      expect(requests.map((r) => (r.method, r.path)).toSet(), {('PATCH', '/api/staff/bookings/7')});
      expect(requests.first.json, {'n_people': 5});
      expect(requests.last.json, {
        'requirements': [{'description': 'Vegan', 'allergy': false}],
        'tables': [{'table_no': 2, 'seats': 5}],
      });
    });

    test('updateStaffBooking turns a refusal into an ApiException with the server message', () async {
      final (:api, requests: _) = apiWith((_) => errorResponse(409, 'CONFLICT', 'Not enough free seats'));
      await expectLater(
        api.updateStaffBooking(7, people: 50),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Not enough free seats')),
      );
    });
  });

  group('ReservationEditDraft', () {
    // Party of 4: 3 at table 1 and 1 at table 2; another party holds 2 seats of table 2.
    late ReservationEditDraft draft;

    setUp(() {
      final booking = bookingJson(
        start: DateTime(2026, 12, 5, 12),
        tables: [{'table_no': 1, 'seats': 3}, {'table_no': 2, 'seats': 1}],
        requirements: [{'rID': 1, 'n_people': 4, 'description': 'Vegan', 'allergy': false}],
      );
      draft = ReservationEditDraft.fromBooking(booking, TableOption.forBooking({
        'tables': [
          {'table_no': 1, 'seats': 4, 'free_seats': 1},
          {'table_no': 2, 'seats': 6, 'free_seats': 3},
        ],
      }, booking));
    });

    test('the seats already held by the party count as available', () {
      expect(draft.options.map((t) => t.available), [4, 4]);
      expect(draft.maxPartySize, 8);
    });

    test('has nothing to save until something changes', () {
      expect(draft.changes.isEmpty, isTrue);
      expect(draft.validate(), 'There are no changes to save.');
    });

    test('a new party size is sent alone: the server assigns the tables', () {
      draft.setPartySize(6);
      expect(draft.validate(), isNull);
      expect(draft.changes.partySize, 6);
      expect(draft.changes.tables, isNull);
      expect(draft.changes.requirements, isNull);
    });

    test('a smaller party limits the people of its requirements', () {
      draft.setPartySize(2);
      expect(draft.needs.single.people, 2);
      expect(draft.changes.requirements, [{'n_people': 2, 'description': 'Vegan', 'allergy': false}]);
    });

    test('tables chosen by hand must seat the whole party', () {
      draft.setSeats(1, 2);
      expect(draft.validate(), 'Assign exactly 4 seats: 3 assigned now.');
      draft.setSeats(2, 2);
      expect(draft.validate(), isNull);
      expect(draft.changes.tables, [{'table_no': 1, 'seats': 2}, {'table_no': 2, 'seats': 2}]);
      expect(draft.changes.partySize, isNull);
    });

    test('a table left without people is not sent', () {
      draft
        ..setSeats(2, 4)
        ..setSeats(1, 0);
      expect(draft.changes.tables, [{'table_no': 2, 'seats': 4}]);
    });

    test('undoing the table changes restores the original seats', () {
      draft
        ..setSeats(1, 1)
        ..resetSeats();
      expect(draft.seats, {1: 3, 2: 1});
      expect(draft.changes.isEmpty, isTrue);
    });

    test('removing every requirement sends an empty list', () {
      draft.needs.clear();
      expect(draft.changes.requirements, isEmpty);
      expect(draft.validate(), isNull);
    });

    test('a requirement needs a description of at most 200 characters', () {
      draft.needs.add(DietaryNeed(description: ' '));
      expect(draft.validate(), 'Describe every dietary restriction or remove it.');
      draft.needs.last.description = 'a' * 201;
      expect(draft.validate(), 'Descriptions must be at most 200 characters.');
    });
  });
}
