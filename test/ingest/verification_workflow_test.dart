import 'dart:async';

import 'package:parashara_analyzer/features/ingest/source_field_editor.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parashara_analyzer/app/app.dart';
import 'package:parashara_analyzer/features/ingest/document_workflow_controller.dart';
import 'package:parashara_analyzer/features/ingest/ingest_models.dart';

import 'document_workflow_test.dart'
    show extracted, filename, id, original, response, sample, summary, workflow;

const candidateId = 'b27d8c1e-6174-5dbd-9a61-b68d3c6a68f2';
const decisionId = '81645087-804e-4efb-bdef-8845769e389a';

Map<String, Object?> candidateJson(String status, int version) => {
  'document_id': id,
  'extraction_status': 'extracted',
  'candidates': [
    {
      'candidate_id': candidateId,
      'source_document_id': id,
      'source_page_number': 1,
      'field_type': 'generic_text',
      'raw_value': original,
      'verification_status': status,
      'version': version,
    },
  ],
};

class ReviewServer {
  String status = 'pending';
  int version = 0;
  String? value;
  int? nextFailure;
  String? nextError;
  bool loseResponse = false;
  bool failProjection = false;
  final requests = <String>[];
  Map<String, Object?>? replay;
  Completer<void>? holdCandidates;

  Future<http.Response> send(http.Request request) async {
    if (request.url.path.endsWith('/upload')) return response(summary(), 201);
    if (request.url.path.endsWith('/text')) return response(extracted());
    if (request.url.path.endsWith('/candidates')) {
      final snapshot = candidateJson(status, version);
      await holdCandidates?.future;
      return response(snapshot);
    }
    if (request.url.path.endsWith('/verified')) {
      if (failProjection) {
        return response({'code': 'internal_error', 'message': 'PRIVATE'}, 500);
      }
      return response({
        'document_id': id,
        'verified': [
          if (value != null)
            {
              'candidate_id': candidateId,
              'source_document_id': id,
              'source_page_number': 1,
              'decision_id': decisionId,
              'version': version,
              'status': status,
              'value': value,
            },
        ],
      });
    }
    expect(request.url.path, '/api/v1/documents/$id/verify');
    final body = utf8.decode(request.bodyBytes);
    requests.add(body);
    final previous = replay;
    if (previous != null &&
        requests.length > 1 &&
        body == requests[requests.length - 2]) {
      return response(previous, 200);
    }
    if (nextFailure case final failure?) {
      nextFailure = null;
      return response({'code': nextError, 'message': 'PRIVATE'}, failure);
    }
    final data = jsonDecode(body) as Map<String, Object?>;
    expect(data['expected_version'], version);
    status = data['decision']! as String;
    value = switch (status) {
      'accepted' => original,
      'corrected' => data['corrected_value'] as String?,
      _ => null,
    };
    final record = <String, Object?>{
      'decision_id': decisionId,
      'candidate_id': candidateId,
      'request_id': data['request_id'],
      'decision': status,
      'corrected_value': data['corrected_value'],
      'reason': data['reason'],
      'timestamp': '2026-12-19T00:00:00Z',
      'version': ++version,
    };
    replay = record;
    if (loseResponse) {
      loseResponse = false;
      throw http.ClientException('PRIVATE');
    }
    return response(record, 201);
  }
}

Future<DocumentWorkflowController> setup(
  ReviewServer server, {
  bool load = true,
}) async {
  final controller = workflow(MockClient(server.send), () async => sample);
  await controller.pick();
  await controller.upload();
  if (load) await controller.loadReview();
  return controller;
}

void main() {
  testWidgets('review and save a Unicode source span without sending text', (
    tester,
  ) async {
    final server = ReviewServer()
      ..value = 'A\u{1F30D} Moon'
      ..status = 'corrected'
      ..version = 1;
    var saved = false;
    final controller = workflow(
      MockClient((request) async {
        if (!request.url.path.endsWith('/fields')) return server.send(request);
        if (request.method == 'PUT') {
          final data = jsonDecode(request.body);
          expect(data['revision'], 0);
          expect(data['selections'].single, {
            'row': 1,
            'field': 'planet',
            'candidate_id': candidateId,
            'decision_id': decisionId,
            'start': 3,
            'end': 7,
          });
          saved = true;
        }
        return response({
          'document_id': id,
          'revision': saved ? 1 : 0,
          'fields': [],
        });
      }),
      () async => sample,
    );
    await controller.pick();
    await controller.upload();
    await controller.loadReview();
    await tester.pumpWidget(
      MaterialApp(
        home: SourceFieldEditor(
          workflow: controller,
          source: controller.verified!.verified.single,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Field').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planet').last);
    await tester.pumpAndSettle();
    final text = tester.widget<SelectableText>(find.byType(SelectableText));
    text.onSelectionChanged!(
      const TextSelection(baseOffset: 4, extentOffset: 8),
      SelectionChangedCause.drag,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Review selection'));
    await tester.tap(find.text('Review selection'));
    await tester.pumpAndSettle();
    expect(saved, isFalse);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, isTrue);
  });

  test(
    'lost response retries the identical command and refreshes projection',
    () async {
      final server = ReviewServer()..loseResponse = true;
      final c = await setup(server);
      await c.submitDecision(
        c.candidates!.candidates.single,
        Decision.corrected,
        correctedValue: '  संशोधित\n  ',
        reason: '  reason  ',
      );
      expect(c.pendingDecision, isNotNull);
      expect(c.documentLocked, isTrue);
      c.clear();
      expect(c.document?.documentId, id);
      await c.retryDecision();
      expect(server.requests, hasLength(2));
      expect(server.requests.first, server.requests.last);
      expect(c.pendingDecision, isNull);
      expect(c.verified!.verified.single.value, '  संशोधित\n  ');
      expect(c.candidates!.candidates.single.rawValue, original);
      expect(c.candidates!.candidates.single.version, 1);
    },
  );

  test('stale submissions refresh and only a new confirmation uses a new version and ID', () async {
    final server = ReviewServer();
    final c = await setup(server);
    server
      ..version = 1
      ..status = 'rejected'
      ..nextFailure = 409
      ..nextError = 'stale_verification_version';
    await c.submitDecision(
      c.candidates!.candidates.single,
      Decision.corrected,
      correctedValue: ' draft ',
    );
    expect(c.pendingDecision, isNull);
    expect(c.reviewDraft?.correctedValue, ' draft ');
    expect(c.decisionMessage, contains('changed'));
    expect(c.candidates!.candidates.single.version, 1);
    expect(server.requests, hasLength(1));
    await c.submitDecision(
      c.candidates!.candidates.single,
      Decision.corrected,
      correctedValue: c.reviewDraft!.correctedValue,
    );
    final first = jsonDecode(server.requests[0]) as Map;
    final second = jsonDecode(server.requests[1]) as Map;
    expect(second['request_id'], isNot(first['request_id']));
    expect(second['expected_version'], 1);
  });

  test(
    'history capacity rejects decisions without exposing backend text',
    () async {
      final server = ReviewServer()
        ..nextFailure = 409
        ..nextError = 'verification_history_limit';
      final c = await setup(server);
      await c.submitDecision(
        c.candidates!.candidates.single,
        Decision.accepted,
      );
      expect(c.pendingDecision, isNull);
      expect(c.decisionMessage, contains('history limit'));
      expect(c.decisionMessage, isNot(contains('PRIVATE')));
      expect(c.candidates!.candidates.single.version, 0);
    },
  );

  test('a failed verified refresh after acknowledgement does not offer a POST retry', () async {
    final server = ReviewServer();
    final c = await setup(server);
    server.failProjection = true;
    await c.submitDecision(c.candidates!.candidates.single, Decision.accepted);
    expect(c.pendingDecision, isNull);
    expect(
      c.candidates!.candidates.single.verificationStatus,
      VerificationStatus.accepted,
    );
    expect(c.verifiedError, isNotNull);
    server.failProjection = false;
    await c.loadReview();
    expect(server.requests, hasLength(1));
    expect(c.verified!.verified.single.value, original);
  });

  test(
    'late review reads are ignored after the current document is cleared',
    () async {
      final server = ReviewServer()..holdCandidates = Completer<void>();
      final c = await setup(server, load: false);
      final reading = c.loadReview();
      c.clear();
      server.holdCandidates!.complete();
      await reading;
      expect(c.document, isNull);
      expect(c.candidates, isNull);
      expect(c.verified, isNull);
      expect(c.reviewLoading, isFalse);
    },
  );

  testWidgets(
    'reviews an imported page with accept, correct, and reject actions',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final server = ReviewServer();
      final c = await setup(server, load: false);
      await tester.pumpWidget(ParasharaAnalyzerApp(documentWorkflow: c));
      await tester.tap(find.text('Verification'));
      await tester.pumpAndSettle();
      expect(find.text('Current document: $filename'), findsOneWidget);
      await tester.tap(find.text('Page 1'));
      await tester.pumpAndSettle();
      expect(find.text(original), findsOneWidget);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save decision'));
      await tester.pumpAndSettle();
      expect(find.text('Page 1 · Accepted'), findsOneWidget);
      await tester.tap(find.text('Correct'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Corrected text'),
        '  corrected\n ',
      );
      await tester.tap(find.text('Save decision'));
      await tester.pumpAndSettle();
      expect(find.text('  corrected\n '), findsOneWidget);
      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save decision'));
      await tester.pumpAndSettle();
      expect(find.text('No verified values yet.'), findsOneWidget);
      expect(server.requests, hasLength(3));
    },
  );
}
