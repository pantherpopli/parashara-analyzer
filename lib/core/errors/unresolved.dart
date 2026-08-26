/// Explicit unresolved states. Missing information must never be guessed.
enum UnresolvedReason { notImplemented, missingData, pendingVerification }

extension UnresolvedReasonLabel on UnresolvedReason {
  String get label {
    switch (this) {
      case UnresolvedReason.notImplemented:
        return 'Not implemented';
      case UnresolvedReason.missingData:
        return 'Missing data';
      case UnresolvedReason.pendingVerification:
        return 'Pending verification';
    }
  }
}
