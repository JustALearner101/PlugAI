import 'package:plugai/core/errors/app_failure.dart';

/// Enforces HTTPS for all public hosts while permitting cleartext HTTP
/// exclusively for local / RFC1918 LAN servers (Ollama, LM Studio, vLLM).
class UrlSecurity {
  UrlSecurity._();

  static Uri validateAndNormalizeBaseUrl(String rawUrl) {
    final trimmed = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const AppFailure(
        type: FailureType.badRequest,
        message: 'Invalid Base URL. Include scheme and host (e.g. https://openrouter.ai/api/v1).',
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') {
      return uri;
    }

    if (scheme == 'http') {
      if (isLocalOrPrivateHost(uri.host)) {
        return uri;
      }
      throw const AppFailure(
        type: FailureType.insecureUrl,
        message:
            'Cleartext HTTP is only allowed for local/LAN addresses (localhost, 192.168.x.x, 10.x.x.x, 172.16-31.x.x, .local). Use HTTPS for public providers.',
      );
    }

    throw AppFailure(
      type: FailureType.badRequest,
      message: 'Unsupported URL scheme "$scheme". Use https:// (or http:// for local LAN).',
    );
  }

  static bool isLocalOrPrivateHost(String host) {
    final lower = host.toLowerCase();
    if (lower == 'localhost' ||
        lower == '127.0.0.1' ||
        lower == '::1' ||
        lower == '0.0.0.0' ||
        lower == '10.0.2.2' ||
        lower.endsWith('.local') ||
        lower.endsWith('.lan') ||
        lower.endsWith('.internal')) {
      return true;
    }

    final parts = lower.split('.');
    if (parts.length == 4) {
      final octets = parts.map(int.tryParse).toList();
      if (octets.every((o) => o != null && o >= 0 && o <= 255)) {
        final a = octets[0]!;
        final b = octets[1]!;
        // 10.0.0.0/8
        if (a == 10) return true;
        // 192.168.0.0/16
        if (a == 192 && b == 168) return true;
        // 172.16.0.0/12
        if (a == 172 && b >= 16 && b <= 31) return true;
        // 127.0.0.0/8
        if (a == 127) return true;
        // 100.64.0.0/10 (Tailscale / CGNAT)
        if (a == 100 && b >= 64 && b <= 127) return true;
      }
    }
    return false;
  }
}
