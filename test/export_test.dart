import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wizard_client/services/api_client.dart';
import 'package:wizard_client/services/api_exceptions.dart';

void main() {
  test('the export is read as the text the server sent, Arabic included',
      () async {
    http.Request? seen;
    final api = ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((req) async {
          seen = req;
          return http.Response.bytes(
              utf8.encode('{"orders":[{"name":"مخبوزات"}]}'), 200);
        }));
    final text = await api.exportMyData('t');
    expect(seen!.url.path, '/api/profile/export');
    expect(seen!.headers['Authorization'], 'Bearer t');
    expect(text, contains('مخبوزات'));
  });

  test('an ended session is reported as unauthorized', () async {
    final api = ApiClient(
        baseUrl: 'http://x',
        httpClient: MockClient((_) async => http.Response('', 401)));
    expect(() => api.exportMyData('t'), throwsA(isA<UnauthorizedException>()));
  });
}
