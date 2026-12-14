import 'dart:async';
import 'dart:convert';

import 'package:aqloss/mediaserver/jellyfin_source.dart';
import 'package:aqloss/mediaserver/media_server_models.dart';
import 'package:aqloss/mediaserver/media_server_source.dart';
import 'package:aqloss/mediaserver/plugin_source.dart';
import 'package:aqloss/mediaserver/subsonic_source.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kInstancesKey = 'aqloss_mediaserver_instances';

MediaServerSource sourceFor(MediaServerInstance instance) =>
    switch (instance.kind) {
      MediaServerKind.subsonic => SubsonicSource(instance),
      MediaServerKind.jellyfin => JellyfinSource(instance),
      MediaServerKind.plugin => PluginSource(instance),
    };

class MediaServerState {
  final List<MediaServerInstance> instances;
  final Map<String, MediaServerHealth> health;
  final String? selectedId;
  final List<RemoteAlbum> albums;
  final RemoteAlbum? album;
  final List<RemoteTrack> tracks;
  final bool loading;
  final String? error;

  const MediaServerState({
    this.instances = const [],
    this.health = const {},
    this.selectedId,
    this.albums = const [],
    this.album,
    this.tracks = const [],
    this.loading = false,
    this.error,
  });

  MediaServerState copyWith({
    List<MediaServerInstance>? instances,
    Map<String, MediaServerHealth>? health,
    String? selectedId,
    List<RemoteAlbum>? albums,
    RemoteAlbum? album,
    List<RemoteTrack>? tracks,
    bool? loading,
    String? error,
    bool clearAlbum = false,
    bool clearError = false,
    bool clearSelected = false,
  }) => MediaServerState(
    instances: instances ?? this.instances,
    health: health ?? this.health,
    selectedId: clearSelected ? null : (selectedId ?? this.selectedId),
    albums: albums ?? this.albums,
    album: clearAlbum ? null : (album ?? this.album),
    tracks: tracks ?? this.tracks,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
  );

  MediaServerInstance? get selected {
    for (final instance in instances) {
      if (instance.id == selectedId) return instance;
    }
    return null;
  }

  MediaServerHealth healthOf(String id) =>
      health[id] ?? MediaServerHealth.unknown;

  bool get selectedOnline =>
      selected != null && healthOf(selected!.id) == MediaServerHealth.online;

  /// Media that belongs to the selected instance but cannot be reached.
  int get unavailableCount {
    final instance = selected;
    if (instance == null || selectedOnline) return 0;
    return instance.knownTrackCount;
  }
}

class MediaServerNotifier extends StateNotifier<MediaServerState> {
  MediaServerNotifier() : super(const MediaServerState()) {
    _init();
  }

  Timer? _healthTimer;

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kInstancesKey);
    final instances = <MediaServerInstance>[];
    if (raw != null) {
      try {
        for (final item in jsonDecode(raw) as List) {
          if (item is Map<String, dynamic>) {
            instances.add(MediaServerInstance.fromJson(item));
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    state = state.copyWith(
      instances: instances,
      selectedId: instances.isNotEmpty ? instances.first.id : null,
    );
    _healthTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => refreshHealth(),
    );
    await refreshHealth();
  }

  @override
  void dispose() {
    _healthTimer?.cancel();
    super.dispose();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kInstancesKey,
      jsonEncode([for (final i in state.instances) i.toJson()]),
    );
  }

  void _replace(MediaServerInstance instance) {
    state = state.copyWith(
      instances: [
        for (final i in state.instances) i.id == instance.id ? instance : i,
      ],
    );
  }

  Future<bool> addInstance({
    required MediaServerKind kind,
    required String name,
    required String url,
    required String username,
    required String password,
    String? pluginId,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    final id = 'ms_${DateTime.now().microsecondsSinceEpoch}';
    try {
      late final MediaServerInstance instance;
      if (kind == MediaServerKind.plugin) {
        instance = MediaServerInstance(
          id: id,
          kind: kind,
          name: name,
          url: url,
          username: username,
          secret: password,
          pluginId: pluginId,
        );
      } else if (kind == MediaServerKind.subsonic) {
        final salt = SubsonicSource.makeSalt();
        instance = MediaServerInstance(
          id: id,
          kind: kind,
          name: name,
          url: url,
          username: username,
          secret: SubsonicSource.makeToken(password, salt),
          salt: salt,
        );
      } else {
        final auth = username.trim().isEmpty
            ? await JellyfinSource.authenticateWithKey(
                url: url,
                apiKey: password,
                deviceId: id,
              )
            : await JellyfinSource.authenticate(
                url: url,
                username: username,
                password: password,
                deviceId: id,
              );
        instance = MediaServerInstance(
          id: id,
          kind: kind,
          name: name,
          url: url,
          username: username,
          secret: auth.token,
          userId: auth.userId,
        );
      }
      final healthy = await sourceFor(instance).ping();
      if (!healthy) throw const MediaServerException('Server not reachable');
      state = state.copyWith(
        instances: [...state.instances, instance],
        selectedId: instance.id,
        health: {...state.health, instance.id: MediaServerHealth.online},
        loading: false,
      );
      await _persist();
      await loadAlbums();
      return true;
    } on MediaServerUnauthorized {
      state = state.copyWith(loading: false, error: 'Anmeldung fehlgeschlagen');
      return false;
    } on MediaServerException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(loading: false, error: '$e');
      return false;
    }
  }

  Future<void> removeInstance(String id) async {
    state = state.copyWith(
      instances: [
        for (final i in state.instances)
          if (i.id != id) i,
      ],
      selectedId: state.selectedId == id ? null : state.selectedId,
      albums: state.selectedId == id ? const [] : state.albums,
      clearAlbum: state.selectedId == id,
      clearSelected: state.selectedId == id,
    );
    await _persist();
  }

  Future<void> selectInstance(String id) async {
    state = state.copyWith(
      selectedId: id,
      albums: const [],
      clearAlbum: true,
      tracks: const [],
    );
    if (state.healthOf(id) == MediaServerHealth.online) await loadAlbums();
  }

  Future<void> refreshHealth() async {
    final health = <String, MediaServerHealth>{...state.health};
    var changed = false;
    for (final instance in state.instances) {
      final before = health[instance.id];
      try {
        final ok = await sourceFor(instance).ping();
        health[instance.id] = ok
            ? MediaServerHealth.online
            : MediaServerHealth.offline;
      } on MediaServerUnauthorized {
        health[instance.id] = MediaServerHealth.unauthorized;
      } catch (_) {
        health[instance.id] = MediaServerHealth.offline;
      }
      if (before != health[instance.id]) changed = true;
    }
    if (!mounted) return;
    state = state.copyWith(health: health);
    final selected = state.selected;
    if (selected == null) return;
    final online = health[selected.id] == MediaServerHealth.online;
    if (!online && changed) {
      // Hide unreachable media, keep the instance visible.
      state = state.copyWith(
        albums: const [],
        tracks: const [],
        clearAlbum: true,
      );
    } else if (online && state.albums.isEmpty) {
      await loadAlbums();
    }
  }

  Future<void> loadAlbums() async {
    final instance = state.selected;
    if (instance == null) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final albums = await sourceFor(instance).albums();
      final trackCount = albums.fold<int>(0, (sum, a) => sum + a.trackCount);
      _replace(
        instance.copyWith(
          knownAlbumCount: albums.length,
          knownTrackCount: trackCount,
        ),
      );
      await _persist();
      if (!mounted) return;
      state = state.copyWith(albums: albums, loading: false);
    } on MediaServerUnauthorized {
      state = state.copyWith(
        loading: false,
        health: {...state.health, instance.id: MediaServerHealth.unauthorized},
      );
    } catch (e) {
      state = state.copyWith(
        loading: false,
        error: '$e',
        health: {...state.health, instance.id: MediaServerHealth.offline},
      );
    }
  }

  Future<void> openAlbum(RemoteAlbum album) async {
    final instance = state.selected;
    if (instance == null) return;
    state = state.copyWith(loading: true, album: album, clearError: true);
    try {
      final tracks = await sourceFor(instance).albumTracks(album);
      if (!mounted) return;
      state = state.copyWith(tracks: tracks, loading: false);
    } catch (e) {
      state = state.copyWith(loading: false, error: '$e');
    }
  }

  void closeAlbum() {
    state = state.copyWith(tracks: const [], clearAlbum: true);
  }
}

final mediaServerProvider =
    StateNotifierProvider<MediaServerNotifier, MediaServerState>(
      (ref) => MediaServerNotifier(),
    );
