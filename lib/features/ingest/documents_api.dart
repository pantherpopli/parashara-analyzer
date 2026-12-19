import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/config/backend_config.dart';
import 'ingest_models.dart';

sealed class DocumentsApiException implements Exception {
  const DocumentsApiException();
}

final class ApiHttpFailure extends DocumentsApiException {
  const ApiHttpFailure(this.statusCode, this.error);

  final int statusCode;
  final ApiError? error;

  @override
  String toString() => 'Backend returned HTTP $statusCode.';
}

enum TransportFailureKind { timeout, connection }

final class ApiTransportFailure extends DocumentsApiException {
  const ApiTransportFailure(this.kind);

  final TransportFailureKind kind;

  @override
  String toString() => switch (kind) {
    TransportFailureKind.timeout => 'Backend request timed out.',
    TransportFailureKind.connection => 'Backend connection failed.',
  };
}

final class ApiResponseFailure extends DocumentsApiException {
  const ApiResponseFailure();

  @override
  String toString() => 'Backend returned an invalid response.';
}

final class UploadSizeFailure extends DocumentsApiException {
  const UploadSizeFailure();

  @override
  String toString() => 'Choose a nonempty PDF no larger than 50 MiB.';
}

final class VerificationResult {
  const VerificationResult({required this.decision, required this.created});

  final VerificationDecision decision;
  final bool created;
}

/// The caller owns the injected client and closes it when finished.
///
/// The timeout covers sending the request and reading the response. A timeout
/// requests cancellation on transports that support abortable requests. The
/// server may already have applied the operation. Requests are never retried
/// automatically.
final class DocumentsApi {
  DocumentsApi({
    required this._config,
    required this._client,
    this.timeout = const Duration(seconds: 30),
    this.uploadTimeout = const Duration(minutes: 3),
  });

  static const maxPdfBytes = 50 * 1024 * 1024;

  final BackendConfig _config;
  final http.Client _client;
  final Duration timeout;
  final Duration uploadTimeout;

  /// [filename] is a display name supplied by the caller, not a local path.
  /// [openRead] is called only after [length] passes the preflight size check.
  Future<DocumentSummary> upload({
    required String filename,
    required int length,
    required Stream<List<int>> Function() openRead,
  }) async {
    if (length <= 0 || length > maxPdfBytes) throw const UploadSizeFailure();
    final abort = Completer<void>();
    final request = http.AbortableMultipartRequest(
      'POST',
      _config.apiUri(['documents', 'upload']),
      abortTrigger: abort.future,
    );
    request.files.add(
      http.MultipartFile(
        'file',
        _pdfStream(openRead, length),
        length,
        filename: filename,
      ),
    );
    final response = await _send(request, abort, uploadTimeout);
    return _decode(response, {201}, DocumentSummary.fromJson);
  }

  Future<BackendHealth> health() async =>
      _decode(await _request('GET', ['health']), {200}, BackendHealth.fromJson);

  Future<List<DocumentSummary>> listDocuments(int offset) async => _decode(
    await _request(
      'GET',
      ['documents'],
      query: {'offset': '$offset', 'limit': '21'},
    ),
    {200},
    decodeLibrary,
  );

  Future<FieldSheet> fields(String id, [JsonObject? change]) async {
    final result = _decode(
      await _request(
        change == null ? 'GET' : 'PUT',
        _documentPath(id, 'fields'),
        body: change,
      ),
      {200},
      FieldSheet.fromJson,
    );
    if (result.documentId != id) throw const ApiResponseFailure();
    return result;
  }

  Future<DocumentSummary> getDocument(String id) async => _decode(
    await _request('GET', _documentPath(id)),
    {200},
    DocumentSummary.fromJson,
  );

  Future<DocumentText> getText(String id) async => _decode(
    await _request('GET', _documentPath(id, 'text')),
    {200},
    DocumentText.fromJson,
  );

  Future<CandidateList> getCandidates(
    String id, {
    bool includeHistory = false,
  }) async => _decode(
    await _request(
      'GET',
      _documentPath(id, 'candidates'),
      query: includeHistory ? {'include_history': 'true'} : null,
    ),
    {200},
    CandidateList.fromJson,
  );

  Future<VerificationResult> verify(
    String id,
    VerificationSubmission submission,
  ) async {
    final response = await _request(
      'POST',
      _documentPath(id, 'verify'),
      body: submission.toJson(),
    );
    return VerificationResult(
      decision: _decode(response, {200, 201}, VerificationDecision.fromJson),
      created: response.statusCode == 201,
    );
  }

  Future<VerifiedText> getVerified(String id) async => _decode(
    await _request('GET', _documentPath(id, 'verified')),
    {200},
    VerifiedText.fromJson,
  );

  List<String> _documentPath(String id, [String? suffix]) {
    if (!isCanonicalUuid(id, 4)) {
      throw ArgumentError('Supply a canonical document UUIDv4.');
    }
    return ['documents', id, ?suffix];
  }

  Future<http.Response> _request(
    String method,
    List<String> segments, {
    JsonObject? body,
    Map<String, String>? query,
  }) {
    final abort = Completer<void>();
    final request = http.AbortableRequest(
      method,
      _config.apiUri(segments, query: query),
      abortTrigger: abort.future,
    );
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    return _send(request, abort, timeout);
  }

  Future<http.Response> _send(
    http.BaseRequest request,
    Completer<void> abort,
    Duration deadline,
  ) async {
    request.followRedirects = false;
    request.headers['Accept'] = 'application/json';
    try {
      return await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            deadline,
            onTimeout: () {
              abort.complete();
              throw const ApiTransportFailure(TransportFailureKind.timeout);
            },
          );
    } on TimeoutException {
      throw const ApiTransportFailure(TransportFailureKind.timeout);
    } on http.ClientException {
      throw const ApiTransportFailure(TransportFailureKind.connection);
    } on IOException {
      throw const ApiTransportFailure(TransportFailureKind.connection);
    }
  }

  T _decode<T>(
    http.Response response,
    Set<int> successCodes,
    T Function(JsonObject) fromJson,
  ) {
    if (!successCodes.contains(response.statusCode)) {
      ApiError? error;
      if (response.statusCode >= 400) {
        try {
          error = ApiError.fromJson(_jsonObject(response));
        } on FormatException {
          // Keep the HTTP status even when an intermediary sends a non-API body.
        }
      }
      throw ApiHttpFailure(response.statusCode, error);
    }
    try {
      return fromJson(_jsonObject(response));
    } on FormatException {
      throw const ApiResponseFailure();
    }
  }

  JsonObject _jsonObject(http.Response response) {
    final value = jsonDecode(utf8.decode(response.bodyBytes));
    if (value is JsonObject) return value;
    throw const FormatException('Expected a JSON object.');
  }

  Stream<List<int>> _pdfStream(
    Stream<List<int>> Function() openRead,
    int length,
  ) async* {
    var remaining = length;
    await for (final chunk in openRead()) {
      remaining -= chunk.length;
      if (remaining < 0) throw const UploadSizeFailure();
      yield chunk;
    }
    if (remaining != 0) throw const UploadSizeFailure();
  }
}
