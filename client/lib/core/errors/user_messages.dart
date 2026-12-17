/// Plain-language texts shown to users when something goes wrong.
class UserMessages {
  const UserMessages._();

  static const String generic = 'Something went wrong. Please try again.';
  static const String network =
      "We couldn't reach the server. Check your connection and try again.";
  static const String timeout =
      'The server is taking too long to respond. Please try again in a moment.';
  static const String sessionExpired =
      'Your session has expired. Please sign in again.';
  static const String forbidden =
      "You don't have permission to do this with your account.";
  static const String busy =
      'The service is busy right now. Please try again in a moment.';
  static const String serverError =
      'Something went wrong on our side. Please try again later.';
  static const String conflict =
      'Your hike has changed in the meantime. Refresh your hikes and try again.';
  static const String invalidResponse =
      'We received an unexpected answer from the server. Please try again.';
  static const String hikeRegistrationFailed =
      "We couldn't register your hike. Please try again.";
  static const String invalidHikeRegistration =
      'Please check your hike details and try again.';
  static const String hikeRegistrationConnection =
      'Could not reach the server. Try again.';
  static const String reservationUpdated = 'Reservation updated.';
  static const String reservationUpdateFailed =
      "We couldn't update this reservation. Please try again.";
  static const String reservationUpdatedEmailSent =
      'Reservation updated. The hiker has been notified by email.';
  static const String reservationUpdatedEmailFailed =
      'Reservation updated, but the email to the hiker could not be sent.';
  static const String reservationsLoadFailed =
      "We couldn't load the reservations. Please try again.";
  static const String hikeNotFound = 'Hike not found.';
  static const String reservationCancelled = 'Reservation cancelled.';
  static const String reservationCancelledEmailSent =
      'Reservation cancelled. The hiker has been notified by email.';
  static const String reservationCancelledEmailFailed =
      'Reservation cancelled, but the email to the hiker could not be sent.';
  static const String reservationCancelFailed =
      "We couldn't cancel this reservation. Please try again.";
  static const String reservationAlreadyCancelled =
      'This reservation was already cancelled.';
  static const String noReservations = 'No reservations on this day.';
  static const String noActiveReservations =
      'No active reservations on this day.';
  static const String noCancelledReservations =
      'No cancelled reservations on this day.';
  static const String noReservationsMatch =
      'No reservations match your search.';
}
