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
                    OutlinedButton.icon(
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Document library'),
                      onPressed:
                          busy || origin == null || workflow.documentLocked
                          ? null
                          : () async {
                              final item = await showDialog<DocumentSummary>(
                                context: context,
                                builder: (_) => _Library(workflow),
                              );
                              if (context.mounted && item != null) {
                                await workflow.reopen(item);
                              }
                            },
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

class _Library extends StatefulWidget {
  const _Library(this.workflow);
  final DocumentWorkflowController workflow;

  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  int offset = 0;
  late Future<List<DocumentSummary>> page = widget.workflow.library(offset);

  void load(int start) => setState(() {
    offset = start;
    page = widget.workflow.library(start);
  });

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: SizedBox(
      width: 560,
      height: 520,
      child: FutureBuilder<List<DocumentSummary>>(
        future: page,
        builder: (context, snapshot) {
          final ready = snapshot.connectionState == ConnectionState.done;
          final rows = snapshot.data ?? const <DocumentSummary>[];
          return Column(
            children: [
              ListTile(
                title: const Text('Document library'),
                trailing: CloseButton(onPressed: () => Navigator.pop(context)),
              ),
              const Divider(height: 1),
              Expanded(
                child: !ready
                    ? const Center(child: CircularProgressIndicator())
                    : snapshot.hasError
                    ? Center(
                        child: TextButton(
                          onPressed: () => load(offset),
                          child: const Text('Could not load documents. Retry'),
                        ),
                      )
                    : rows.isEmpty
                    ? const Center(child: Text('No documents found.'))
                    : ListView(
                        key: ValueKey(offset),
                        children: [
                          for (final item in rows.take(20))
                            ListTile(
                              title: Text(
                                item.source.originalFilename,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${item.source.uploadedAt.toLocal().toString().split(".").first} ? ${item.pageCount} pages',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.pop(context, item),
                            ),
                        ],
                      ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  TextButton(
                    onPressed: ready && offset > 0
                        ? () => load(offset - 20)
                        : null,
                    child: const Text('Previous'),
                  ),
                  Text('Page ${offset ~/ 20 + 1}'),
                  TextButton(
                    onPressed: ready && rows.length > 20
                        ? () => load(offset + 20)
                        : null,
                    child: const Text('Next'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );
}
