import 'package:aqloss/models/track.dart';

enum MediaServerKind { subsonic, jellyfin, plugin }

extension MediaServerKindLabel on MediaServerKind {
  String get label => switch (this) {
    MediaServerKind.subsonic => 'OpenSubsonic / Subsonic',
    MediaServerKind.jellyfin => 'Jellyfin / Emby',
    MediaServerKind.plugin => 'Lua-Plugin',
  };
}

class MediaServerInstance {
  final String id;
  final MediaServerKind kind;
  final String name;
  final String url;
  final String username;

  /// Subsonic: auth token. Jellyfin: access token or API key.
  final String? secret;

  /// Subsonic only: salt used to build the token.
  final String? salt;

  /// Jellyfin only.
  final String? userId;

  /// Plugin source only: the Lua plugin id.
  final String? pluginId;

  /// Last known library size, shown while the instance is unreachable.
  final int knownAlbumCount;
  final int knownTrackCount;

  const MediaServerInstance({
    required this.id,
    required this.kind,
    required this.name,
    required this.url,
    required this.username,
    this.secret,
    this.salt,
    this.userId,
    this.pluginId,
    this.knownAlbumCount = 0,
    this.knownTrackCount = 0,
  });

  MediaServerInstance copyWith({
    String? name,
    String? url,
    String? username,
    String? secret,
    String? salt,
    String? userId,
    String? pluginId,
    int? knownAlbumCount,
    int? knownTrackCount,
  }) => MediaServerInstance(
    id: id,
    kind: kind,
    name: name ?? this.name,
    url: url ?? this.url,
    username: username ?? this.username,
    secret: secret ?? this.secret,
    salt: salt ?? this.salt,
    userId: userId ?? this.userId,
    pluginId: pluginId ?? this.pluginId,
    knownAlbumCount: knownAlbumCount ?? this.knownAlbumCount,
    knownTrackCount: knownTrackCount ?? this.knownTrackCount,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    'url': url,
    'username': username,
    'secret': secret,
    'salt': salt,
    'userId': userId,
    'pluginId': pluginId,
    'knownAlbumCount': knownAlbumCount,
    'knownTrackCount': knownTrackCount,
  };

  factory MediaServerInstance.fromJson(Map<String, dynamic> json) =>
      MediaServerInstance(
        id: json['id'] as String,
        kind: MediaServerKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => MediaServerKind.subsonic,
        ),
        name: json['name'] as String? ?? '',
        url: json['url'] as String? ?? '',
        username: json['username'] as String? ?? '',
        secret: json['secret'] as String?,
        salt: json['salt'] as String?,
        userId: json['userId'] as String?,
        pluginId: json['pluginId'] as String?,
        knownAlbumCount: (json['knownAlbumCount'] as num?)?.toInt() ?? 0,
        knownTrackCount: (json['knownTrackCount'] as num?)?.toInt() ?? 0,
      );
}

class RemoteAlbum {
  final String id;
  final String name;
  final String artist;
  final int trackCount;
  final String? coverUrl;

  const RemoteAlbum({
    required this.id,
    required this.name,
    required this.artist,
    this.trackCount = 0,
    this.coverUrl,
  });
}

class RemoteTrack {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String albumId;
  final int trackNumber;
  final double durationSecs;
  final int sampleRate;
  final int channels;
  final String format;
  final int fileSizeBytes;
  final String streamUrl;
  final String? coverUrl;

  const RemoteTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.streamUrl,
    this.trackNumber = 0,
    this.durationSecs = 0,
    this.sampleRate = 0,
    this.channels = 2,
    this.format = '',
    this.fileSizeBytes = 0,
    this.coverUrl,
  });

  Track toTrack() => Track(
    path: streamUrl,
    title: title,
    artist: artist,
    album: album,
    trackNumber: trackNumber > 0 ? trackNumber : null,
    durationSecs: durationSecs,
    sampleRate: sampleRate,
    channels: channels,
    format: format.isEmpty ? 'STREAM' : format.toUpperCase(),
    fileSizeBytes: fileSizeBytes,
  );
}

enum MediaServerHealth { unknown, online, offline, unauthorized }

extension MediaServerHealthX on MediaServerHealth {
  bool get canBrowse => this == MediaServerHealth.online;
}
