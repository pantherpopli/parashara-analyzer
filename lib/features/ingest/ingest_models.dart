typedef JsonObject = Map<String, Object?>;

enum ExtractionStatus {
  extracted('extracted'),
  noExtractableText('no_extractable_text');

  const ExtractionStatus(this.wireValue);
  final String wireValue;
}

enum Decision { accepted, rejected, corrected }

enum VerificationStatus { pending, accepted, rejected, corrected }

enum VerifiedStatus { accepted, corrected }

final class SourceMetadata {
  const SourceMetadata._({
    required this.originalFilename,
    required this.mediaType,
    required this.sizeBytes,
    required this.uploadedAt,
  });

  factory SourceMetadata.fromJson(JsonObject json) => SourceMetadata._(
    originalFilename: _read<String>(json, 'original_filename'),
    mediaType: _literal(json, 'media_type', 'application/pdf'),
    sizeBytes: _integer(json, 'size_bytes', 1),
    uploadedAt: _timestamp(json, 'uploaded_at'),
  );

  final String originalFilename;
  final String mediaType;
  final int sizeBytes;
  final DateTime uploadedAt;
}

final class DocumentSummary {
  const DocumentSummary._({
    required this.documentId,
    required this.status,
    required this.source,
    required this.pageCount,
  });

  factory DocumentSummary.fromJson(JsonObject json) => DocumentSummary._(
    documentId: _uuid(json, 'document_id', 4),
    status: _enum(
      json,
      'status',
      ExtractionStatus.values,
      wireValue: (status) => status.wireValue,
    ),
    source: SourceMetadata.fromJson(_read<JsonObject>(json, 'source')),
    pageCount: _integer(json, 'page_count', 1),
  );

  final String documentId;
  final ExtractionStatus status;
  final SourceMetadata source;
  final int pageCount;
}

List<DocumentSummary> decodeLibrary(JsonObject json) =>
    _list(json, 'documents', DocumentSummary.fromJson);

final class ExtractedPage {
  const ExtractedPage._({required this.pageNumber, required this.text});

  factory ExtractedPage.fromJson(JsonObject json) => ExtractedPage._(
    pageNumber: _integer(json, 'page_number', 1),
    text: _read<String>(json, 'text'),
  );

  final int pageNumber;
  final String text;
}

final class DocumentText {
  const DocumentText._({
    required this.documentId,
    required this.status,
    required this.pages,
  });

  factory DocumentText.fromJson(JsonObject json) => DocumentText._(
    documentId: _uuid(json, 'document_id', 4),
    status: _enum(
      json,
      'status',
      ExtractionStatus.values,
      wireValue: (status) => status.wireValue,
    ),
    pages: _list(json, 'pages', ExtractedPage.fromJson),
  );

  final String documentId;
  final ExtractionStatus status;
  final List<ExtractedPage> pages;
}

final class VerificationDecision {
  const VerificationDecision._({
    required this.decisionId,
    required this.candidateId,
    required this.requestId,
    required this.decision,
    required this.correctedValue,
    required this.reason,
    required this.timestamp,
    required this.version,
  });

  factory VerificationDecision.fromJson(JsonObject json) =>
      VerificationDecision._(
        decisionId: _uuid(json, 'decision_id', 4),
        candidateId: _uuid(json, 'candidate_id', 5),
        requestId: _uuid(json, 'request_id', 4),
        decision: _enum(json, 'decision', Decision.values),
        correctedValue: _optional<String>(json, 'corrected_value'),
        reason: _optional<String>(json, 'reason'),
        timestamp: _timestamp(json, 'timestamp'),
        version: _integer(json, 'version', 1),
      );

  final String decisionId;
  final String candidateId;
  final String requestId;
  final Decision decision;
  final String? correctedValue;
  final String? reason;
  final DateTime timestamp;
  final int version;
}

final class Candidate {
  const Candidate._({
    required this.candidateId,
    required this.sourceDocumentId,
    required this.sourcePageNumber,
    required this.fieldType,
    required this.rawValue,
    required this.verificationStatus,
    required this.version,
    required this.history,
  });

  factory Candidate.fromJson(JsonObject json) => Candidate._(
    candidateId: _uuid(json, 'candidate_id', 5),
    sourceDocumentId: _uuid(json, 'source_document_id', 4),
    sourcePageNumber: _integer(json, 'source_page_number', 1),
    fieldType: _literal(json, 'field_type', 'generic_text'),
    rawValue: _read<String>(json, 'raw_value'),
    verificationStatus: _enum(
      json,
      'verification_status',
      VerificationStatus.values,
    ),
    version: _integer(json, 'version', 0),
    history: json['history'] == null
        ? null
        : _list(json, 'history', VerificationDecision.fromJson),
  );

  final String candidateId;
  final String sourceDocumentId;
  final int sourcePageNumber;
  final String fieldType;
  final String rawValue;
  final VerificationStatus verificationStatus;
  final int version;
  final List<VerificationDecision>? history;
}

final class CandidateList {
  const CandidateList._({
    required this.documentId,
    required this.extractionStatus,
    required this.candidates,
  });

  factory CandidateList.fromJson(JsonObject json) => CandidateList._(
    documentId: _uuid(json, 'document_id', 4),
    extractionStatus: _enum(
      json,
      'extraction_status',
      ExtractionStatus.values,
      wireValue: (status) => status.wireValue,
    ),
    candidates: _list(json, 'candidates', Candidate.fromJson),
  );

  final String documentId;
  final ExtractionStatus extractionStatus;
  final List<Candidate> candidates;
}

final class VerifiedValue {
  const VerifiedValue._({
    required this.candidateId,
    required this.sourceDocumentId,
    required this.sourcePageNumber,
    required this.decisionId,
    required this.version,
    required this.status,
    required this.value,
  });

  factory VerifiedValue.fromJson(JsonObject json) => VerifiedValue._(
    candidateId: _uuid(json, 'candidate_id', 5),
    sourceDocumentId: _uuid(json, 'source_document_id', 4),
    sourcePageNumber: _integer(json, 'source_page_number', 1),
    decisionId: _uuid(json, 'decision_id', 4),
    version: _integer(json, 'version', 1),
    status: _enum(json, 'status', VerifiedStatus.values),
    value: _read<String>(json, 'value'),
  );

  final String candidateId;
  final String sourceDocumentId;
  final int sourcePageNumber;
  final String decisionId;
  final int version;
  final VerifiedStatus status;
  final String value;
}

final class VerifiedText {
  const VerifiedText._({required this.documentId, required this.verified});

  factory VerifiedText.fromJson(JsonObject json) => VerifiedText._(
    documentId: _uuid(json, 'document_id', 4),
    verified: _list(json, 'verified', VerifiedValue.fromJson),
  );

  final String documentId;
  final List<VerifiedValue> verified;
}

final class BackendHealth {
  const BackendHealth._({
    required this.status,
    required this.service,
    required this.version,
    required this.astrologyEngine,
  });

  factory BackendHealth.fromJson(JsonObject json) => BackendHealth._(
    status: _read<String>(json, 'status'),
    service: _read<String>(json, 'service'),
    version: _read<String>(json, 'version'),
    astrologyEngine: _read<String>(json, 'astrology_engine'),
  );

  final String status;
  final String service;
  final String version;
  final String astrologyEngine;
}

final class ApiError {
  const ApiError._({
    required this.code,
    required this.message,
    required this.details,
  });

  factory ApiError.fromJson(JsonObject json) => ApiError._(
    code: _read<String>(json, 'code'),
    message: _read<String>(json, 'message'),
    details: _optionalDetails(json),
  );

  final String code;
  final String message;
  final JsonObject? details;
}

final class VerificationSubmission {
  VerificationSubmission({
    required this.candidateId,
    required this.requestId,
    required this.expectedVersion,
    required this.decision,
    this.correctedValue,
    this.reason,
  }) {
    if (!isCanonicalUuid(candidateId, 5) || !isCanonicalUuid(requestId, 4)) {
      throw ArgumentError('Supply a candidate UUIDv5 and a request UUIDv4.');
    }
    if (expectedVersion < 0) {
      throw ArgumentError('Expected version must be nonnegative.');
    }
  }

  final String candidateId;
  final String requestId;
  final int expectedVersion;
  final Decision decision;
  final String? correctedValue;
  final String? reason;

  JsonObject toJson() => {
    'candidate_id': candidateId,
    'request_id': requestId,
    'expected_version': expectedVersion,
    'decision': decision.name,
    if (correctedValue != null) 'corrected_value': correctedValue,
    if (reason != null) 'reason': reason,
  };
}

bool isCanonicalUuid(String value, int version) => RegExp(
  '^[0-9a-f]{8}-[0-9a-f]{4}-$version[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\$',
).hasMatch(value);

T _read<T>(JsonObject json, String key) {
  final value = json[key];
  if (value is T) return value;
  throw FormatException('Invalid field: $key');
}

T? _optional<T>(JsonObject json, String key) =>
    json[key] == null ? null : _read<T>(json, key);

int _integer(JsonObject json, String key, int minimum) {
  final value = _read<int>(json, key);
  if (value >= minimum) return value;
  throw FormatException('Invalid field: $key');
}

String _literal(JsonObject json, String key, String expected) {
  if (json[key] == expected) return expected;
  throw FormatException('Invalid field: $key');
}

String _uuid(JsonObject json, String key, int version) {
  final value = _read<String>(json, key);
  if (isCanonicalUuid(value, version)) return value;
  throw FormatException('Invalid field: $key');
}

DateTime _timestamp(JsonObject json, String key) {
  final value = DateTime.tryParse(_read<String>(json, key));
  if (value != null && value.isUtc) return value;
  throw FormatException('Invalid field: $key');
}

T _enum<T extends Enum>(
  JsonObject json,
  String key,
  List<T> values, {
  String Function(T)? wireValue,
}) {
  final raw = _read<String>(json, key);
  for (final value in values) {
    if ((wireValue?.call(value) ?? value.name) == raw) return value;
  }
  throw FormatException('Invalid field: $key');
}

List<T> _list<T>(JsonObject json, String key, T Function(JsonObject) decode) =>
    List.unmodifiable(
      _read<List<Object?>>(json, key).map((item) {
        if (item is JsonObject) return decode(item);
        throw FormatException('Invalid item in field: $key');
      }),
    );

JsonObject? _optionalDetails(JsonObject json) {
  final details = _optional<JsonObject>(json, 'details');
  return details == null ? null : _freezeJson(details) as JsonObject;
}

Object? _freezeJson(Object? value) => switch (value) {
  JsonObject() => Map<String, Object?>.unmodifiable(
    value.map((key, item) => MapEntry(key, _freezeJson(item))),
  ),
  List<Object?>() => List<Object?>.unmodifiable(value.map(_freezeJson)),
  _ => value,
};

final class FieldSheet {
  FieldSheet.fromJson(JsonObject json)
    : documentId = _uuid(json, 'document_id', 4),
      revision = _integer(json, 'revision', 0),
      fields = _list(json, 'fields', MappedField.fromJson);
  final String documentId;
  final int revision;
  final List<MappedField> fields;
}

final class MappedField {
  MappedField.fromJson(JsonObject json)
    : selection = Map.unmodifiable(_read<JsonObject>(json, 'selection')),
      value = _read<String>(json, 'value'),
      page = _integer(json, 'page', 1) {
    _integer(selection, 'row', 1);
    _read<String>(selection, 'field');
    _uuid(selection, 'decision_id', 4);
    _uuid(selection, 'candidate_id', 5);
  }
  final JsonObject selection;
  final int page;
  final String value;
}
