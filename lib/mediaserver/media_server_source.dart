import 'package:aqloss/mediaserver/media_server_models.dart';

class MediaServerException implements Exception {
  final String message;
  const MediaServerException(this.message);
  @override
  String toString() => message;
}

class MediaServerUnauthorized extends MediaServerException {
  const MediaServerUnauthorized() : super('Authentication failed');
}

/// One protocol adapter for a media server instance.
abstract class MediaServerSource {
  MediaServerInstance get instance;

  /// Cheap reachability + auth check.
  Future<bool> ping();

  Future<List<RemoteAlbum>> albums({int limit = 1000});

  Future<List<RemoteTrack>> albumTracks(RemoteAlbum album);
}
