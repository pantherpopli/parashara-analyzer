import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parashara_analyzer/app/app.dart';
import 'package:parashara_analyzer/core/config/backend_config.dart';
import 'package:parashara_analyzer/features/ingest/document_workflow_controller.dart';
import 'package:parashara_analyzer/features/ingest/documents_api.dart';
import 'package:parashara_analyzer/features/ingest/pdf_picker.dart';

const id = 'f4fa96a7-ef40-4f49-80be-606d640bd5bf';
const filename = 'synthetic.pdf';
const original = '  Example text\n  ';

Map<String, Object?> summary([String status = 'extracted']) => {
  'document_id': id,
  'status': status,
  'source': {
    'original_filename': filename,
    'media_type': 'application/pdf',
    'size_bytes': 6,
    'uploaded_at': '2026-12-19T00:00:00Z',
  },
  'page_count': 1,
};

Map<String, Object?> extracted([String status = 'extracted']) => {
  'document_id': id,
  'status': status,
  'pages': [
    {'page_number': 1, 'text': status == 'extracted' ? original : ''},
  ],
};

http.Response response(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

DocumentWorkflowController workflow(http.Client client, PdfPicker picker) {
  final config = BackendConfig.parse('https://backend.example');
  final controller = DocumentWorkflowController(
    api: DocumentsApi(config: config, client: client),
    picker: picker,
    backendOrigin: config.origin,
  );
  addTearDown(client.close);
  addTearDown(controller.dispose);
  return controller;
}

const sample = SelectedPdf(name: filename, size: 6, openRead: sampleBytes);

Stream<List<int>> sampleBytes() => Stream.value(utf8.encode('%PDF-1'));

void main() {
  testWidgets('reopens a library document without choosing or uploading a PDF', (tester) async {
    final controller = workflow(MockClient((request) async {
      expect(request.method, 'GET');
      if (request.url.path == '/api/v1/documents') {
        expect(request.url.queryParameters['offset'], '0');
        return response({'documents': [summary()]});
      }
      expect(request.url.path, '/api/v1/documents/$id/text');
      return response(extracted());
    }), () async => fail('Picker should not open'));
    await tester.pumpWidget(ParasharaAnalyzerApp(documentWorkflow: controller));
    await tester.tap(find.text('Import Report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Document library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(filename));
    await tester.pumpAndSettle();
    expect(controller.document?.documentId, id);
    expect(controller.text?.pages.single.text, original);
  });


  testWidgets(
    'uploads a selected PDF and retains exact pages across navigation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final continueUpload = Completer<void>();
      final finishExtraction = Completer<void>();
      final client = MockClient.streaming((request, body) async {
        if (request.method == 'POST') {
          await body.drain<void>();
          await finishExtraction.future;
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(summary()))),
            201,
          );
        }
        final payload = switch (request.url.path) {
          '/api/v1/documents/$id/text' => extracted(),
          '/api/v1/documents/$id/candidates' => {
            'document_id': id,
            'extraction_status': 'extracted',
            'candidates': [],
          },
          '/api/v1/documents/$id/verified' => {
            'document_id': id,
            'verified': [],
          },
          _ => fail('Unexpected request'),
        };
        return http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(payload))),
          200,
        );
      });
      Stream<List<int>> chunks() async* {
        yield utf8.encode('%PD');
        await continueUpload.future;
        yield utf8.encode('F-1');
      }

      final controller = workflow(
        client,
        () async => SelectedPdf(name: filename, size: 6, openRead: chunks),
      );
      await tester.pumpWidget(
        ParasharaAnalyzerApp(documentWorkflow: controller),
      );
      await tester.tap(find.text('Import Report'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose PDF'));
      await tester.pumpAndSettle();
      expect(find.textContaining(filename), findsOneWidget);
      await tester.tap(find.text('Upload'));
      await tester.pump();
      expect(find.text('Sending PDF'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .5,
      );
      continueUpload.complete();
      await tester.pump();
      expect(find.text('Waiting for extraction'), findsOneWidget);
      finishExtraction.complete();
      await tester.pumpAndSettle();
      expect(find.text('Extracted text (unverified)'), findsOneWidget);
      expect(find.text(original), findsOneWidget);

      await tester.tap(find.text('Review candidates'));
      await tester.pumpAndSettle();
      expect(find.text('Current document: $filename'), findsOneWidget);
      await tester.tap(find.text('Import Report'));
      await tester.pumpAndSettle();
      expect(find.text(original), findsOneWidget);
      await tester.tap(find.text('Clear from app'));
      await tester.pumpAndSettle();
      expect(controller.document, isNull);
    },
  );

  testWidgets('shows the no-text state for a PDF with no extractable text', (
    tester,
  ) async {
    final controller = workflow(
      MockClient(
        (request) async => request.method == 'POST'
            ? response(summary('no_extractable_text'), 201)
            : response(extracted('no_extractable_text')),
      ),
      () async => sample,
    );
    await controller.pick();
    await controller.upload();
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ParasharaAnalyzerApp(documentWorkflow: controller));
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import Report'));
    await tester.pumpAndSettle();
    expect(find.text('This PDF contains no extractable text.'), findsOneWidget);
    expect(find.text('Review candidates'), findsNothing);
  });

  test(
    'picker cancel and oversized selections preserve the prior selection',
    () async {
      var calls = 0;
      final controller = workflow(
        MockClient((_) async => fail('Unexpected request')),
        () async {
          return switch (calls++) {
            0 => sample,
            1 => null,
            _ => const SelectedPdf(
              name: 'large.pdf',
              size: DocumentsApi.maxPdfBytes + 1,
              openRead: sampleBytes,
            ),
          };
        },
      );
      await controller.pick();
      await controller.pick();
      expect(controller.selected, same(sample));
      await controller.pick();
      expect(controller.selected, same(sample));
      expect(controller.error, contains('50 MiB'));
    },
  );

  test('page retry uses the published ID without uploading again', () async {
    var uploads = 0;
    var reads = 0;
    final controller = workflow(
      MockClient((request) async {
        if (request.method == 'POST') {
          uploads++;
          return response(summary(), 201);
        }
        expect(request.url.path, '/api/v1/documents/$id/text');
        return ++reads == 1
            ? response({'code': 'internal_error', 'message': 'private'}, 500)
            : response(extracted());
      }),
      () async => sample,
    );
    await controller.pick();
    await controller.upload();
    expect(controller.document?.documentId, id);
    expect(controller.text, isNull);
    expect(controller.error, isNot(contains('private')));
    expect(controller.uploadUncertain, isFalse);
    await controller.loadPages();
    expect(controller.text?.pages.single.text, original);
    expect(uploads, 1);
  });

  test('a failed replacement preserves the current document and requires explicit retry', () async {
    var uploads = 0;
    final controller = workflow(
      MockClient((request) async {
        if (request.method == 'GET') return response(extracted());
        if (++uploads == 1) return response(summary(), 201);
        throw http.ClientException('private');
      }),
      () async => sample,
    );
    await controller.pick();
    await controller.upload();
    await controller.pick();
    await controller.upload();
    expect(uploads, 2);
    expect(controller.document?.documentId, id);
    expect(controller.text?.pages.single.text, original);
    expect(controller.selected, same(sample));
    expect(controller.uploadUncertain, isTrue);
    expect(controller.error, contains('second record'));
  });
}
