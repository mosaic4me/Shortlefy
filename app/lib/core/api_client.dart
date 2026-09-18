import 'dart:convert';
import 'package:http/http.dart' as http;

// Single API surface for guest + owner + admin. Server is authoritative for
// availability, pricing, wallet (§2.3) — client never caches these for decisions.
class ApiClient {
  final String baseUrl;
  final http.Client _http;
  final Duration timeout;
  String? token;
  ApiClient({String? baseUrl, http.Client? client, this.timeout = const Duration(seconds: 12)})
      : baseUrl = baseUrl ?? const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:3000'),
        _http = client ?? http.Client();

  Map<String, String> get _h => {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'};

  Future<dynamic> get(String path) async {
    final r = await _http.get(Uri.parse('$baseUrl$path'), headers: _h).timeout(timeout);
    return _dec(r);
  }
  Future<dynamic> post(String path, [Map<String, dynamic>? body]) async {
    final r = await _http.post(Uri.parse('$baseUrl$path'), headers: _h, body: body == null ? null : jsonEncode(body)).timeout(timeout);
    return _dec(r);
  }
  Future<dynamic> patch(String path, [Map<String, dynamic>? body]) async {
    final r = await _http.patch(Uri.parse('$baseUrl$path'), headers: _h, body: body == null ? null : jsonEncode(body)).timeout(timeout);
    return _dec(r);
  }
  dynamic _dec(http.Response r) {
    if (r.statusCode >= 400) throw ApiException(r.statusCode, r.body);
    if (r.body.isEmpty) return null;
    try { return jsonDecode(r.body); } catch (_) { return r.body; }
  }
}

class ApiException implements Exception {
  final int status; final String body;
  ApiException(this.status, this.body);
  @override String toString() => 'ApiException($status): $body';
}

String formatKobo(int kobo) => '₦${(kobo / 100).toStringAsFixed(2)}';
