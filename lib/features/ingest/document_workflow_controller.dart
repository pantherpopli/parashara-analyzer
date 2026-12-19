import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import 'documents_api.dart';
import 'ingest_models.dart';
import 'pdf_picker.dart';

enum ImportOperation {
  picking,
  uploading,
  extracting,
  loadingPages,
  checkingConnection,
}

final class DocumentWorkflowController extends ChangeNotifier {
  DocumentWorkflowController({
    required this._api,
    required this._picker,
    required this.backendOrigin,
    this.configurationError,
    String Function()? newRequestId,
  }) : _newRequestId = newRequestId ?? const Uuid().v4;

  final DocumentsApi? _api;
  final PdfPicker _picker;
  final String Function() _newRequestId;
  final Uri? backendOrigin;
  final String? configurationError;
  SelectedPdf? _selected;
  DocumentSummary? _document;
  DocumentText? _text;
  ImportOperation? _operation;
  String? _error;
  bool _connected = false;
  bool _uploadUncertain = false;
  bool _disposed = false;
  double _progress = 0;
  int _uploadSequence = 0;
  int _reviewSequence = 0;
  CandidateList? _candidates;
  VerifiedText? _verified;
  bool _reviewLoading = false;
  bool _submitting = false;
  String? _candidateError;
  String? _verifiedError;
  String? _decisionMessage;
  VerificationSubmission? _pendingDecision;
  VerificationSubmission? _reviewDraft;

  SelectedPdf? get selected => _selected;
  DocumentSummary? get document => _document;
  DocumentText? get text => _text;
  ImportOperation? get operation => _operation;
  String? get error => _error;
  bool get connected => _connected;
  bool get uploadUncertain => _uploadUncertain;
  double get progress => _progress;
  CandidateList? get candidates => _candidates;
  VerifiedText? get verified => _verified;
  bool get reviewLoading => _reviewLoading;
  bool get submitting => _submitting;
  String? get candidateError => _candidateError;
  String? get verifiedError => _verifiedError;
  String? get decisionMessage => _decisionMessage;
  VerificationSubmission? get pendingDecision => _pendingDecision;
  VerificationSubmission? get reviewDraft => _reviewDraft;
  bool get documentLocked => _pendingDecision != null || _submitting;

  Future<void> pick() => _run(ImportOperation.picking, () async {
    final file = await _picker();
    if (file == null) return;
    if (file.size <= 0 || file.size > DocumentsApi.maxPdfBytes) {
      _error = 'Choose a nonempty PDF no larger than 50 MiB.';
      return;
    }
    _selected = file;
    _uploadUncertain = false;
  }, onFailure: (_) => 'Could not open the selected PDF. Choose it again.');

  Future<void> upload() async {
    final api = _api;
    final file = _selected;
    if (api == null || file == null || _operation != null || documentLocked) {
      return;
    }
    _progress = 0;
    _uploadUncertain = false;
    final sequence = ++_uploadSequence;
    await _run(
      ImportOperation.uploading,
      () async {
        final summary = await api.upload(
          filename: file.name,
          length: file.size,
          openRead: () => _track(file, sequence),
        );
        if (_disposed) return;
        _resetReview();
        _document = summary;
        _selected = null;
        _text = null;
        _setOperation(ImportOperation.loadingPages);
        _text = await api.getText(summary.documentId);
      },
      onFailure: (failure) {
        if (_operation != ImportOperation.loadingPages &&
            (failure is ApiTransportFailure ||
                failure is ApiResponseFailure ||
                (failure is ApiHttpFailure && failure.statusCode >= 500))) {
          _uploadUncertain = true;
          return 'Upload outcome is unknown. Uploading again may create a second record.';
        }
        return _message(failure);
      },
    );
  }

  Stream<List<int>> _track(SelectedPdf file, int sequence) async* {
    var sent = 0;
    await for (final chunk in file.openRead()) {
      yield chunk;
      sent += chunk.length;
      if (_disposed ||
          sequence != _uploadSequence ||
          _operation != ImportOperation.uploading) {
        continue;
      }
      _progress = (sent / file.size).clamp(0.0, 1.0);
      if (sent >= file.size) {
        _setOperation(ImportOperation.extracting);
      } else {
        _notify();
      }
    }
  }

  Future<List<DocumentSummary>> library(int offset) => _api!.listDocuments(offset);

  Future<FieldSheet> fields(String id, [JsonObject? change]) {
    if (id != _document?.documentId || documentLocked || _operation != null) {
      throw const ApiResponseFailure();
    }
    return _api!.fields(id, change);
  }

  Future<void> reopen(DocumentSummary summary) async {
    final api = _api;
    if (api == null || documentLocked || _operation != null) return;
    await _run(ImportOperation.loadingPages, () async {
      final text = await api.getText(summary.documentId);
      if (text.documentId != summary.documentId ||
          text.status != summary.status ||
          text.pages.length != summary.pageCount) {
        throw const ApiResponseFailure();
      }
      _resetReview();
      _selected = null;
      _uploadUncertain = false;
      _document = summary;
      _text = text;
    });
  }

  Future<void> loadPages() async {
    final api = _api;
    final summary = _document;
    if (api == null || summary == null) return;
    await _run(ImportOperation.loadingPages, () async {
      _text = await api.getText(summary.documentId);
    });
  }

  Future<void> checkConnection() async {
    final api = _api;
    if (api == null || _operation != null) return;
    _connected = false;
    await _run(
      ImportOperation.checkingConnection,
      () async {
        final health = await api.health();
        if (health.status == 'ok' && health.service == 'parashara-analyzer') {
          _connected = true;
        } else {
          _error = 'The configured server did not report a healthy Parashara Analyzer backend.';
        }
      },
      onFailure: (failure) =>
          failure is ApiHttpFailure && failure.statusCode == 404
          ? 'The configured server does not expose the health endpoint.'
          : _message(failure),
    );
  }

  void clear() {
    if (_operation != null || documentLocked) return;
    _resetReview();
    _selected = null;
    _document = null;
    _text = null;
    _error = null;
    _uploadUncertain = false;
    _notify();
  }

  void _resetReview() {
    _reviewSequence++;
    _candidates = null;
    _verified = null;
    _reviewLoading = false;
    _candidateError = null;
    _verifiedError = null;
    _decisionMessage = null;
    _reviewDraft = null;
  }

  Future<void> loadReview({bool includeHistory = false}) async {
    final api = _api;
    final id = _document?.documentId;
    if (api == null || id == null || _reviewLoading || _disposed) return;
    final sequence = ++_reviewSequence;
    _reviewLoading = true;
    _candidateError = null;
    _verifiedError = null;
    _notify();

    bool isCurrent() => !_disposed && sequence == _reviewSequence;

    await Future.wait([
      () async {
        try {
          final result = await api.getCandidates(
            id,
            includeHistory: includeHistory,
          );
          if (result.documentId != id ||
              result.candidates.any(
                (candidate) => candidate.sourceDocumentId != id,
              )) {
            throw const ApiResponseFailure();
          }
          if (isCurrent()) _candidates = result;
        } on DocumentsApiException catch (failure) {
          if (isCurrent()) _candidateError = _reviewError(failure);
        }
      }(),
      () async {
        try {
          final result = await api.getVerified(id);
          if (result.documentId != id ||
              result.verified.any((value) => value.sourceDocumentId != id)) {
            throw const ApiResponseFailure();
          }
          if (isCurrent()) _verified = result;
        } on DocumentsApiException catch (failure) {
          if (isCurrent()) _verifiedError = _reviewError(failure);
        }
      }(),
    ]);
    if (isCurrent()) {
      _reviewLoading = false;
      _notify();
    }
  }

  Future<void> submitDecision(
    Candidate candidate,
    Decision decision, {
    String? correctedValue,
    String? reason,
  }) async {
    if (documentLocked ||
        _reviewLoading ||
        _candidateError != null ||
        _operation != null ||
        _document?.documentId != candidate.sourceDocumentId ||
        !(_candidates?.candidates.contains(candidate) ?? false)) {
      return;
    }
    final validation = validateReviewInput(decision, correctedValue, reason);
    if (validation != null) {
      _decisionMessage = validation;
      _notify();
      return;
    }
    _reviewDraft = null;
    _pendingDecision = VerificationSubmission(
      candidateId: candidate.candidateId,
      requestId: _newRequestId(),
      expectedVersion: candidate.version,
      decision: decision,
      correctedValue: correctedValue,
      reason: reason,
    );
    await retryDecision();
  }

  Future<void> retryDecision() async {
    final api = _api;
    final id = _document?.documentId;
    final command = _pendingDecision;
    if (api == null ||
        id == null ||
        command == null ||
        _submitting ||
        _reviewLoading ||
        _operation != null ||
        _disposed) {
      return;
    }
    _submitting = true;
    _decisionMessage = null;
    _notify();
    var refresh = false;
    try {
      final result = await api.verify(id, command);
      if (result.decision.requestId != command.requestId ||
          result.decision.candidateId != command.candidateId) {
        throw const ApiResponseFailure();
      }
      _pendingDecision = null;
      _decisionMessage = 'Decision recorded.';
      refresh = true;
    } on DocumentsApiException catch (failure) {
      if (failure is ApiTransportFailure ||
          failure is ApiResponseFailure ||
          (failure is ApiHttpFailure && failure.statusCode >= 500)) {
        _decisionMessage = 'The decision outcome is unknown. Retry the same decision to confirm it.';
      } else {
        _pendingDecision = null;
        _reviewDraft = command;
        _decisionMessage = _reviewError(failure);
        refresh =
            failure is ApiHttpFailure &&
            (failure.statusCode == 404 ||
                failure.error?.code == 'stale_verification_version' ||
                failure.error?.code == 'idempotency_conflict');
      }
    } finally {
      if (refresh) {
        await loadReview(
          includeHistory:
              _candidates?.candidates.any((c) => c.history != null) ?? false,
        );
      }
      _submitting = false;
      _notify();
    }
  }

  void discardPendingDecision() {
    if (_submitting || _pendingDecision == null) return;
    _pendingDecision = null;
    _decisionMessage =
        'Retry discarded. Refresh review to check the server state.';
    _candidateError = 'Refresh candidates before making another decision.';
    _notify();
  }

  String _reviewError(DocumentsApiException failure) => switch (failure) {
    ApiHttpFailure(error: ApiError(code: 'stale_verification_version')) => 'This candidate changed. Review its current status before submitting again.',
    ApiHttpFailure(error: ApiError(code: 'idempotency_conflict')) => 'The server already used that request ID. Review the current candidate before submitting again.',
    ApiHttpFailure(error: ApiError(code: 'verification_history_limit')) =>
      'This decision would exceed the document history limit.',
    ApiHttpFailure(error: ApiError(code: 'no_verification_candidates')) =>
      'This document has no candidates to review.',
    ApiHttpFailure(statusCode: 404) => 'The document or candidate is unavailable. Refresh review or import the PDF again.',
    ApiHttpFailure(statusCode: 413) => 'The verification request is too large.',
    ApiHttpFailure(statusCode: 415) =>
      'The backend rejected the verification request format.',
    ApiHttpFailure(statusCode: 422) =>
      'The backend rejected the decision fields. Review your input.',
    _ => _message(failure),
  };

  Future<void> _run(
    ImportOperation operation,
    Future<void> Function() action, {
    String Function(Object)? onFailure,
  }) async {
    if (_operation != null || _disposed) return;
    _error = null;
    _setOperation(operation);
    try {
      await action();
    } on Exception catch (failure) {
      _error = (onFailure ?? _message)(failure);
    } finally {
      _setOperation(null);
    }
  }

  String _message(Object failure) => switch (failure) {
    ApiHttpFailure(statusCode: 404) =>
      'The document is no longer available. Import the PDF again.',
    ApiHttpFailure(statusCode: 413) ||
    UploadSizeFailure() => 'Choose a PDF no larger than 50 MiB.',
    ApiHttpFailure(statusCode: 415) =>
      'The server could not identify this file as a PDF.',
    ApiHttpFailure(statusCode: 422) =>
      'The server could not process this PDF. Choose a valid, unencrypted PDF.',
    ApiTransportFailure(kind: TransportFailureKind.timeout) =>
      'The backend took too long to respond. Try again.',
    ApiTransportFailure() =>
      'Could not connect to the backend. Check the server and address.',
    ApiResponseFailure() => 'The backend returned an invalid response.',
    _ => 'The request failed. Try again.',
  };

  void _setOperation(ImportOperation? value) {
    _operation = value;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String? validateReviewInput(
  Decision decision,
  String? correction,
  String? reason,
) {
  if (decision == Decision.corrected &&
      (correction == null || correction.trim().isEmpty)) {
    return 'Enter a nonblank correction.';
  }
  if (decision != Decision.corrected && correction != null) {
    return 'Only a correction can include replacement text.';
  }
  if (correction != null && utf8.encode(correction).length > 8 * 1024 * 1024) {
    return 'Corrections must be 8 MiB or smaller in UTF-8.';
  }
  if (reason != null && reason.runes.length > 500) {
    return 'Reasons must be 500 characters or fewer.';
  }
  return null;
}

final class DocumentWorkflowScope
    extends InheritedNotifier<DocumentWorkflowController> {
  const DocumentWorkflowScope({
    super.key,
    required DocumentWorkflowController controller,
    required super.child,
  }) : super(notifier: controller);

  static DocumentWorkflowController of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DocumentWorkflowScope>()!
      .notifier!;
}
