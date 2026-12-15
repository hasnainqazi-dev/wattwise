import 'dart:convert';

import 'package:http/http.dart' as http;

/// An error message the user can read.
class ApiException implements Exception {
  ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// All calls to the Python backend (Layer3/app.py) go through this class.
class Api {
  Api(String url) : base = url.trim().replaceAll(RegExp(r'/+$'), '');

  final String base;

  Future<dynamic> get(String path) => _send(() => http.get(Uri.parse('$base$path')));

  Future<dynamic> post(String path, Object body) => _send(
    () => http.post(Uri.parse('$base$path'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body)),
  );

  Future<dynamic> delete(String path) => _send(() => http.delete(Uri.parse('$base$path')));

  Future<dynamic> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(const Duration(seconds: 15));
    } catch (_) {
      throw ApiException('Cannot reach the server at $base. Start it with: python Layer3/app.py');
    }
    Object? body;
    try {
      body = jsonDecode(response.body);
    } on FormatException {
      body = null; // not JSON, for example an HTML error page
    }
    if (response.statusCode >= 400) {
      throw ApiException(body is Map && body['error'] != null ? '${body['error']}' : 'Server error ${response.statusCode}');
    }
    return body;
  }
}
