import 'package:flutter/material.dart';

import '../../shared/widgets/app_shell.dart';
import 'document_workflow_controller.dart';
import 'ingest_models.dart';
import 'source_field_editor.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  String? _requestedDocumentId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final workflow = DocumentWorkflowScope.of(context);
    final document = workflow.document;
    final id = document?.documentId;
    if (id == _requestedDocumentId) return;
    _requestedDocumentId = id;
    if (document == null ||
        document.status == ExtractionStatus.noExtractableText ||
        workflow.candidates != null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && workflow.document?.documentId == id) {
        workflow.loadReview();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final workflow = DocumentWorkflowScope.of(context);
    final document = workflow.document;
    if (document == null) {
      return Center(
        child: FilledButton(
          onPressed: () => AppShell.openImport(context),
          child: const Text('Choose a PDF in Import Report'),
        ),
      );
    }

    final noText = document.status == ExtractionStatus.noExtractableText;
    final hasHistory =
        workflow.candidates?.candidates.any((item) => item.history != null) ??
        false;
    final busy = workflow.reviewLoading || workflow.submitting;
    final actionEnabled =
        !busy &&
        !workflow.documentLocked &&
        workflow.candidateError == null &&
        workflow.operation == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current document: ${document.source.originalFilename}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (!noText)
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: busy
                          ? null
                          : () =>
                                workflow.loadReview(includeHistory: hasHistory),
                      child: const Text('Refresh review'),
                    ),
                    if (!hasHistory &&
                        (workflow.candidates?.candidates.isNotEmpty ?? false))
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => workflow.loadReview(includeHistory: true),
                        child: const Text('Load decision history'),
                      ),
                  ],
                ),
              if (workflow.decisionMessage case final message?)
                Semantics(liveRegion: true, child: Text(message)),
              if (workflow.pendingDecision != null)
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: busy || workflow.operation != null
                          ? null
                          : workflow.retryDecision,
                      child: const Text('Retry same decision'),
                    ),
                    TextButton(
                      onPressed: workflow.submitting
                          ? null
                          : () => _discard(workflow),
                      child: const Text('Discard retry'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (busy)
          LinearProgressIndicator(
            semanticsLabel: workflow.submitting
                ? 'Saving decision'
                : 'Loading review',
          ),
        if (noText)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('This PDF contains no extractable text to review.'),
          )
        else
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final candidates = _candidatePane(workflow, actionEnabled);
                final verified = _verifiedPane(workflow);
                if (constraints.maxWidth >= 780) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: candidates),
                      const VerticalDivider(width: 1),
                      Expanded(child: verified),
                    ],
                  );
                }
                return DefaultTabController(
                  length: 2,
                  child: Column(
                    children: [
                      const TabBar(
                        tabs: [
                          Tab(text: 'Candidates'),
                          Tab(text: 'Verified'),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(children: [candidates, verified]),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _candidatePane(
    DocumentWorkflowController workflow,
    bool actionEnabled,
  ) {
    final entries = workflow.candidates?.candidates ?? const <Candidate>[];
    return ListView.builder(
      key: const PageStorageKey('review-candidates'),
      padding: const EdgeInsets.all(16),
      itemCount: 1 + entries.length,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _PaneHeading(
            title: 'Extracted candidates',
            message:
                workflow.candidateError ??
                (entries.isEmpty && !workflow.reviewLoading
                    ? 'No candidates to review.'
                    : null),
          );
        }
        final candidate = entries[index - 1];
        final draft = workflow.reviewDraft;
        return Card(
          child: ExpansionTile(
            key: PageStorageKey(candidate.candidateId),
            title: Text('Page ${candidate.sourcePageNumber}'),
            subtitle: Text(reviewStatus(candidate.verificationStatus)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Original extracted text'),
              SelectionArea(child: Text(candidate.rawValue)),
              Wrap(
                spacing: 8,
                children: [
                  for (final decision in Decision.values)
                    TextButton(
                      onPressed: actionEnabled
                          ? () => _edit(workflow, candidate, decision)
                          : null,
                      child: Text(actionLabel(decision)),
                    ),
                ],
              ),
              if (draft?.candidateId == candidate.candidateId)
                const Text(
                  'Your previous input is available when you reopen that action.',
                ),
              for (final record
                  in candidate.history ?? const <VerificationDecision>[])
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Version ${record.version} · ${reviewStatus(VerificationStatus.values.byName(record.decision.name))}',
                      ),
                      if (record.reason case final reason?)
                        SelectionArea(child: Text(reason)),
                      if (record.correctedValue case final correction?)
                        SelectionArea(child: Text(correction)),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _verifiedPane(DocumentWorkflowController workflow) {
    final entries = workflow.verified?.verified ?? const <VerifiedValue>[];
    return ListView.builder(
      key: const PageStorageKey('review-verified'),
      padding: const EdgeInsets.all(16),
      itemCount: 1 + entries.length,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _PaneHeading(
            title: 'Verified text',
            message:
                workflow.verifiedError ??
                (entries.isEmpty && !workflow.reviewLoading
                    ? 'No verified values yet.'
                    : null),
          );
        }
        final value = entries[index - 1];
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Page ${value.sourcePageNumber} · ${value.status == VerifiedStatus.accepted ? 'Accepted' : 'Corrected'}',
              ),
              SelectableText(value.value),
              OutlinedButton.icon(
                icon: const Icon(Icons.assignment_outlined),
                label: const Text('Kundali fields'),
                onPressed: workflow.documentLocked || workflow.reviewLoading
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => SourceFieldEditor(workflow: workflow, source: value),
                      )),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _edit(
    DocumentWorkflowController workflow,
    Candidate candidate,
    Decision decision,
  ) async {
    final draft = workflow.reviewDraft;
    final input = await showDialog<({String? correction, String? reason})>(
      context: context,
      builder: (_) => _DecisionDialog(
        candidate: candidate,
        decision: decision,
        draft:
            draft?.candidateId == candidate.candidateId &&
                draft?.decision == decision
            ? draft
            : null,
      ),
    );
    if (input == null || !mounted) return;
    await workflow.submitDecision(
      candidate,
      decision,
      correctedValue: input.correction,
      reason: input.reason,
    );
  }

  Future<void> _discard(DocumentWorkflowController workflow) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard retry?'),
        content: const Text(
          'The server may already have recorded this decision. Refresh review after discarding.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard retry'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) workflow.discardPendingDecision();
  }
}

String reviewStatus(VerificationStatus status) => switch (status) {
  VerificationStatus.pending => 'Pending',
  VerificationStatus.accepted => 'Accepted',
  VerificationStatus.rejected => 'Rejected',
  VerificationStatus.corrected => 'Corrected',
};

String actionLabel(Decision decision) => switch (decision) {
  Decision.accepted => 'Accept',
  Decision.rejected => 'Reject',
  Decision.corrected => 'Correct',
};

class _PaneHeading extends StatelessWidget {
  const _PaneHeading({required this.title, this.message});

  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      if (message case final text?)
        Semantics(liveRegion: true, child: Text(text)),
    ],
  );
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({
    required this.candidate,
    required this.decision,
    this.draft,
  });

  final Candidate candidate;
  final Decision decision;
  final VerificationSubmission? draft;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  late final _correction = TextEditingController(
    text: widget.draft?.correctedValue ?? widget.candidate.rawValue,
  );
  late final _reason = TextEditingController(text: widget.draft?.reason);
  String? _error;

  @override
  void dispose() {
    _correction.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      '${actionLabel(widget.decision)} page ${widget.candidate.sourcePageNumber}',
    ),
    content: SizedBox(
      width: 480,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Original extracted text'),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 120),
            child: SingleChildScrollView(
              child: SelectableText(widget.candidate.rawValue),
            ),
          ),
          if (widget.decision == Decision.corrected)
            TextField(
              controller: _correction,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Corrected text'),
            ),
          TextField(
            controller: _reason,
            decoration: const InputDecoration(labelText: 'Reason (optional)'),
          ),
          if (_error case final error?) Text(error),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save decision')),
    ],
  );

  void _save() {
    final correction = widget.decision == Decision.corrected
        ? _correction.text
        : null;
    final reason = _reason.text.isEmpty ? null : _reason.text;
    final error = validateReviewInput(widget.decision, correction, reason);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, (correction: correction, reason: reason));
  }
}
