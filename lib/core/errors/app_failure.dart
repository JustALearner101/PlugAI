enum FailureType {
  unauthorized,
  forbidden,
  rateLimited,
  insufficientQuota,
  notFound,
  badRequest,
  serverError,
  networkUnreachable,
  timeout,
  cancelled,
  insecureUrl,
  parsingError,
  unknown,
}

class AppFailure implements Exception {
  const AppFailure({
    required this.type,
    required this.message,
    this.statusCode,
    this.details,
  });

  final FailureType type;
  final String message;
  final int? statusCode;
  final String? details;

  String get userFriendlyTitle => switch (type) {
        FailureType.unauthorized => 'Invalid API Key (401)',
        FailureType.forbidden => 'Access Denied (403)',
        FailureType.rateLimited => 'Rate Limit Reached (429)',
        FailureType.insufficientQuota => 'Insufficient Credits / Quota',
        FailureType.notFound => 'Endpoint or Model Not Found (404)',
        FailureType.badRequest => 'Invalid Request (400)',
        FailureType.serverError => 'Provider Server Error',
        FailureType.networkUnreachable => 'Connection Unreachable',
        FailureType.timeout => 'Request Timed Out',
        FailureType.cancelled => 'Generation Stopped',
        FailureType.insecureUrl => 'Insecure HTTP Blocked',
        FailureType.parsingError => 'Response Parse Error',
        FailureType.unknown => 'Unexpected Error',
      };

  factory AppFailure.fromHttpStatus(int? statusCode, String? rawBody) {
    final cleaned = _extractErrorMessage(rawBody);
    switch (statusCode) {
      case 400:
        return AppFailure(
          type: FailureType.badRequest,
          statusCode: 400,
          message: cleaned ??
              'The provider rejected this request. Check model parameters or attachments.',
          details: rawBody,
        );
      case 401:
        return AppFailure(
          type: FailureType.unauthorized,
          statusCode: 401,
          message: cleaned ??
              'API key is missing, invalid, or revoked. Verify it in Provider Settings.',
          details: rawBody,
        );
      case 402:
        return AppFailure(
          type: FailureType.insufficientQuota,
          statusCode: 402,
          message: cleaned ??
              'Your provider account has insufficient balance or credits.',
          details: rawBody,
        );
      case 403:
        return AppFailure(
          type: FailureType.forbidden,
          statusCode: 403,
          message: cleaned ??
              'This API key does not have permission to access the selected model.',
          details: rawBody,
        );
      case 404:
        return AppFailure(
          type: FailureType.notFound,
          statusCode: 404,
          message: cleaned ??
              'Base URL or Model ID was not found on this provider.',
          details: rawBody,
        );
      case 429:
        final isQuota = (cleaned ?? '').toLowerCase().contains('quota') ||
            (cleaned ?? '').toLowerCase().contains('credit') ||
            (cleaned ?? '').toLowerCase().contains('billing');
        return AppFailure(
          type: isQuota ? FailureType.insufficientQuota : FailureType.rateLimited,
          statusCode: 429,
          message: cleaned ??
              'Too many requests or quota exhausted. Wait a moment or check your billing.',
          details: rawBody,
        );
      default:
        if (statusCode != null && statusCode >= 500) {
          return AppFailure(
            type: FailureType.serverError,
            statusCode: statusCode,
            message: cleaned ??
                'The AI provider encountered an internal error ($statusCode). Try again shortly.',
            details: rawBody,
          );
        }
        return AppFailure(
          type: FailureType.unknown,
          statusCode: statusCode,
          message: cleaned ?? 'HTTP error (${statusCode ?? 'unknown'}).',
          details: rawBody,
        );
    }
  }

  static String? _extractErrorMessage(String? body) {
    if (body == null || body.trim().isEmpty) return null;
    final trimmed = body.trim();
    // Look for common JSON error patterns without crashing on non-JSON
    final msgMatch = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(trimmed);
    if (msgMatch != null) {
      return msgMatch.group(1)?.replaceAll(r'\"', '"').replaceAll(r'\n', ' ');
    }
    final errMatch = RegExp(r'"error"\s*:\s*"([^"]+)"').firstMatch(trimmed);
    if (errMatch != null) {
      return errMatch.group(1);
    }
    if (trimmed.length <= 240 && !trimmed.startsWith('<!DOCTYPE')) {
      return trimmed;
    }
    return null;
  }

  @override
  String toString() => 'AppFailure($type, status=$statusCode): $message';
}
