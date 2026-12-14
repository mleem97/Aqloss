import 'dart:convert';
import 'dart:io';

import 'package:aqloss/mediaserver/media_server_models.dart';
import 'package:aqloss/mediaserver/media_server_source.dart';
import 'package:aqloss/mediaserver/subsonic_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late MediaServerInstance instance;
  final requests = <Uri>[];
  String? authStatus;

  setUp(() async {
    requests.clear();
    authStatus = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request.uri);
      final response = request.response;
      response.headers.contentType = ContentType.json;
      final path = request.uri.path;
      final Map<String, dynamic> payload;
      if (path.endsWith('getAlbumList2.view')) {
        payload = {
          'status': 'ok',
          'albumList2': {
            'album': [
              {
                'id': 'al1',
                'name': 'Album Eins',
                'artist': 'Künstler',
                'songCount': 12,
                'coverArt': 'cov1',
              },
            ],
          },
        };
      } else if (path.endsWith('getAlbum.view')) {
        payload = {
          'status': 'ok',
          'album': {
            'id': 'al1',
            'name': 'Album Eins',
            'artist': 'Künstler',
            'song': [
              {
                'id': 'song1',
                'title': 'Titel Eins',
                'artist': 'Künstler',
                'album': 'Album Eins',
                'albumId': 'al1',
                'duration': 180,
                'track': 1,
                'suffix': 'flac',
                'size': 123456,
                'channelCount': 2,
                'coverArt': 'cov1',
              },
            ],
          },
        };
      } else {
        payload = {
          'status': authStatus ?? 'ok',
          if (authStatus != 'ok')
            'error': {'code': 40, 'message': 'Wrong username or password'},
        };
      }
      response.write(jsonEncode({'subsonic-response': payload}));
      await response.close();
    });
    instance = MediaServerInstance(
      id: 'test',
      kind: MediaServerKind.subsonic,
      name: 'Local',
      url: 'http://127.0.0.1:${server.port}',
      username: 'marvin',
      secret: 'token123',
      salt: 'salt1',
    );
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('albums are parsed and carry auth parameters', () async {
    final albums = await SubsonicSource(instance).albums();
    expect(albums, hasLength(1));
    expect(albums.first.name, 'Album Eins');
    expect(albums.first.trackCount, 12);
    expect(albums.first.coverUrl, contains('getCoverArt.view'));
    expect(albums.first.coverUrl, contains('id=cov1'));
    final uri = requests.first;
    expect(uri.queryParameters['u'], 'marvin');
    expect(uri.queryParameters['t'], 'token123');
    expect(uri.queryParameters['s'], 'salt1');
    expect(uri.queryParameters['c'], 'Aqloss');
    expect(uri.queryParameters['f'], 'json');
  });

  test('album tracks get a playable stream url', () async {
    final source = SubsonicSource(instance);
    final albums = await source.albums();
    final tracks = await source.albumTracks(albums.first);
    expect(tracks, hasLength(1));
    final track = tracks.first;
    expect(track.title, 'Titel Eins');
    expect(track.durationSecs, 180);
    expect(track.format, 'flac');
    expect(track.streamUrl, contains('stream.view'));
    expect(track.streamUrl, contains('id=song1'));
    final streamed = Uri.parse(track.streamUrl);
    expect(streamed.queryParameters['u'], 'marvin');
  });

  test('ping reports reachability and auth errors', () async {
    expect(await SubsonicSource(instance).ping(), isTrue);
    authStatus = 'failed';
    expect(
      () => SubsonicSource(instance).ping(),
      throwsA(isA<MediaServerUnauthorized>()),
    );
  });
}
