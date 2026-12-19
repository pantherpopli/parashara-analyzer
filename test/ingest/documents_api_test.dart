import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parashara_analyzer/core/config/backend_config.dart';
import 'package:parashara_analyzer/features/ingest/documents_api.dart';
import 'package:parashara_analyzer/features/ingest/ingest_models.dart';

const document = 'f4fa96a7-ef40-4f49-80be-606d640bd5bf';
const candidate = 'b27d8c1e-6174-5dbd-9a61-b68d3c6a68f2';
const requestId = '11db8839-7caa-4cf0-97a7-38e4ddc679bf';
const decisionId = '81645087-804e-4efb-bdef-8845769e389a';
const timestamp = '2026-12-06T09:30:00Z';
const exactText = '  नमस्ते café\r\n\n  ';
const prefix = '/api/v1/documents';

const summary = {
  'document_id': document,
  'status': 'extracted',
  'source': {
    'original_filename': 'résumé.pdf',
    'media_type': 'application/pdf',
    'size_bytes': 7,
    'uploaded_at': timestamp,
  },
  'page_count': 1,
};

const recorded = {
  'decision_id': decisionId,
  'candidate_id': candidate,
  'request_id': requestId,
  'decision': 'corrected',
  'corrected_value': exactText,
  'reason': null,
  'timestamp': timestamp,
  'version': 2,
};

const candidateJson = {
  'candidate_id': candidate,
  'source_document_id': document,
  'source_page_number': 1,
  'field_type': 'generic_text',
  'raw_value': exactText,
  'verification_status': 'corrected',
  'version': 2,
};

http.Response jsonResponse(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

DocumentsApi api(
  http.Client client, {
  Duration timeout = const Duration(seconds: 30),
}) {
  addTearDown(client.close);
  return DocumentsApi(
    config: BackendConfig.parse(
      'http://127.0.0.1:8000',
      allowDevelopmentHttp: true,
    ),
    client: client,
    timeout: timeout,
  );
}

void main() {
  test('accepts the Windows, emulator and adb reverse debug origins', () {
    for (final url in [
      'http://localhost:8000/',
      'http://127.0.0.1:8000',
      'http://10.0.2.2:8000',
      'http://[::1]:8000',
    ]) {
      final config = BackendConfig.parse(url, allowDevelopmentHttp: true);
      expect(config.apiUri(['health']).path, '/api/v1/health');
      expect(config.origin.port, 8000);
    }
    expect(
      BackendConfig.parse('https://backend.example').origin.scheme,
      'https',
    );
    expect(
      () => BackendConfig.parse('http://localhost:8000'),
      throwsFormatException,
    );
  });

  for (final url in [
    '',
    'localhost:8000',
    'http://192.168.0.2:8000',
    'ftp://localhost',
    'https://user:password@example.com',
    'https://@example.com',
    'https://example.com?',
    'https://example.com/#',
    'https://example.com/api',
    'https://example.com:0',
    'https://example.com:65536',
    'https://example.com:',
    'https://example.com:abc',
    'https:///missing',
    'https://example.com/%2f',
  ]) {
    test('rejects invalid backend origin "$url"', () {
      expect(
        () => BackendConfig.parse(url, allowDevelopmentHttp: true),
        throwsFormatException,
      );
    });
  }

  test('streams one multipart file and preserves the JSON filename', () async {
    final readStarted = Completer<void>();
    final release = Completer<void>();
    var opened = false;
    final client = MockClient.streaming((request, body) async {
      expect(request.method, 'POST');
      expect(request.url.path, '$prefix/upload');
      expect(request.followRedirects, isFalse);
      expect(
        request.headers['content-type'],
        startsWith('multipart/form-data; boundary='),
      );
      expect(opened, isFalse);
      final received = body.toBytes();
      await readStarted.future;
      release.complete();
      final encoded = utf8.decode(await received);
      expect(
        RegExp(
          'Content-Disposition:',
          caseSensitive: false,
        ).allMatches(encoded),
        hasLength(1),
      );
      expect(encoded, contains('name="file"'));
      expect(encoded, contains('%PDF-12'));
      return http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(summary))),
        201,
      );
    });
    Stream<List<int>> openRead() async* {
      opened = true;
      yield utf8.encode('%PDF-');
      readStarted.complete();
      await release.future;
      yield utf8.encode('12');
    }

    final result = await api(client)
        .upload(filename: 'résumé.pdf', length: 7, openRead: openRead);
    expect(result.source.originalFilename, 'résumé.pdf');
  });

  test(
    'rejects oversized and empty files before sending or opening a stream',
    () async {
      final service = api(
        MockClient((_) async => throw StateError('Unexpected request')),
      );
      for (final size in [0, DocumentsApi.maxPdfBytes + 1]) {
        await expectLater(
          service.upload(
            filename: 'test.pdf',
            length: size,
            openRead: () => throw StateError('Unexpected read'),
          ),
          throwsA(isA<UploadSizeFailure>()),
        );
      }
    },
  );

  test('reads every GET route, preserving text and optional history', () async {
    final seen = <String>[];
    final service = api(
      MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.followRedirects, isFalse);
        seen.add(request.url.path);
        return switch (request.url.path) {
          '/api/v1/health' => jsonResponse({
            'status': 'ok',
            'service': 'parashara-analyzer',
            'version': '0.1.0',
            'astrology_engine': 'not_implemented',
          }),
          '$prefix/$document' => jsonResponse(summary),
          '$prefix/$document/text' => jsonResponse({
            'document_id': document,
            'status': 'extracted',
            'pages': [
              {'page_number': 1, 'text': exactText},
              {'page_number': 2, 'text': ''},
            ],
          }),
          '$prefix/$document/candidates' => jsonResponse({
            'document_id': document,
            'extraction_status': 'extracted',
            'candidates': [
              {
                ...candidateJson,
                if (request.url.queryParameters['include_history'] == 'true')
                  'history': [recorded],
              },
            ],
          }),
          '$prefix/$document/verified' => jsonResponse({
            'document_id': document,
            'verified': [
              {
                'candidate_id': candidate,
                'source_document_id': document,
                'source_page_number': 1,
                'decision_id': decisionId,
                'version': 2,
                'status': 'corrected',
                'value': exactText,
              },
            ],
          }),
          _ => throw StateError('Unexpected path'),
        };
      }),
    );
    expect((await service.health()).astrologyEngine, 'not_implemented');
    expect(
      (await service.getDocument(document)).source.uploadedAt,
      DateTime.parse(timestamp),
    );
    final pages = (await service.getText(document)).pages;
    expect(pages.map((page) => page.text), [exactText, '']);
    expect(() => pages.clear(), throwsUnsupportedError);
    expect(
      (await service.getCandidates(document)).candidates.single.history,
      isNull,
    );
    final reviewed = (await service.getCandidates(
      document,
      includeHistory: true,
    )).candidates.single;
    expect(reviewed.rawValue, exactText);
    expect(reviewed.history!.single.correctedValue, exactText);
    expect(
      (await service.getVerified(document)).verified.single.value,
      exactText,
    );
    expect(seen, [
      '/api/v1/health',
      '$prefix/$document',
      '$prefix/$document/text',
      '$prefix/$document/candidates',
      '$prefix/$document/candidates',
      '$prefix/$document/verified',
    ]);
  });

  test('serializes an exact verification submission and distinguishes create from replay', () async {
    final bodies = <List<int>>[];
    final service = api(
      MockClient((request) async {
        expect(request.url.path, '$prefix/$document/verify');
        expect(request.method, 'POST');
        expect(request.headers['content-type'], 'application/json');
        bodies.add(request.bodyBytes);
        expect(jsonDecode(utf8.decode(request.bodyBytes)), {
          'candidate_id': candidate,
          'request_id': requestId,
          'expected_version': 1,
          'decision': 'corrected',
          'corrected_value': exactText,
          'reason': '  test  ',
        });
        return jsonResponse(recorded, bodies.length == 1 ? 201 : 200);
      }),
    );
    final command = VerificationSubmission(
      candidateId: candidate,
      requestId: requestId,
      expectedVersion: 1,
      decision: Decision.corrected,
      correctedValue: exactText,
      reason: '  test  ',
    );
    final first = await service.verify(document, command);
    final second = await service.verify(document, command);
    expect(first.created, isTrue);
    expect(second.created, isFalse);
    expect(second.decision.decisionId, first.decision.decisionId);
    expect(bodies[0], bodies[1]);
  });

  for (final status in [400, 404, 409, 413, 415, 422, 500]) {
    test('retains HTTP $status and its structured error', () async {
      final service = api(
        MockClient(
          (_) async => jsonResponse({
            'code': 'test_code',
            'message': 'Synthetic error',
            'details': {'current_version': 2},
          }, status),
        ),
      );
      await expectLater(
        service.health(),
        throwsA(
          isA<ApiHttpFailure>()
              .having((error) => error.statusCode, 'status', status)
              .having((error) => error.error?.code, 'error code', 'test_code')
              .having(
                (error) => error.error?.details?['current_version'],
                'version',
                2,
              ),
        ),
      );
    });
  }

  test(
    'never follows an unexpected redirect or accepts a server-provided origin',
    () async {
      var count = 0;
      final service = api(
        MockClient((request) async {
          count++;
          expect(request.followRedirects, isFalse);
          return http.Response(
            '',
            307,
            headers: {'location': 'https://other.example'},
          );
        }),
      );
      await expectLater(
        service.health(),
        throwsA(
          isA<ApiHttpFailure>().having(
            (error) => error.statusCode,
            'status',
            307,
          ),
        ),
      );
      expect(
        () => service.getText('https://other.example'),
        throwsArgumentError,
      );
      expect(count, 1);
    },
  );

  for (final body in ['not JSON', '[]', '{"status":123}', '{"status":"ok"}']) {
    test(
      'maps an invalid successful response to a safe response failure',
      () async {
        final service = api(MockClient((_) async => http.Response(body, 200)));
        await expectLater(service.health(), throwsA(isA<ApiResponseFailure>()));
      },
    );
  }

  test('retains the HTTP status when a proxy sends a non-JSON error', () async {
    final service = api(MockClient((_) async => http.Response('<html>', 500)));
    await expectLater(
      service.health(),
      throwsA(
        isA<ApiHttpFailure>()
            .having((error) => error.statusCode, 'status', 500)
            .having((error) => error.error, 'structured error', isNull),
      ),
    );
  });

  test('times out while reading a response and signals an abort', () async {
    final responseBody = StreamController<List<int>>();
    final aborted = Completer<void>();
    final service = api(
      MockClient.streaming((request, _) async {
        unawaited(
          (request as http.Abortable).abortTrigger!.then((_) {
            aborted.complete();
            unawaited(responseBody.close());
          }),
        );
        return http.StreamedResponse(responseBody.stream, 200);
      }),
      timeout: const Duration(milliseconds: 30),
    );
    await expectLater(
      service.health(),
      throwsA(
        isA<ApiTransportFailure>().having(
          (error) => error.kind,
          'kind',
          TransportFailureKind.timeout,
        ),
      ),
    );
    await aborted.future;
  });

  test('maps a network failure without including transport details', () async {
    final service = api(
      MockClient((_) async => throw const SocketException('PRIVATE')),
    );
    await expectLater(
      service.health(),
      throwsA(
        isA<ApiTransportFailure>()
            .having(
              (error) => error.kind,
              'kind',
              TransportFailureKind.connection,
            )
            .having(
              (error) => error.toString(),
              'safe message',
              isNot(contains('PRIVATE')),
            ),
      ),
    );
  });
}
