/// Base exception for all BlablaX app-layer failures.
class AppException implements Exception {
  const AppException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => 'AppException($code): $message';
}

/// No connectivity / request could not reach the server.
class NetworkException extends AppException {
  const NetworkException(super.message, {super.code});
}

/// 401 — the session is invalid or expired.
class UnauthorizedException extends AppException {
  const UnauthorizedException(super.message, {super.code});
}

/// 5xx or any other non-2xx server failure.
class ServerException extends AppException {
  const ServerException(super.message, {super.code, this.statusCode});

  final int? statusCode;
}

/// 4xx validation failure (other than 401).
class ValidationException extends AppException {
  const ValidationException(super.message, {super.code, this.fieldErrors});

  final Map<String, List<String>>? fieldErrors;
}
