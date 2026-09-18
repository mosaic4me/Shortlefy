import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shortlefy/core/api_client.dart';

void main() {
  group('ApiClient', () {
    test('GET decodes JSON + sends bearer token', () async {
      Map<String, String>? seen;
      final mock = MockClient((req) async {
        seen = req.headers;
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      final api = ApiClient(baseUrl: 'http://x', client: mock)..token = 'tok123';
      expect(await api.get('/ping'), {'ok': true});
      expect(seen!['Authorization'], 'Bearer tok123');
    });

    test('POST encodes body as JSON', () async {
      String? body;
      final mock = MockClient((req) async {
        body = req.body;
        return http.Response('{}', 200);
      });
      await ApiClient(baseUrl: 'http://x', client: mock).post('/bookings', {'guest_count': 2});
      expect(jsonDecode(body!), {'guest_count': 2});
    });

    test('4xx throws ApiException with status + body', () async {
      final mock = MockClient((_) async => http.Response('dates_unavailable', 400));
      expect(() => ApiClient(baseUrl: 'http://x', client: mock).get('/properties/search'),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 400)));
    });

    test('empty body returns null; non-JSON returns raw text', () async {
      final empty = MockClient((_) async => http.Response('', 200));
      expect(await ApiClient(baseUrl: 'http://x', client: empty).get('/a'), isNull);
      final text = MockClient((_) async => http.Response('BEGIN:VCALENDAR', 200));
      expect(await ApiClient(baseUrl: 'http://x', client: text).get('/b'), 'BEGIN:VCALENDAR');
    });

    test('slow server fails fast with TimeoutException (never hangs forever)', () async {
      final slow = MockClient((_) async {
        await Future.delayed(const Duration(seconds: 5));
        return http.Response('{}', 200);
      });
      final api = ApiClient(baseUrl: 'http://x', client: slow, timeout: const Duration(milliseconds: 50));
      await expectLater(() => api.get('/hang'), throwsA(isA<TimeoutException>()));
    });
  });

  group('formatKobo', () {
    test('kobo integers render as Naira with 2 decimals', () {
      expect(formatKobo(2500000), '₦25000.00');
      expect(formatKobo(0), '₦0.00');
    });
  });
}
