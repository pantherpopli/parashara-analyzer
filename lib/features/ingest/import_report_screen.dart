import 'package:flutter/material.dart';

import '../../shared/widgets/app_shell.dart';
import 'document_workflow_controller.dart';
import 'ingest_models.dart';

class ImportReportScreen extends StatelessWidget {
  const ImportReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final workflow = DocumentWorkflowScope.of(context);
    final selected = workflow.selected;
    final document = workflow.document;
    final pages = workflow.text?.pages ?? const <ExtractedPage>[];
    final operation = workflow.operation;
    final busy = operation != null;
    final noText = document?.status == ExtractionStatus.noExtractableText;
    final origin = workflow.backendOrigin;
    final configurationError = workflow.configurationError;
    final error = workflow.error;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 1 + (noText ? 0 : pages.length),
          itemBuilder: (context, index) {
            if (index > 0) {
              final page = pages[index - 1];
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Page ${page.pageNumber}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (page.text.trim().isEmpty)
                      const Text('No text on this page.')
                    else
                      SelectableText(page.text),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (origin != null) Text('Backend: $origin'),
                if (configurationError != null)
                  _StatusMessage(configurationError),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy ? null : workflow.pick,
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Choose PDF'),
                    ),
                    FilledButton(
                      onPressed:
                          busy ||
                              workflow.documentLocked ||
                              selected == null ||
                              origin == null
                          ? null
                          : workflow.upload,
                      child: Text(
                        workflow.uploadUncertain ? 'Upload again' : 'Upload',
                      ),
                    ),
                    TextButton(
                      onPressed: busy || origin == null
                          ? null
                          : workflow.checkConnection,
                      child: const Text('Check connection'),
                    ),
                  ],
                ),
                if (selected != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('${selected.name} · ${selected.size} bytes'),
                  ),
                if (workflow.connected)
                  const _StatusMessage('Backend connected.'),
                if (operation != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LinearProgressIndicator(
                          value: operation == ImportOperation.uploading
                              ? workflow.progress
                              : null,
                          semanticsLabel: _operationLabel(operation),
                        ),
                        const SizedBox(height: 8),
                        _StatusMessage(_operationLabel(operation)),
                      ],
                    ),
                  ),
                if (error != null) _StatusMessage(error),
                if (workflow.documentLocked)
                  const _StatusMessage(
                    'Resolve the pending decision in Verification before replacing or clearing this document.',
                  ),
                if (document != null) ...[
                  const Divider(height: 28),
                  Text(
                    document.source.originalFilename,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    '${document.pageCount} pages · ${document.source.sizeBytes} bytes',
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (!noText)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => AppShell.openVerification(context),
                          child: const Text('Review candidates'),
                        ),
                      if (workflow.text == null)
                        OutlinedButton(
                          onPressed: busy ? null : workflow.loadPages,
                          child: const Text('Load extracted pages'),
                        ),
                      TextButton(
                        onPressed: busy || workflow.documentLocked
                            ? null
                            : workflow.clear,
                        child: const Text('Clear from app'),
                      ),
                    ],
                  ),
                  const Text(
                    'Clearing the app view leaves the document on the backend.',
                  ),
                  if (noText)
                    const _StatusMessage(
                      'This PDF contains no extractable text.',
                    )
                  else if (workflow.text != null)
                    Text(
                      'Extracted text (unverified)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  String _operationLabel(ImportOperation operation) => switch (operation) {
    ImportOperation.picking => 'Opening file picker',
    ImportOperation.uploading => 'Sending PDF',
    ImportOperation.extracting => 'Waiting for extraction',
    ImportOperation.loadingPages => 'Loading extracted pages',
    ImportOperation.checkingConnection => 'Checking backend connection',
  };
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Semantics(liveRegion: true, child: Text(message)),
  );
}
