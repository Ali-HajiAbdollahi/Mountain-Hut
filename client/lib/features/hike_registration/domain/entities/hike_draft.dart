class HikeParticipant {
  const HikeParticipant({required this.name, this.phone});

  final String name;
  final String? phone;
}

class HikeDraft {
  const HikeDraft({
    required this.destination,
    required this.routeDescription,
    required this.passagePoints,
    required this.departureTime,
    required this.expectedReturnTime,
    this.participants = const [],
    this.participantDetails = const [],
    this.partySize,
  });

  static const int maxParticipants = 100;
  static const int maxParticipantNameLength = 200;
  static const int maxParticipantPhoneLength = 50;

  final String destination;
  final String routeDescription;
  final List<String> passagePoints;
  final DateTime departureTime;
  final DateTime expectedReturnTime;
  final List<String> participants;
  final List<HikeParticipant> participantDetails;
  final int? partySize;

  Map<String, dynamic> toJson() {
    final people = [
      for (final name in participants) HikeParticipant(name: name),
      ...participantDetails,
    ].where((person) => person.name.trim().isNotEmpty);
    return {
      'destination': destination,
      'route': routeDescription,
      'departure_time': _fmt(departureTime),
      'expected_return': _fmt(expectedReturnTime),
      'waypoints': passagePoints
          .where((point) => point.trim().isNotEmpty)
          .map((point) => {'name': point.trim()})
          .toList(),
      if (partySize != null) 'party_size': partySize,
      if (people.isNotEmpty)
        'participants': [
          for (final person in people)
            {
              'name': person.name.trim(),
              if (person.phone?.trim().isNotEmpty ?? false)
                'phone': person.phone!.trim(),
            },
        ],
    };
  }

  String _fmt(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')} '
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}';
}
