/// A failure the UI can show. Messages come from the server's safe catalogue (PRD §20.1) or
/// from local copy; raw exceptions are never shown to the user.
class AppFailure implements Exception {
  const AppFailure({
    required this.code,
    required this.message,
    this.retryable = false,
    this.fieldErrors = const {},
    this.requestId,
  });

  final String code;
  final String message;
  final bool retryable;

  /// Field path → server validation code, e.g. {'email': 'invalid_format'}.
  final Map<String, String> fieldErrors;
  final String? requestId;

  static const offline = AppFailure(
    code: 'OFFLINE',
    message: 'You appear to be offline. Check your connection and try again.',
    retryable: true,
  );

  static const unknown = AppFailure(
    code: 'INTERNAL',
    message: 'Something went wrong on our side. Please try again.',
    retryable: true,
  );

  @override
  String toString() => 'AppFailure($code)';
}
