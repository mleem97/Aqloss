import 'dart:convert';
import 'dart:math';

import 'package:aqloss/mediaserver/media_server_models.dart';
import 'package:aqloss/mediaserver/media_server_source.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// OpenSubsonic / Subsonic adapter: Navidrome, Airsonic, Gonic, Ampache,
/// Funkwhale, Astiga, Koel, Booksonic, ...
class SubsonicSource implements MediaServerSource {
  SubsonicSource(this.instance);

  @override
  final MediaServerInstance instance;

  static String makeSalt([Random? random]) {
    final rng = random ?? Random.secure();
    return List.generate(12, (_) => rng.nextInt(36).toRadixString(36)).join();
  }

  static String makeToken(String password, String salt) =>
      md5.convert(utf8.encode('$password$salt')).toString();

  String get _base => instance.url.replaceAll(RegExp(r'/+$'), '');

  Uri endpoint(String method, [Map<String, String> params = const {}]) {
    return Uri.parse('$_base/rest/$method').replace(
      queryParameters: {
        'u': instance.username,
        't': instance.secret ?? '',
        's': instance.salt ?? '',
        'v': '1.16.1',
        'c': 'Aqloss',
        'f': 'json',
        ...params,
      },
    );
  }

  Future<Map<String, dynamic>> _get(
    String method, [
    Map<String, String> params = const {},
  ]) async {
    final response = await http
        .get(endpoint(method, params))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const MediaServerUnauthorized();
    }
    if (response.statusCode >= 400) {
      throw MediaServerException('HTTP ${response.statusCode}');
    }
    final body =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final payload =
        body['subsonic-response'] as Map<String, dynamic>? ?? const {};
    if (payload['status'] != 'ok') {
      final error = payload['error'] as Map<String, dynamic>?;
      if (error?['code'] == 40 || error?['code'] == 41) {
        throw const MediaServerUnauthorized();
      }
      throw MediaServerException('${error?['message'] ?? 'Subsonic error'}');
    }
    return payload;
  }

  @override
  Future<bool> ping() async {
    try {
      await _get('ping.view');
      return true;
    } on MediaServerUnauthorized {
      rethrow;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<RemoteAlbum>> albums({int limit = 1000}) async {
    final json = await _get('getAlbumList2.view', {
      'type': 'alphabeticalByName',
      'size': '$limit',
      'offset': '0',
    });
    final list = ((json['albumList2'] as Map?)?['album'] as List?) ?? const [];
    return [
      for (final item in list.whereType<Map>())
        RemoteAlbum(
          id: '${item['id']}',
          name: '${item['name'] ?? ''}',
          artist: '${item['artist'] ?? ''}',
          trackCount: (item['songCount'] as num?)?.toInt() ?? 0,
          coverUrl: item['coverArt'] == null
              ? null
              : endpoint('getCoverArt.view', {
                  'id': '${item['coverArt']}',
                }).toString(),
        ),
    ];
  }

  @override
  Future<List<RemoteTrack>> albumTracks(RemoteAlbum album) async {
    final json = await _get('getAlbum.view', {'id': album.id});
    final songs = ((json['album'] as Map?)?['song'] as List?) ?? const [];
    return [for (final song in songs.whereType<Map>()) _track(song, album)];
  }

  RemoteTrack _track(Map song, RemoteAlbum album) {
    final id = '${song['id']}';
    final cover = song['coverArt'] ?? album.coverUrl;
    final String? coverUrl = cover == null
        ? null
        : cover.startsWith('http')
        ? cover
        : endpoint('getCoverArt.view', {'id': '$cover'}).toString();
    return RemoteTrack(
      id: id,
      title: '${song['title'] ?? ''}',
      artist: '${song['artist'] ?? album.artist}',
      album: '${song['album'] ?? album.name}',
      albumId: '${song['albumId'] ?? album.id}',
      trackNumber: (song['track'] as num?)?.toInt() ?? 0,
      durationSecs: (song['duration'] as num?)?.toDouble() ?? 0,
      sampleRate: 0,
      channels: (song['channelCount'] as num?)?.toInt() ?? 2,
      format: '${song['suffix'] ?? ''}',
      fileSizeBytes: (song['size'] as num?)?.toInt() ?? 0,
      streamUrl: endpoint('stream.view', {'id': id}).toString(),
      coverUrl: coverUrl,
    );
  }
}
