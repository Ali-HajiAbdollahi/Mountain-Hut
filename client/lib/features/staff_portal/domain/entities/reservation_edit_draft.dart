class DietaryNeed {
  DietaryNeed({this.description = '', this.allergy = false, this.people});

  String description;
  bool allergy;

  /// Number of people concerned (1..party size); null = not specified.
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

/// A table of the slot, as seen by the reservation being edited.
class TableOption {
  const TableOption({
    required this.number,
    required this.capacity,
    required this.available,
  });

  final int number;
  final int capacity;

  /// Seats this reservation can use: the free ones plus those it already holds.
  final int available;

  /// Tables of GET /timeslots/:id for a [booking] of that slot.
  static List<TableOption> forBooking(
    Map<String, dynamic> slot,
    Map<String, dynamic> booking,
  ) {
    final held = seatsByTable(booking['tables']);
    return [
      for (final table in (slot['tables'] as List).cast<Map<String, dynamic>>())
        TableOption(
          number: (table['table_no'] as num).toInt(),
          capacity: (table['seats'] as num).toInt(),
          available:
              (table['free_seats'] as num).toInt() +
              (held[(table['table_no'] as num).toInt()] ?? 0),
        ),
    ];
  }
}

/// `[{table_no, seats}]` as a map from table number to seats.
Map<int, int> seatsByTable(Object? tables) => {
  if (tables is List)
    for (final table in tables.whereType<Map<String, dynamic>>())
      (table['table_no'] as num).toInt(): (table['seats'] as num).toInt(),
};

/// Only the changed fields are set; null means unchanged.
class ReservationChanges {
  const ReservationChanges({this.partySize, this.requirements, this.tables});

  final int? partySize;
  final List<Map<String, dynamic>>? requirements;

  /// Seats chosen by the staff; null lets the server keep or reassign them.
  final List<Map<String, dynamic>>? tables;

  bool get isEmpty =>
      partySize == null && requirements == null && tables == null;
}

class ReservationEditDraft {
  ReservationEditDraft._(
    this._originalSize,
    this._originalNeeds,
    this._originalSeats,
    this.options,
    this.needs,
  ) : _partySize = _originalSize,
      seats = {..._originalSeats};

  factory ReservationEditDraft.fromBooking(
    Map<String, dynamic> booking,
    List<TableOption> options,
  ) {
    List<DietaryNeed> readNeeds() => [
      for (final row in (booking['requirements'] as List? ?? const []))
        DietaryNeed.fromJson(row as Map<String, dynamic>),
    ];
    return ReservationEditDraft._(
      (booking['n_people'] as num).toInt(),
      readNeeds(),
      seatsByTable(booking['tables']),
      options,
      readNeeds(),
    );
  }

  static const int maxDescriptionLength = 200;

  final int _originalSize;
  final List<DietaryNeed> _originalNeeds;
  final Map<int, int> _originalSeats;
  final List<TableOption> options;
  final List<DietaryNeed> needs;
  int _partySize;

  /// Seats per table number; used only when [manualSeating] is true.
  Map<int, int> seats;
  bool manualSeating = false;

  int get originalSize => _originalSize;
  int get partySize => _partySize;
  int get assignedSeats => seats.values.fold(0, (sum, n) => sum + n);

  /// The party can grow up to the seats available in the slot.
  int get maxPartySize =>
      options.fold(0, (sum, table) => sum + table.available);

  void setPartySize(int size) {
    _partySize = size;
    for (final need in needs) {
      final people = need.people;
      if (people != null && people > size) need.people = size;
    }
  }

  void setSeats(int table, int count) {
    manualSeating = true;
    seats = {...seats, table: count}..removeWhere((_, n) => n == 0);
  }

  /// Gives up the seats chosen by hand.
  void resetSeats() {
    manualSeating = false;
    seats = {..._originalSeats};
  }

  /// Returns a user-facing message, or null when the draft is valid.
  String? validate() {
    for (final need in needs) {
      final description = need.description.trim();
      if (description.isEmpty) {
        return 'Describe every dietary restriction or remove it.';
      }
      if (description.length > maxDescriptionLength) {
        return 'Descriptions must be at most $maxDescriptionLength characters.';
      }
    }
    if (manualSeating && assignedSeats != partySize) {
      return 'Assign exactly $partySize seats: $assignedSeats assigned now.';
    }
    if (changes.isEmpty) return 'There are no changes to save.';
    return null;
  }

  ReservationChanges get changes {
    final sizeChanged = partySize != _originalSize;
    final seatsChanged =
        seats.length != _originalSeats.length ||
        seats.entries.any((e) => _originalSeats[e.key] != e.value);
    return ReservationChanges(
      partySize: sizeChanged ? partySize : null,
      requirements: _sameNeeds
          ? null
          : [for (final need in needs) need.toJson()],
      tables: manualSeating && (seatsChanged || sizeChanged)
          ? [
              for (final table in seats.keys.toList()..sort())
                {'table_no': table, 'seats': seats[table]},
            ]
          : null,
    );
  }

  bool get _sameNeeds =>
      needs.length == _originalNeeds.length &&
      needs.indexed.every((item) {
        final (index, need) = item;
        final original = _originalNeeds[index];
        return need.description.trim() == original.description.trim() &&
            need.allergy == original.allergy &&
            need.people == original.people;
      });
}
