import 'package:flutter/material.dart';

import 'document_workflow_controller.dart';
import 'documents_api.dart';
import 'ingest_models.dart';

const _labels = {
  'birth_date': 'Birth date',
  'birth_time': 'Birth time',
  'birth_place': 'Birth place',
  'time_zone': 'Time zone',
  'chart': 'Chart',
  'planet': 'Planet',
  'longitude': 'Longitude',
  'sign': 'Rashi / sign',
  'house': 'House',
  'nakshatra': 'Nakshatra',
  'pada': 'Pada',
  'vimshottari_lord': 'Vimshottari lord',
  'vimshottari_start': 'Vimshottari start',
  'vimshottari_end': 'Vimshottari end',
};

class SourceFieldEditor extends StatefulWidget {
  const SourceFieldEditor({
    super.key,
    required this.workflow,
    required this.source,
  });
  final DocumentWorkflowController workflow;
  final VerifiedValue source;
  @override
  State<SourceFieldEditor> createState() => _SourceFieldEditorState();
}

class _SourceFieldEditorState extends State<SourceFieldEditor> {
  FieldSheet? sheet;
  String? field, error;
  int row = 1;
  TextSelection? span;
  bool busy = false;
  VerifiedValue get source => widget.source;

  @override
  void initState() {
    super.initState();
    request();
  }

  Future<void> request([List<JsonObject>? selections]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.workflow.fields(
        source.sourceDocumentId,
        selections == null
            ? null
            : {'revision': sheet!.revision, 'selections': selections},
      );
      if (!mounted) return;
      sheet = result;
      if (selections != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Saved Kundali fields')));
      }
    } on DocumentsApiException catch (failure) {
      error = switch (failure) {
        ApiHttpFailure(statusCode: 409) =>
          'The review changed. Return to Verification, refresh and try again.',
        ApiHttpFailure(statusCode: 422) =>
          'Check the row and selection. A report supports up to 512 fields.',
        _ => 'Could not verify saved fields. Reload before editing.',
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirm([MappedField? remove]) async {
    final current = sheet!;
    final selection = span;
    final name = remove?.selection['field'] ?? field;
    final number = remove?.selection['row'] ?? row;
    final previous = current.fields
        .where(
          (item) =>
              item.selection['field'] == name &&
              item.selection['row'] == number,
        )
        .firstOrNull;
    final text = remove == null ? selection!.textInside(source.value) : null;
    final action = remove != null
        ? 'Remove'
        : previous == null
        ? 'Save'
        : 'Replace';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action ${_labels[name]} in row $number?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (previous != null)
                Text('Current (page ${previous.page})\n${previous.value}'),
              if (text != null)
                Text('Selected (page ${source.sourcePageNumber})\n$text'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await request([
      for (final item in current.fields)
        if (item != previous) item.selection,
      if (remove == null)
        {
          'field': name,
          'row': number,
          'candidate_id': source.candidateId,
          'decision_id': source.decisionId,
          'start': selection!.textBefore(source.value).runes.length,
          'end':
              selection.textBefore(source.value).runes.length +
              text!.runes.length,
        },
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final chosen = span?.textInside(source.value) ?? '';
    final valid = chosen.trim().isNotEmpty && chosen.runes.length <= 1024;
    final ready = !busy && error == null && sheet != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Kundali fields')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Page ${source.sourcePageNumber} / ${source.status.name} text',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Select the exact text below. Use the same row for related fields and a new row for each planet or Dasha period.',
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: SelectableText(
                      source.value,
                      maxLines: 7,
                      onSelectionChanged: (s, _) {
                        if (mounted && s.isValid && !s.isCollapsed && s != span) {
                          setState(() => span = s);
                        }
                      },
                    ),
                  ),
                ),
              ),
              DropdownButtonFormField<String>(
                decoration: const InputDecoration(labelText: 'Field'),
                items: [
                  for (final entry in _labels.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (v) => setState(() => field = v),
              ),
              Row(
                children: [
                  Text('Row $row'),
                  IconButton(
                    tooltip: 'Previous row',
                    onPressed: row > 1 ? () => setState(() => row--) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  IconButton(
                    tooltip: 'Next row',
                    onPressed: row < 999 ? () => setState(() => row++) : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              if (chosen.isNotEmpty)
                Text(
                  valid ? chosen : 'Select 1 to 1024 nonblank characters.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              if (busy) const LinearProgressIndicator(),
              if (error != null) ...[
                Text(error!),
                TextButton(
                  onPressed: () => request(),
                  child: const Text('Reload fields'),
                ),
              ],
              FilledButton(
                onPressed: ready && field != null && valid
                    ? () => confirm()
                    : null,
                child: const Text('Review selection'),
              ),
              const SizedBox(height: 20),
              Text(
                'Saved fields for this report',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (sheet?.fields.isEmpty == true)
                const Text('No fields saved yet.'),
              for (final item in sheet?.fields ?? const <MappedField>[])
                ListTile(
                  title: Text(item.value),
                  subtitle: Text(
                    'Row ${item.selection["row"]} / ${_labels[item.selection["field"]]} / Page ${item.page}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove field',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: ready ? () => confirm(item) : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
