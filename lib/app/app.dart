import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/config/backend_config.dart';
import '../core/constants/app_strings.dart';
import '../features/ingest/document_workflow_controller.dart';
import '../features/ingest/documents_api.dart';
import '../features/ingest/pdf_picker.dart';
import '../shared/widgets/app_shell.dart';
import 'theme.dart';

class ParasharaAnalyzerApp extends StatefulWidget {
  const ParasharaAnalyzerApp({super.key, this.documentWorkflow});

  final DocumentWorkflowController? documentWorkflow;

  @override
  State<ParasharaAnalyzerApp> createState() => _ParasharaAnalyzerAppState();
}

class _ParasharaAnalyzerAppState extends State<ParasharaAnalyzerApp> {
  late final DocumentWorkflowController _workflow;
  http.Client? _client;

  @override
  void initState() {
    super.initState();
    _workflow = widget.documentWorkflow ?? _createWorkflow();
  }

  DocumentWorkflowController _createWorkflow() {
    try {
      final config = BackendConfig.fromEnvironment();
      final client = http.Client();
      _client = client;
      return DocumentWorkflowController(
        api: DocumentsApi(config: config, client: client),
        picker: choosePdf,
        backendOrigin: config.origin,
      );
    } on FormatException catch (failure) {
      return DocumentWorkflowController(
        api: null,
        picker: choosePdf,
        backendOrigin: null,
        configurationError: failure.message,
      );
    }
  }

  @override
  void dispose() {
    if (widget.documentWorkflow == null) _workflow.dispose();
    _client?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: DocumentWorkflowScope(
        controller: _workflow,
        child: const AppShell(),
      ),
    );
  }
}
