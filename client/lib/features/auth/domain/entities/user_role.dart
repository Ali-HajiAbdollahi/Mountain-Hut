enum UserRole {
  hiker,
  employee,
  warden;

  /// The role of a user map returned by the API, or null when it is unknown.
  static UserRole? fromUser(Map<String, dynamic>? user) {
    final role = user?['role'];
    for (final value in values) {
      if (value.name == role) return value;
    }
    return null;
  }

  bool get isHiker => this == hiker;
  bool get isEmployee => this == employee;
  bool get isWarden => this == warden;
}
