// MH-14 Receive updates — unit tests (state of a booking changed or cancelled by the hut)
import 'package:client/features/hiker_portal/presentation/widgets/booking_status_badge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('bookingStateOf', () {
    test('a booking never changed is confirmed', () {
      expect(bookingStateOf({'status': 'active', 'updated_at': null, 'cancelled_at': null}), BookingState.confirmed);
      expect(bookingStateOf({}), BookingState.confirmed);
    });

    test('a booking with an update time is modified', () {
      expect(bookingStateOf({'status': 'active', 'updated_at': '2026-12-01 09:00:00'}), BookingState.modified);
    });

    test('a cancelled booking is cancelled, even if it was modified before', () {
      expect(bookingStateOf({'status': 'cancelled', 'updated_at': '2026-12-01 09:00:00'}), BookingState.cancelled);
      expect(bookingStateOf({'cancelled_at': '2026-12-02 09:00:00'}), BookingState.cancelled);
    });
  });

  group('wasChangedByHut', () {
    test('tells a change made by the hut from one made by the hiker', () {
      expect(wasChangedByHut({'uID': 2, 'updated_by': 1}), isTrue);
      expect(wasChangedByHut({'uID': 2, 'updated_by': 2}), isFalse);
    });

    test('is false when the author or the owner is unknown', () {
      expect(wasChangedByHut({'uID': 2, 'updated_by': null}), isFalse);
      expect(wasChangedByHut({'uID': null, 'updated_by': 1}), isFalse);
    });
  });

  group('formatServerTimestamp', () {
    test('shows the UTC time of the server in local time, without seconds', () {
      final local = DateTime.utc(2026, 12, 1, 9, 5).toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      final expected = '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';

      expect(formatServerTimestamp('2026-12-01 09:05:30'), expected);
      expect(formatServerTimestamp('2026-12-01T09:05:30Z'), expected);
    });

    test('returns null without a time and leaves an unreadable one as it is', () {
      expect(formatServerTimestamp(null), isNull);
      expect(formatServerTimestamp('  '), isNull);
      expect(formatServerTimestamp('yesterday'), 'yesterday');
    });
  });
}
