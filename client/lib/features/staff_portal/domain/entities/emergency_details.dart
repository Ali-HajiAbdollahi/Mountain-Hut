/// Typed view of `GET /api/hikes/:id/emergency` (warden only).
class EmergencyDetails {
  const EmergencyDetails({
    required this.hikeId,
    required this.destination,
    required this.route,
    required this.departureTime,
    required this.expectedReturn,
    required this.hiker,
    this.emergencyContact,
    required this.waypoints,
    required this.partySize,
    required this.participants,
  });

  factory EmergencyDetails.fromJson(Map<String, dynamic> json) {
    return EmergencyDetails(
      hikeId: (json['hID'] as num).toInt(),
      destination: json['destination'] as String,
      route: json['route'] as String,
      departureTime: json['departure_time'] as String,
      expectedReturn: json['expected_return'] as String,
      hiker: EmergencyHiker.fromJson(json['hiker'] as Map<String, dynamic>),
      emergencyContact: json['emergency_contact'] == null
          ? null
          : EmergencyContact.fromJson(
              json['emergency_contact'] as Map<String, dynamic>,
            ),
      waypoints: _ordered(json['waypoints'], EmergencyWaypoint.fromJson),
      partySize: (json['party_size'] as num?)?.toInt(),
      participants: _ordered(
        json['participants'],
        EmergencyParticipant.fromJson,
      ),
    );
  }

  final int hikeId;
  final String destination;
  final String route;
  final String departureTime;
  final String expectedReturn;
  final EmergencyHiker hiker;

  /// The optional emergency contact of the hiker (MH-25); null when none was given.
  final EmergencyContact? emergencyContact;
  final List<EmergencyWaypoint> waypoints;
  final int? partySize;
  final List<EmergencyParticipant> participants;
}

class EmergencyHiker {
  const EmergencyHiker({
    required this.uId,
    required this.name,
    required this.email,
    required this.phone,
    this.notes,
  });

  factory EmergencyHiker.fromJson(Map<String, dynamic> json) {
    return EmergencyHiker(
      uId: (json['uID'] as num).toInt(),
      name: json['name'] as String,
      email: json['email'] as String,
      phone: json['phone'] as String?,
      notes: json['notes'] as String?,
    );
  }

  final int uId;
  final String name;
  final String email;
  final String? phone;

  /// Notes given at registration, e.g. "Registered mountain guide".
  final String? notes;
}

/// The person to call for the hiker (MH-25): name and phone are always both present.
class EmergencyContact {
  const EmergencyContact({required this.name, required this.phone});

  factory EmergencyContact.fromJson(Map<String, dynamic> json) {
    return EmergencyContact(
      name: json['name'] as String,
      phone: json['phone'] as String,
    );
  }

  final String name;
  final String phone;
}

class EmergencyWaypoint implements _Positioned {
  const EmergencyWaypoint({required this.position, required this.name});

  factory EmergencyWaypoint.fromJson(Map<String, dynamic> json) {
    return EmergencyWaypoint(
      position: (json['position'] as num).toInt(),
      name: json['name'] as String,
    );
  }

  @override
  final int position;
  final String name;
}

class EmergencyParticipant implements _Positioned {
  const EmergencyParticipant({
    required this.position,
    required this.name,
    required this.phone,
  });

  /// `phone` is omitted by the backend when it was not given.
  factory EmergencyParticipant.fromJson(Map<String, dynamic> json) {
    return EmergencyParticipant(
      position: (json['position'] as num).toInt(),
      name: json['name'] as String,
      phone: json['phone'] as String?,
    );
  }

  @override
  final int position;
  final String name;
  final String? phone;
}

abstract interface class _Positioned {
  int get position;
}

List<T> _ordered<T extends _Positioned>(
  Object? raw,
  T Function(Map<String, dynamic>) parse,
) {
  final items =
      (raw as List<dynamic>? ?? const [])
          .map((item) => parse(item as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => a.position.compareTo(b.position));
  return List.unmodifiable(items);
}
