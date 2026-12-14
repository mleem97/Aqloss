import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

/// Tiny HTTP server that exposes local files to cast and DLNA targets.
///
/// Renderers fetch media themselves over the network, so the server binds to
/// the LAN address and hands out unguessable per-file tokens. Range requests
/// are supported because every renderer seeks.
class MediaServer {
  MediaServer._();
  static final MediaServer instance = MediaServer._();

  final _files = <String, String>{};
  final _random = math.Random.secure();
  HttpServer? _server;
  String? _localAddress;

  bool get isRunning => _server != null;
  int get port => _server?.port ?? 0;

  /// Makes [path] available and returns the URL a renderer can fetch.
  Future<Uri> expose(String path) async {
    await _ensureRunning();
    final token = List.generate(
      16,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _files[token] = path;
    return Uri.parse('http://$_localAddress:$port/media/$token');
  }

  void withdraw(Uri uri) {
    final segments = uri.pathSegments;
    if (segments.length >= 2) _files.remove(segments[1]);
  }

  Future<void> stop() async {
    _files.clear();
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _ensureRunning() async {
    if (_server != null) return;
    _localAddress = await _findLocalAddress();
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _server = server;
    server.listen(_handle);
  }

  Future<String> _findLocalAddress() async {
    try {
      final socket = await Socket.connect(
        '8.8.8.8',
        53,
        timeout: const Duration(seconds: 1),
      );
      final address = socket.address.address;
      socket.destroy();
      return address;
    } catch (_) {
      try {
        for (final interface in await NetworkInterface.list()) {
          for (final address in interface.addresses) {
            if (address.type == InternetAddressType.IPv4 &&
                !address.isLoopback) {
              return address.address;
            }
          }
        }
      } catch (_) {}
      return '127.0.0.1';
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final segments = request.uri.pathSegments;
      final path = segments.length >= 2 && segments.first == 'media'
          ? _files[segments[1]]
          : null;
      if (path == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final file = File(path);
      if (!await file.exists()) {
        response.statusCode = HttpStatus.notFound;
        return;
      }

      final length = await file.length();
      response.headers.set(HttpHeaders.contentTypeHeader, _contentType(path));
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');

      var start = 0;
      var end = length - 1;
      var partial = false;
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null && range.startsWith('bytes=')) {
        final match = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(range);
        if (match != null) {
          final from = match.group(1)!;
          final to = match.group(2)!;
          if (from.isNotEmpty) {
            start = int.parse(from);
            if (to.isNotEmpty) end = int.parse(to);
          } else if (to.isNotEmpty) {
            start = math.max(0, length - int.parse(to));
          }
          end = math.min(end, length - 1);
          if (start > end || start >= length) {
            response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
            response.headers.set(
              HttpHeaders.contentRangeHeader,
              'bytes */$length',
            );
            return;
          }
          partial = true;
          response.statusCode = HttpStatus.partialContent;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-$end/$length',
          );
        }
      }
      response.headers.contentLength = end - start + 1;
      if (request.method == 'HEAD') return;
      if (partial) {
        await response.addStream(file.openRead(start, end + 1));
      } else {
        await response.addStream(file.openRead());
      }
    } catch (_) {
      response.statusCode = HttpStatus.internalServerError;
    } finally {
      await response.close();
    }
  }

  static String _contentType(String path) {
    final ext = path.split('.').last.toLowerCase();
    return switch (ext) {
      'mp3' => 'audio/mpeg',
      'flac' => 'audio/flac',
      'm4a' || 'mp4' => 'audio/mp4',
      'aac' => 'audio/aac',
      'ogg' || 'opus' => 'audio/ogg',
      'wav' => 'audio/wav',
      'aiff' || 'aif' => 'audio/aiff',
      'wv' => 'audio/x-wavpack',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      _ => 'application/octet-stream',
    };
  }
}
