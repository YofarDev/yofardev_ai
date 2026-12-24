import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/services/agent/google_search_service.dart';

class MockHttpClient extends Mock implements Client {}

class FakeUri extends Fake implements Uri {}

void main() {
  late MockHttpClient mockClient;
  late GoogleSearchService service;

  setUpAll(() {
    registerFallbackValue(FakeUri());
  });

  setUp(() {
    mockClient = MockHttpClient();
    service = GoogleSearchService(client: mockClient);
  });

  group('GoogleSearchService.searchGoogle', () {
    const String validApiKey = 'test-api-key';
    const String validEngineId = 'test-engine-id';
    const String query = 'test query';

    test('throws without an API key or an engine ID', () async {
      await expectLater(
        service.searchGoogle(query, '', validEngineId),
        throwsException,
      );
      await expectLater(
        service.searchGoogle(query, validApiKey, ''),
        throwsException,
      );
      verifyNever(() => mockClient.get(any()));
    });

    test('sends the query whole, whatever it contains', () async {
      when(
        () => mockClient.get(any()),
      ).thenAnswer((_) async => Response('{}', 200));

      await service.searchGoogle('C# & Dart: a+b?', validApiKey, validEngineId);

      final Uri uri =
          verify(() => mockClient.get(captureAny())).captured.single as Uri;
      expect(uri.queryParameters, <String, String>{
        'q': 'C# & Dart: a+b?',
        'key': validApiKey,
        'cx': validEngineId,
      });
    });

    test('should return parsed results on success', () async {
      final Map<String, dynamic> responseBody = <String, dynamic>{
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'snippet': 'A snippet',
            'title': 'A title',
            'link': 'https://example.com',
          },
          <String, dynamic>{
            'snippet': 'Another snippet',
            'title': 'Another title',
            'link': 'https://example2.com',
          },
        ],
      };

      when(
        () => mockClient.get(any()),
      ).thenAnswer((_) async => Response(jsonEncode(responseBody), 200));

      final List<Map<String, dynamic>> result = await service.searchGoogle(
        query,
        validApiKey,
        validEngineId,
      );

      expect(result.length, 2);
      expect(result[0]['title'], 'A title');
      expect(result[0]['snippet'], 'A snippet');
      expect(result[0]['url'], 'https://example.com');
      expect(result[1]['title'], 'Another title');
    });

    test('throws on HTTP error', () async {
      when(
        () => mockClient.get(any()),
      ).thenAnswer((_) async => Response('Server Error', 500));

      await expectLater(
        service.searchGoogle(query, validApiKey, validEngineId),
        throwsException,
      );
    });

    test('should return empty list when items field is missing', () async {
      when(
        () => mockClient.get(any()),
      ).thenAnswer((_) async => Response(jsonEncode(<String, dynamic>{}), 200));

      final List<Map<String, dynamic>> result = await service.searchGoogle(
        query,
        validApiKey,
        validEngineId,
      );

      expect(result, isEmpty);
    });

    test('should handle missing snippet/title/link gracefully', () async {
      final Map<String, dynamic> responseBody = <String, dynamic>{
        'items': <Map<String, dynamic>>[
          <String, dynamic>{}, // Missing all fields
        ],
      };

      when(
        () => mockClient.get(any()),
      ).thenAnswer((_) async => Response(jsonEncode(responseBody), 200));

      final List<Map<String, dynamic>> result = await service.searchGoogle(
        query,
        validApiKey,
        validEngineId,
      );

      expect(result.length, 1);
      expect(result[0]['title'], '');
      expect(result[0]['snippet'], '');
      expect(result[0]['url'], '');
    });
  });
}
