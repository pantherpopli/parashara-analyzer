import 'package:flutter/foundation.dart';

final class BackendConfig {
  const BackendConfig._(this.origin);

  factory BackendConfig.fromEnvironment() => BackendConfig.parse(
    const String.fromEnvironment('BACKEND_BASE_URL'),
    allowDevelopmentHttp: kDebugMode,
  );

  factory BackendConfig.parse(
    String value, {
    bool allowDevelopmentHttp = false,
  }) {
    if (value.isEmpty) {
      throw const FormatException(
        'Set --dart-define=BACKEND_BASE_URL=http://127.0.0.1:8000 for local debug development.',
      );
    }
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !RegExp(
          r'^https?://(?:\[[a-f0-9:.]+\]|[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*)(?::[0-9]+)?/?$',
          caseSensitive: false,
        ).hasMatch(value) ||
        uri.port < 1 ||
        uri.port > 65535) {
      throw const FormatException(
        'Use an HTTP or HTTPS origin with a valid host and optional port. '
        'Omit credentials, paths, queries and fragments.',
      );
    }
    const developmentHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};
    if (uri.scheme == 'http' &&
        (!allowDevelopmentHttp || !developmentHosts.contains(uri.host))) {
      throw const FormatException(
        'Use HTTPS, or use localhost, 127.0.0.1, [::1] or 10.0.2.2 in a debug build.',
      );
    }
    return BackendConfig._(Uri.parse(uri.origin));
  }

  final Uri origin;

  Uri apiUri(List<String> segments, {Map<String, String>? query}) =>
      origin.replace(
        pathSegments: ['api', 'v1', ...segments],
        queryParameters: query,
      );
}
