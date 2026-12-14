import 'dart:io';

import 'package:aqloss/services/media_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // No TestWidgetsFlutterBinding here: it mocks HttpClient and the server
  // tests need real loopback requests.
  late Directory dir;
  late File file;
  final server = MediaServer.instance;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('aqloss_media_server');
    file = File('${dir.path}/track.flac');
    await file.writeAsBytes(List.generate(1000, (i) => i % 256));
  });

  tearDown(() async {
    await server.stop();
    await dir.delete(recursive: true);
  });

  Future<HttpClientResponse> get(
    Uri uri, {
    String? range,
    String method = 'GET',
  }) async {
    final client = HttpClient();
    final request = await client.openUrl(method, uri);
    if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
    final response = await request.close();
    return response;
  }

  test('serves the whole file', () async {
    final uri = await server.expose(file.path);
    final local = uri.replace(host: '127.0.0.1');
    final response = await get(local);
    expect(response.statusCode, HttpStatus.ok);
    expect(response.headers.contentType?.mimeType, 'audio/flac');
    final body = await response.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(body.length, 1000);
    expect(body[255], 255);
  });

  test('serves range requests for seeking', () async {
    final uri = await server.expose(file.path);
    final local = uri.replace(host: '127.0.0.1');
    final response = await get(local, range: 'bytes=100-199');
    expect(response.statusCode, HttpStatus.partialContent);
    expect(
      response.headers.value(HttpHeaders.contentRangeHeader),
      'bytes 100-199/1000',
    );
    final body = await response.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(body.length, 100);
    expect(body.first, 100);
  });

  test('answers HEAD without a body', () async {
    final uri = await server.expose(file.path);
    final local = uri.replace(host: '127.0.0.1');
    final response = await get(local, method: 'HEAD');
    expect(response.statusCode, HttpStatus.ok);
    expect(response.headers.contentLength, 1000);
    final body = await response.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(body, isEmpty);
  });

  test('rejects unknown tokens', () async {
    await server.expose(file.path);
    final response = await get(
      Uri.parse('http://127.0.0.1:${server.port}/media/deadbeef'),
    );
    expect(response.statusCode, HttpStatus.notFound);
  });

  test('rejects unsatisfiable ranges', () async {
    final uri = await server.expose(file.path);
    final local = uri.replace(host: '127.0.0.1');
    final response = await get(local, range: 'bytes=5000-');
    expect(response.statusCode, HttpStatus.requestedRangeNotSatisfiable);
  });
}
