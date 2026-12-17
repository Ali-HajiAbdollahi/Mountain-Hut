class AppDateFormat {
  const AppDateFormat._();

  /// Formats a date and time as DD/MM/YYYY HH:mm.
  static String dateTime(DateTime dt) {
    final date =
        '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year}';
    final time =
        '${dt.hour.toString().padLeft(2, '0')}:'
        '${dt.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  /// Reads a server time such as 'YYYY-MM-DD HH:mm'; null if it is not one.
  static DateTime? parseServerTime(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}
