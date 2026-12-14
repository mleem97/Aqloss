import 'dart:convert';

import 'package:aqloss/mediaserver/media_server_models.dart';
import 'package:aqloss/mediaserver/media_server_source.dart';
import 'package:http/http.dart' as http;

class JellyfinAuth {
  final String token;
  final String userId;
  const JellyfinAuth(this.token, this.userId);
}

/// Jellyfin adapter, also used for Emby (same item API).
class JellyfinSource implements MediaServerSource {
  JellyfinSource(this.instance);

  @override
  final MediaServerInstance instance;

  String get _base => instance.url.replaceAll(RegExp(r'/+$'), '');

  static String _authHeader(String deviceId) =>
      'MediaBrowser Client="Aqloss", Device="Desktop", '
      'DeviceId="$deviceId", Version="1.0"';

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    // Jellyfin 12+ rejects X-Emby-Authorization with HTTP 400.
    'Authorization': _authHeader(instance.id),
    if ((instance.secret ?? '').isNotEmpty) 'X-Emby-Token': instance.secret!,
  };

  static Future<JellyfinAuth> authenticate({
    required String url,
    required String username,
    required String password,
    required String deviceId,
  }) async {
    final base = url.replaceAll(RegExp(r'/+$'), '');
    final response = await http
        .post(
          Uri.parse('$base/Users/AuthenticateByName'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': _authHeader(deviceId),
          },
          body: jsonEncode({'Username': username, 'Pw': password}),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const MediaServerUnauthorized();
    }
    if (response.statusCode >= 400) {
      throw MediaServerException('HTTP ${response.statusCode}');
    }
    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final token = json['AccessToken'] as String?;
    final userId = (json['User'] as Map?)?['Id'] as String?;
    if (token == null || userId == null) throw const MediaServerUnauthorized();
    return JellyfinAuth(token, userId);
  }

  /// API key login: the key is the token, the user comes from /Users/Me.
  static Future<JellyfinAuth> authenticateWithKey({
    required String url,
    required String apiKey,
    required String deviceId,
  }) async {
    final base = url.replaceAll(RegExp(r'/+$'), '');
    final response = await http
        .get(
          Uri.parse('$base/Users/Me'),
          headers: {
            'Authorization': _authHeader(deviceId),
            'X-Emby-Token': apiKey,
          },
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const MediaServerUnauthorized();
    }
    if (response.statusCode >= 400) {
      throw MediaServerException('HTTP ${response.statusCode}');
    }
    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final userId = json['Id'] as String?;
    if (userId == null) throw const MediaServerUnauthorized();
    return JellyfinAuth(apiKey, userId);
  }

  Future<Map<String, dynamic>> _get(
    String path, [
    Map<String, String> params = const {},
  ]) async {
    final uri = Uri.parse('$_base$path').replace(queryParameters: params);
    final response = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const MediaServerUnauthorized();
    }
    if (response.statusCode >= 400) {
      throw MediaServerException('HTTP ${response.statusCode}');
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  @override
  Future<bool> ping() async {
    try {
      await _get('/System/Info');
      return true;
    } on MediaServerUnauthorized {
      rethrow;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<RemoteAlbum>> albums({int limit = 1000}) async {
    final json = await _get('/Items', {
      'IncludeItemTypes': 'MusicAlbum',
      'Recursive': 'true',
      'SortBy': 'SortName',
      'Limit': '$limit',
      'Fields': 'ChildCount',
      if ((instance.userId ?? '').isNotEmpty) 'userId': instance.userId!,
    });
    final items = (json['Items'] as List?) ?? const [];
    return [
      for (final item in items.whereType<Map>())
        RemoteAlbum(
          id: '${item['Id']}',
          name: '${item['Name'] ?? ''}',
          artist:
              '${item['AlbumArtist'] ?? (item['Artists'] as List?)?.firstOrNull ?? ''}',
          trackCount: (item['ChildCount'] as num?)?.toInt() ?? 0,
          coverUrl: _imageUrl('${item['Id']}'),
        ),
    ];
  }

  @override
  Future<List<RemoteTrack>> albumTracks(RemoteAlbum album) async {
    final json = await _get('/Items', {
      'ParentId': album.id,
      'IncludeItemTypes': 'Audio',
      'Recursive': 'true',
      'SortBy': 'ParentIndexNumber,IndexNumber,SortName',
      if ((instance.userId ?? '').isNotEmpty) 'userId': instance.userId!,
    });
    final items = (json['Items'] as List?) ?? const [];
    return [for (final item in items.whereType<Map>()) _track(item, album)];
  }

  RemoteTrack _track(Map item, RemoteAlbum album) {
    final id = '${item['Id']}';
    final ticks = (item['RunTimeTicks'] as num?)?.toDouble() ?? 0;
    final media = (item['MediaSources'] as List?)?.whereType<Map>().firstOrNull;
    final artists = (item['Artists'] as List?)?.whereType<String>().toList();
    return RemoteTrack(
      id: id,
      title: '${item['Name'] ?? ''}',
      artist: artists?.join(', ') ?? album.artist,
      album: '${item['Album'] ?? album.name}',
      albumId: '${item['AlbumId'] ?? album.id}',
      trackNumber: (item['IndexNumber'] as num?)?.toInt() ?? 0,
      durationSecs: ticks / 10000000,
      sampleRate: 0,
      channels: 2,
      format: '${media?['Container'] ?? ''}',
      fileSizeBytes: (media?['Size'] as num?)?.toInt() ?? 0,
      streamUrl: _streamUrl(id),
      coverUrl: _imageUrl('${item['AlbumId'] ?? album.id}'),
    );
  }

  String _streamUrl(String itemId) {
    final key = instance.secret ?? '';
    return '$_base/Audio/$itemId/stream?static=true&api_key=$key';
  }

  String? _imageUrl(String itemId) {
    final key = instance.secret ?? '';
    if (itemId.isEmpty) return null;
    return '$_base/Items/$itemId/Images/Primary?maxHeight=300&api_key=$key';
  }
}
