import 'dart:convert';

import 'package:aqloss/mediaserver/media_server_models.dart';
import 'package:aqloss/mediaserver/media_server_source.dart';
import 'package:aqloss/src/rust/api.dart' as backend;

/// Bridges a Lua plugin into the media server UI.
///
/// The plugin implements `source_ping`, `source_albums` and `source_tracks`
/// (see docs/plugin.md) and receives the instance configuration as its JSON
/// argument.
class PluginSource implements MediaServerSource {
  PluginSource(this.instance);

  @override
  final MediaServerInstance instance;

  String get _pluginId => instance.pluginId ?? '';

  Map<String, dynamic> get _config => {
    'url': instance.url,
    'username': instance.username,
    'password': instance.secret ?? '',
    'name': instance.name,
  };

  Future<dynamic> _call(
    String method, [
    Map<String, dynamic> extra = const {},
  ]) async {
    final result = await backend.pluginCall(
      id: _pluginId,
      method: method,
      argsJson: jsonEncode({..._config, ...extra}),
    );
    return jsonDecode(result);
  }

  @override
  Future<bool> ping() async {
    try {
      return await _call('source_ping') == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<RemoteAlbum>> albums({int limit = 1000}) async {
    final result = await _call('source_albums', {'limit': limit});
    return [
      for (final item in (result is List ? result : const []))
        if (item is Map)
          RemoteAlbum(
            id: '${item['id']}',
            name: '${item['name'] ?? ''}',
            artist: '${item['artist'] ?? ''}',
            trackCount: (item['trackCount'] as num?)?.toInt() ?? 0,
            coverUrl: item['coverUrl'] as String?,
          ),
    ];
  }

  @override
  Future<List<RemoteTrack>> albumTracks(RemoteAlbum album) async {
    final result = await _call('source_tracks', {'albumId': album.id});
    return [
      for (final item in (result is List ? result : const []))
        if (item is Map)
          RemoteTrack(
            id: '${item['id']}',
            title: '${item['title'] ?? ''}',
            artist: '${item['artist'] ?? album.artist}',
            album: '${item['album'] ?? album.name}',
            albumId: '${item['albumId'] ?? album.id}',
            trackNumber: (item['trackNumber'] as num?)?.toInt() ?? 0,
            durationSecs: (item['durationSecs'] as num?)?.toDouble() ?? 0,
            sampleRate: (item['sampleRate'] as num?)?.toInt() ?? 0,
            channels: (item['channels'] as num?)?.toInt() ?? 2,
            format: '${item['format'] ?? ''}',
            fileSizeBytes: (item['fileSizeBytes'] as num?)?.toInt() ?? 0,
            streamUrl: '${item['streamUrl']}',
            coverUrl: item['coverUrl'] as String?,
          ),
    ];
  }
}
