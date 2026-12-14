import 'dart:typed_data';

import 'package:aqloss/src/rust/api.dart' as backend;

/// Small in-memory LRU for album art.
///
/// Every card used to hit the Rust backend (disk read + decode) whenever it
/// was rebuilt or scrolled back into view, which made a 40k track library
/// unusable. Returning the same [Uint8List] instance also lets Flutter's
/// image cache reuse the decoded image.
class AlbumArtCache {
  AlbumArtCache._();
  static final AlbumArtCache instance = AlbumArtCache._();

  static const _maxThumbs = 256;
  static const _maxFull = 24;

  final _thumbs = <String, Uint8List?>{};
  final _thumbsLru = <String>[];
  final _thumbsInflight = <String, Future<Uint8List?>>{};

  final _full = <String, Uint8List?>{};
  final _fullLru = <String>[];
  final _fullInflight = <String, Future<Uint8List?>>{};

  Future<Uint8List?> thumbnail(String path) => _load(
    path,
    cache: _thumbs,
    lru: _thumbsLru,
    inflight: _thumbsInflight,
    max: _maxThumbs,
    fetch: () => backend.readAlbumArtThumbnail(path: path),
  );

  Future<Uint8List?> full(String path) => _load(
    path,
    cache: _full,
    lru: _fullLru,
    inflight: _fullInflight,
    max: _maxFull,
    fetch: () => backend.readAlbumArt(path: path),
  );

  Future<Uint8List?> _load(
    String key, {
    required Map<String, Uint8List?> cache,
    required List<String> lru,
    required Map<String, Future<Uint8List?>> inflight,
    required int max,
    required Future<Uint8List?> Function() fetch,
  }) {
    if (cache.containsKey(key)) {
      lru
        ..remove(key)
        ..add(key);
      return Future.value(cache[key]);
    }
    final pending = inflight[key];
    if (pending != null) return pending;

    void store(Uint8List? value) {
      cache[key] = value;
      lru.add(key);
      while (lru.length > max) {
        cache.remove(lru.removeAt(0));
      }
    }

    final future = fetch()
        .then((value) {
          store(value);
          return value;
        })
        .catchError((_) {
          store(null);
          return null;
        })
        .whenComplete(() => inflight.remove(key));
    inflight[key] = future;
    return future;
  }
}
