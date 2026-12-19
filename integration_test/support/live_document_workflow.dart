import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:parashara_analyzer/app/app.dart';
import 'package:parashara_analyzer/core/config/backend_config.dart';
import 'package:parashara_analyzer/features/ingest/document_workflow_controller.dart';
import 'package:parashara_analyzer/features/ingest/documents_api.dart';
import 'package:parashara_analyzer/features/ingest/ingest_models.dart';
import 'package:parashara_analyzer/features/ingest/pdf_picker.dart';

const _mixedPdf =
    'JVBERi0xLjMKJeLjz9MKMSAwIG9iago8PAovUHJvZHVjZXIgKHB5cGRmKQo+PgplbmRvYmoKMiAwIG9iago8PAov'
    'VHlwZSAvUGFnZXMKL0NvdW50IDMKL0tpZHMgWyA0IDAgUiA2IDAgUiA3IDAgUiBdCj4+CmVuZG9iagozIDAgb2Jq'
    'Cjw8Ci9UeXBlIC9DYXRhbG9nCi9QYWdlcyAyIDAgUgo+PgplbmRvYmoKNCAwIG9iago8PAovVHlwZSAvUGFnZQov'
    'UmVzb3VyY2VzIDw8Ci9Gb250IDw8Ci9GMSA8PAovVHlwZSAvRm9udAovU3VidHlwZSAvVHlwZTEKL0Jhc2VGb250'
    'IC9IZWx2ZXRpY2EKPj4KPj4KPj4KL01lZGlhQm94IFsgMC4wIDAuMCAxMDAgMTAwIF0KL1BhcmVudCAyIDAgUgov'
    'Q29udGVudHMgNSAwIFIKPj4KZW5kb2JqCjUgMCBvYmoKPDwKL0xlbmd0aCA0OAo+PgpzdHJlYW0KQlQgL0YxIDEy'
    'IFRmIDEwIDMwIFRkIChTeW50aGV0aWMgcGFnZSBvbmUpIFRqIEVUCmVuZHN0cmVhbQplbmRvYmoKNiAwIG9iago8'
    'PAovVHlwZSAvUGFnZQovUmVzb3VyY2VzIDw8Cj4+Ci9NZWRpYUJveCBbIDAuMCAwLjAgMTAwIDEwMCBdCi9QYXJl'
    'bnQgMiAwIFIKPj4KZW5kb2JqCjcgMCBvYmoKPDwKL1R5cGUgL1BhZ2UKL1Jlc291cmNlcyA8PAovRm9udCA8PAov'
    'RjEgPDwKL1R5cGUgL0ZvbnQKL1N1YnR5cGUgL1R5cGUxCi9CYXNlRm9udCAvSGVsdmV0aWNhCj4+Cj4+Cj4+Ci9N'
    'ZWRpYUJveCBbIDAuMCAwLjAgMTAwIDEwMCBdCi9QYXJlbnQgMiAwIFIKL0NvbnRlbnRzIDggMCBSCj4+CmVuZG9i'
    'ago4IDAgb2JqCjw8Ci9MZW5ndGggNTAKPj4Kc3RyZWFtCkJUIC9GMSAxMiBUZiAxMCAzMCBUZCAoU3ludGhldGlj'
    'IHBhZ2UgdGhyZWUpIFRqIEVUCmVuZHN0cmVhbQplbmRvYmoKeHJlZgowIDkKMDAwMDAwMDAwMCA2NTUzNSBmIAow'
    'MDAwMDAwMDE1IDAwMDAwIG4gCjAwMDAwMDAwNTQgMDAwMDAgbiAKMDAwMDAwMDEyNSAwMDAwMCBuIAowMDAwMDAw'
    'MTc0IDAwMDAwIG4gCjAwMDAwMDAzNTUgMDAwMDAgbiAKMDAwMDAwMDQ1MyAwMDAwMCBuIAowMDAwMDAwNTQ3IDAw'
    'MDAwIG4gCjAwMDAwMDA3MjggMDAwMDAgbiAKdHJhaWxlcgo8PAovU2l6ZSA5Ci9Sb290IDMgMCBSCi9JbmZvIDEg'
    'MCBSCj4+CnN0YXJ0eHJlZgo4MjgKJSVFT0YK';
const _blankPdf =
    'JVBERi0xLjMKJeLjz9MKMSAwIG9iago8PAovUHJvZHVjZXIgKHB5cGRmKQo+PgplbmRvYmoKMiAwIG9iago8PAov'
    'VHlwZSAvUGFnZXMKL0NvdW50IDEKL0tpZHMgWyA0IDAgUiBdCj4+CmVuZG9iagozIDAgb2JqCjw8Ci9UeXBlIC9D'
    'YXRhbG9nCi9QYWdlcyAyIDAgUgo+PgplbmRvYmoKNCAwIG9iago8PAovVHlwZSAvUGFnZQovUmVzb3VyY2VzIDw8'
    'Cj4+Ci9NZWRpYUJveCBbIDAuMCAwLjAgMTAwIDEwMCBdCi9QYXJlbnQgMiAwIFIKPj4KZW5kb2JqCnhyZWYKMCA1'
    'CjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMDAxNSAwMDAwMCBuIAowMDAwMDAwMDU0IDAwMDAwIG4gCjAwMDAw'
    'MDAxMTMgMDAwMDAgbiAKMDAwMDAwMDE2MiAwMDAwMCBuIAp0cmFpbGVyCjw8Ci9TaXplIDUKL1Jvb3QgMyAwIFIK'
    'L0luZm8gMSAwIFIKPj4Kc3RhcnR4cmVmCjI1NgolJUVPRgo=';

class _RealHttpOverrides extends HttpOverrides {}

class _DropFirstDecisionResponse extends http.BaseClient {
  _DropFirstDecisionResponse(this.inner);

  final http.Client inner;
  final submissions = <String>[];
  final decisionStatuses = <int>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final isDecision =
        request.method == 'POST' && request.url.path.endsWith('/verify');
    if (isDecision) {
      submissions.add(utf8.decode((request as http.Request).bodyBytes));
    }
    final response = await inner.send(request);
    if (isDecision) {
      decisionStatuses.add(response.statusCode);
      if (decisionStatuses.length == 1) {
        await response.stream.drain<void>();
        throw http.ClientException(
          'Synthetic response loss after server acknowledgement',
        );
      }
    }
    return response;
  }

  @override
  void close() => inner.close();
}

void registerLiveWorkflowTest() {
  testWidgets('live PDF import, verification replay, and blank-page workflow', (
    tester,
  ) async {
    final config = BackendConfig.parse(
      const String.fromEnvironment('BACKEND_BASE_URL'),
      allowDevelopmentHttp: true,
    );
    final client = _DropFirstDecisionResponse(
      HttpOverrides.runWithHttpOverrides(http.Client.new, _RealHttpOverrides()),
    );
    final api = DocumentsApi(config: config, client: client);
    var fixture = _mixedPdf;
    final workflow = DocumentWorkflowController(
      api: api,
      picker: () async {
        if (fixture == _mixedPdf &&
            const bool.fromEnvironment('TEST_NATIVE_PICKER')) {
          return choosePdf();
        }
        final data = base64Decode(fixture);
        return SelectedPdf(
          name: fixture == _blankPdf
              ? 'synthetic-blank.pdf'
              : 'synthetic-mixed.pdf',
          size: data.length,
          openRead: () => Stream.value(data),
        );
      },
      backendOrigin: config.origin,
    );
    addTearDown(client.close);
    addTearDown(workflow.dispose);

    await tester.runAsync(() async {
      expect((await api.health()).service, 'parashara-analyzer');
      await workflow.pick();
      await workflow.upload();
      expect(workflow.error, isNull);
      expect(workflow.document!.pageCount, 3);
      expect(workflow.text!.pages.map((page) => page.pageNumber), [1, 2, 3]);
      expect(workflow.text!.pages[1].text, isEmpty);
      expect(
        (await api.getDocument(workflow.document!.documentId)).pageCount,
        3,
      );
      await workflow.loadReview();
      expect(
        workflow.candidates!.candidates.map((row) => row.sourcePageNumber),
        [1, 3],
      );

      final first = workflow.candidates!.candidates.first;
      const correction = '  Reviewed synthetic text\n';
      await workflow.submitDecision(
        first,
        Decision.corrected,
        correctedValue: correction,
      );
      expect(workflow.pendingDecision, isNotNull);
      expect(client.decisionStatuses, [201]);
      await workflow.retryDecision();
      expect(client.decisionStatuses, [201, 200]);
      expect(client.submissions[0], client.submissions[1]);
      expect(workflow.pendingDecision, isNull);
      expect(workflow.verified!.verified.single.value, correction);
      await workflow.loadReview(includeHistory: true);
      final reviewed = workflow.candidates!.candidates.first;
      expect(reviewed.rawValue, first.rawValue);
      expect(reviewed.history, hasLength(1));
      expect(reviewed.version, 1);
    });

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ParasharaAnalyzerApp(documentWorkflow: workflow));
    await tester.tap(find.text('Verification'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 · Corrected'), findsOneWidget);
    for (final width in [800.0, 400.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      expect(
        find.text('Current document: synthetic-mixed.pdf'),
        findsOneWidget,
      );
      expect(find.byType(TabBar), findsOneWidget);
    }
    expect(workflow.document!.pageCount, 3);

    final mixedId = workflow.document!.documentId;
    fixture = _blankPdf;
    await tester.runAsync(() async {
      await workflow.pick();
      await workflow.upload();
      expect(workflow.error, isNull);
      expect(workflow.document!.status, ExtractionStatus.noExtractableText);
      await workflow.loadReview();
      expect(workflow.candidates!.candidates, isEmpty);
      expect(workflow.verified!.verified, isEmpty);
    });
    await tester.pumpAndSettle();
    expect(
      find.text('This PDF contains no extractable text to review.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      final documents = await workflow.library(0);
      await workflow.reopen(
        documents.singleWhere((d) => d.documentId == mixedId),
      );
      await workflow.loadReview(includeHistory: true);
      expect(workflow.text!.pages[1].text, isEmpty);
      expect(
        workflow.verified!.verified.single.value,
        '  Reviewed synthetic text\n',
      );
      expect(workflow.candidates!.candidates.first.history, hasLength(1));
      final reviewed = workflow.verified!.verified.single;
      final sheet = await workflow.fields(mixedId);
      final saved = await workflow.fields(mixedId, {
        'revision': sheet.revision,
        'selections': [
          {
            'row': 1,
            'field': 'chart',
            'candidate_id': reviewed.candidateId,
            'decision_id': reviewed.decisionId,
            'start': 2,
            'end': 10,
          },
        ],
      });
      expect(saved.fields.single.value, 'Reviewed');
      expect((await workflow.fields(mixedId)).revision, 1);
    });
  });
}
