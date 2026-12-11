class ReservationGuest {
  ReservationGuest({this.name = ''});

  String name;
}

class ReservationEditResult {
  const ReservationEditResult({
    required this.partySize,
    required this.guestNames,
  });

  final int partySize;

  /// Guest names typed by staff. The server has no per-guest data yet,
  /// so for now this is UI-only (see MH-228).
  final List<String> guestNames;
}

class ReservationEditDraft {
  ReservationEditDraft({
    required this.partySize,
    List<ReservationGuest>? guests,
  }) : guests = guests ?? [];

  static const int minPartySize = 1;
  // TODO: align with the real maximum allowed by the backend.
  static const int maxPartySize = 20;
  static const int maxGuestNameLength = 60;

  int partySize;
  final List<ReservationGuest> guests;

  /// The bookings API exposes the party size as `n_people`.
  factory ReservationEditDraft.fromBooking(Map<String, dynamic> booking) =>
      ReservationEditDraft(
        partySize: (booking['n_people'] as num?)?.toInt() ?? minPartySize,
      );

  /// Returns a user-facing message, or null when the draft is valid.
  String? validate() {
    if (partySize < minPartySize || partySize > maxPartySize) {
      return 'Party size must be between $minPartySize and $maxPartySize.';
    }
    if (guests.length > partySize) {
      return 'You listed more guests than the party size.';
    }
    for (final guest in guests) {
      if (guest.name.trim().length > maxGuestNameLength) {
        return 'Guest names must be at most $maxGuestNameLength characters.';
      }
    }
    return null;
  }

  ReservationEditResult toResult() => ReservationEditResult(
    partySize: partySize,
    guestNames: [
      for (final guest in guests)
        if (guest.name.trim().isNotEmpty) guest.name.trim(),
    ],
  );
}
