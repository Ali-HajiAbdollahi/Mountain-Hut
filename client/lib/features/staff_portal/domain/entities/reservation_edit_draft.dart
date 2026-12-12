class ReservationGuest {
  ReservationGuest({this.name = ''});

  String name;
}

class DietaryNeed {
  DietaryNeed({this.description = '', this.allergy = false, this.people});

  String description;
  bool allergy;

  /// Number of people concerned (1..party size); null = whole party.
  int? people;

  /// Same shape accepted by the API: {n_people?, description, allergy}.
  Map<String, dynamic> toJson() => {
    'n_people': ?people,
    'description': description.trim(),
    'allergy': allergy,
  };

  factory DietaryNeed.fromJson(Map<String, dynamic> json) => DietaryNeed(
    description: json['description']?.toString() ?? '',
    allergy: json['allergy'] == true || json['allergy'] == 1,
    people: (json['n_people'] as num?)?.toInt(),
  );
}

class ReservationEditResult {
  const ReservationEditResult({
    required this.partySize,
    required this.guestNames,
    required this.requirements,
    this.tableId,
  });

  final int partySize;
  final List<String> guestNames;
  final List<Map<String, dynamic>> requirements;

  /// Table chosen by staff; null when no table data is available.
  final int? tableId;
}

class ReservationEditDraft {
  ReservationEditDraft({
    required this.partySize,
    List<ReservationGuest>? guests,
    List<DietaryNeed>? needs,
    this.tableId,
  }) : guests = guests ?? [],
       needs = needs ?? [];

  static const int minPartySize = 1;
  // TODO: align with the real maximum allowed by the backend.
  static const int maxPartySize = 20;
  static const int maxGuestNameLength = 60;
  static const int maxDescriptionLength = 200;

  int partySize;
  final List<ReservationGuest> guests;
  final List<DietaryNeed> needs;
  int? tableId;

  factory ReservationEditDraft.fromBooking(Map<String, dynamic> booking) {
    final raw = booking['requirements'];
    return ReservationEditDraft(
      partySize: (booking['n_people'] as num?)?.toInt() ?? minPartySize,
      tableId: ((booking['tableID'] ?? booking['table_id']) as num?)?.toInt(),
      needs: [
        if (raw is List)
          for (final item in raw.whereType<Map<String, dynamic>>())
            DietaryNeed.fromJson(item),
      ],
    );
  }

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
    for (final need in needs) {
      final description = need.description.trim();
      if (description.isEmpty) {
        return 'Describe every dietary restriction or remove it.';
      }
      if (description.length > maxDescriptionLength) {
        return 'Descriptions must be at most $maxDescriptionLength characters.';
      }
      final people = need.people;
      if (people != null && (people < 1 || people > partySize)) {
        return 'A restriction refers to more people than the party size.';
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
    requirements: [for (final need in needs) need.toJson()],
    tableId: tableId,
  );
}
