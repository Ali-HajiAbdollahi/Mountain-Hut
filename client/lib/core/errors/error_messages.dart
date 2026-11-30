import 'dart:async';

import 'package:http/http.dart' as http;

import '../network/mountain_hut_api.dart';
import 'user_messages.dart';

class ErrorMessages {
  const ErrorMessages._();

  /// Turns any error into a message that can be shown to the user.
  ///
  /// Raw server texts, status codes and exception names are never returned.
  /// [fallback] replaces the generic text, while [notFound] and [conflict]
  /// give the 404 and 409 answers a meaning specific to the action.
  static String resolve(
    Object error, {
    String? fallback,
    String? notFound,
    String? conflict,
  }) {
    final other = fallback ?? UserMessages.generic;

    if (error is ApiException) {
      if (error.code == 'INVALID_RESPONSE') return UserMessages.invalidResponse;
      if (error.code == 'TIMEOUT') return UserMessages.timeout;
      if (error.code == 'DATABASE_BUSY') return UserMessages.busy;

      if (error.status == 401) return UserMessages.sessionExpired;
      if (error.status == 403) return UserMessages.forbidden;
      if (error.status == 404) return notFound ?? other;
      if (error.status == 409) return conflict ?? UserMessages.conflict;
      if (error.status >= 500) return UserMessages.serverError;
      return other;
    }

    if (error is TimeoutException) return UserMessages.timeout;
    if (error is http.ClientException) return UserMessages.network;
    return other;
  }
}
