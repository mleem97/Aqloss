import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aqloss/models/audio_format.dart';
import 'package:aqloss/models/track.dart';
import 'package:aqloss/plugins/plugin_api.dart';
import 'package:aqloss/plugins/plugin_registry.dart';
import 'package:aqloss/services/ios_folder_access.dart';
import 'package:aqloss/src/rust/api.dart' as backend;
import 'package:aqloss/util/library_filter.dart';
import 'package:aqloss/util/library_sort.dart';
import 'package:aqloss/util/logger.dart';
import 'package:aqloss/util/missing_files.dart';
import 'package:aqloss/util/track_info_mapper.dart';

export 'package:aqloss/util/library_filter.dart'
    show BitDepthFilter, LibraryFilter;
export 'package:aqloss/util/library_sort.dart' show SortField, SortOrder;

enum LibraryStatus { idle, scanning, done, error }

class LibraryState {
  final List<Track> tracks;
  final List<Track> _cachedFiltered;
  final LibraryStatus status;
  final String? errorMessage;
  final List<String> folders;
  final String query;
  final SortField sortField;
  final SortOrder sortOrder;
  final LibraryFilter filter;
  final String? formatFilter;
  final BitDepthFilter bitDepthFilter;
  final int missingRemoved;
  final int scanDone;
  final int scanTotal;

  const LibraryState({
    this.tracks = const [],
    List<Track> cachedFiltered = const [],
    this.status = LibraryStatus.idle,
    this.errorMessage,
    this.folders = const [],
    this.query = '',
    this.sortField = SortField.artist,
    this.sortOrder = SortOrder.ascending,
    this.filter = LibraryFilter.all,
    this.formatFilter,
    this.bitDepthFilter = BitDepthFilter.any,
    this.missingRemoved = 0,
    this.scanDone = 0,
    this.scanTotal = 0,
  }) : _cachedFiltered = cachedFiltered;

  List<Track> get filteredTracks => _cachedFiltered;

  LibraryState copyWith({
    List<Track>? tracks,
    List<Track>? cachedFiltered,
    LibraryStatus? status,
    String? errorMessage,
    List<String>? folders,
    String? query,
    SortField? sortField,
    SortOrder? sortOrder,
    LibraryFilter? filter,
    String? formatFilter,
    bool clearFormatFilter = false,
    BitDepthFilter? bitDepthFilter,
    int? missingRemoved,
    int? scanDone,
    int? scanTotal,
  }) => LibraryState(
    tracks: tracks ?? this.tracks,
    cachedFiltered: cachedFiltered ?? _cachedFiltered,
    status: status ?? this.status,
    errorMessage: errorMessage ?? this.errorMessage,
    folders: folders ?? this.folders,
    query: query ?? this.query,
    sortField: sortField ?? this.sortField,
    sortOrder: sortOrder ?? this.sortOrder,
    filter: filter ?? this.filter,
    formatFilter: clearFormatFilter
        ? null
        : (formatFilter ?? this.formatFilter),
    bitDepthFilter: bitDepthFilter ?? this.bitDepthFilter,
    missingRemoved: missingRemoved ?? this.missingRemoved,
    scanDone: scanDone ?? this.scanDone,
    scanTotal: scanTotal ?? this.scanTotal,
  );

  List<Track> get losslessTracks => tracks
      .where((t) => AudioFormat.fromExtension(t.format).isLossless)
      .toList();

  List<String> get allAlbums =>
      tracks
          .map((t) => t.album ?? '')
          .where((a) => a.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  List<String> get allArtists =>
      tracks.map((t) => t.displayArtist).toSet().toList()..sort();

  int get totalTracks => tracks.length;

  Duration get totalDuration =>
      tracks.fold(Duration.zero, (sum, t) => sum + t.duration);
}

// Filter
List<Track> _computeFiltered(_FilterParams p) {
  var result = p.tracks.where((t) {
    return trackMatchesLibraryFilters(
      track: t,
      quality: p.filter,
      format: p.formatFilter,
      bitDepth: p.bitDepthFilter,
    );
  }).toList();

  if (p.query.isNotEmpty) {
    final q = p.query.toLowerCase();
    result = result.where((t) {
      return (t.title?.toLowerCase().contains(q) ?? false) ||
          (t.artist?.toLowerCase().contains(q) ?? false) ||
          (t.album?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  result.sort((a, b) => compareLibraryTracks(a, b, p.sortField, p.sortOrder));

  return result;
}

class _FilterParams {
  final List<Track> tracks;
  final LibraryFilter filter;
  final String? formatFilter;
  final BitDepthFilter bitDepthFilter;
  final String query;
  final SortField sortField;
  final SortOrder sortOrder;
  const _FilterParams(
    this.tracks,
    this.filter,
    this.formatFilter,
    this.bitDepthFilter,
    this.query,
    this.sortField,
    this.sortOrder,
  );
}

// Mtime snapshot
Map<String, int> _collectDirMtimes(List<String> roots) {
  final snapshot = <String, int>{};
  for (final root in roots) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    try {
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is Directory) {
          try {
            final ms = entity.statSync().modified.millisecondsSinceEpoch;
            snapshot[entity.path] = ms;
          } catch (_) {}
        }
      }
      // Root itself
      final ms = dir.statSync().modified.millisecondsSinceEpoch;
      snapshot[root] = ms;
    } catch (_) {}
  }
  return snapshot;
}

// Persistence helpers
const _kFoldersKey = 'aqloss_music_folders';
const _kCacheFile = 'aqloss_library_cache.v2.json';
const _kMtimeFile = 'aqloss_library_mtimes.json';
const _kStatsFile = 'aqloss_library_stats.json';
const _kMetaConcurrency = 8;

Future<File> _appFile(String name) async {
  final dir = await getApplicationSupportDirectory();
  return File('${dir.path}/$name');
}

List<Track> _decodeTracks(String raw) {
  final list = jsonDecode(raw) as List<dynamic>;
  return list
      .map((e) {
        try {
          return Track.fromJson(e as Map<String, dynamic>);
        } catch (_) {
          return null;
        }
      })
      .whereType<Track>()
      .toList();
}

Future<List<Track>> _loadCache() async {
  try {
    final file = await _appFile(_kCacheFile);
    if (!await file.exists()) return [];
    // Parsing 40k+ tracks on the UI isolate froze the first frames.
    return await compute(_decodeTracks, await file.readAsString());
  } catch (_) {
    return [];
  }
}

// Encode cooperatively so a big library does not block the frame loop.
Future<String> _encodeTracksCooperative(List<Track> tracks) async {
  final buffer = StringBuffer('[');
  for (var i = 0; i < tracks.length; i++) {
    if (i > 0) buffer.write(',');
    buffer.write(jsonEncode(tracks[i].toJson()));
    if (i % 1000 == 999) {
      await Future<void>.delayed(Duration.zero);
    }
  }
  buffer.write(']');
  return buffer.toString();
}

Future<void> _writeCache(List<Track> tracks) async {
  try {
    final file = await _appFile(_kCacheFile);
    await file.writeAsString(await _encodeTracksCooperative(tracks));
  } catch (_) {}
}

Future<Map<String, int>> _loadMtimeSnapshot() async {
  try {
    final file = await _appFile(_kMtimeFile);
    if (!await file.exists()) return {};
    final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    return raw.map((k, v) => MapEntry(k, (v as num).toInt()));
  } catch (_) {
    return {};
  }
}

Future<void> _writeMtimeSnapshot(Map<String, int> snapshot) async {
  try {
    final file = await _appFile(_kMtimeFile);
    await file.writeAsString(jsonEncode(snapshot));
  } catch (_) {}
}

Future<Map<String, List<int>>> _loadFileStats() async {
  try {
    final file = await _appFile(_kStatsFile);
    if (!await file.exists()) return {};
    final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    return {
      for (final e in raw.entries)
        if (e.value is List)
          e.key: [
            for (final v in e.value as List)
              if (v is num) v.toInt(),
          ],
    };
  } catch (_) {
    return {};
  }
}

Future<void> _writeFileStats(Map<String, List<int>> stats) async {
  try {
    final file = await _appFile(_kStatsFile);
    await file.writeAsString(jsonEncode(stats));
  } catch (_) {}
}

Future<void> _deletePersistedState() async {
  for (final name in [_kCacheFile, _kMtimeFile, _kStatsFile]) {
    try {
      final file = await _appFile(name);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

// Notifier
class LibraryNotifier extends StateNotifier<LibraryState> {
  LibraryNotifier() : super(const LibraryState()) {
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_kFoldersKey) ?? [];
    final saved = await IosFolderAccess.ensureMusicFolder(raw);
    if (!listEquals(raw, saved)) await _saveFolders(saved);
    await IosFolderAccess.startAll(saved);
    if (saved.isEmpty) {
      if (mounted) {
        state = state.copyWith(folders: saved, status: LibraryStatus.done);
      }
      return;
    }

    final cached = await _loadCache();
    final changed = await _foldersChanged(saved);

    var tracks = cached;
    var missingRemoved = 0;
    if (cached.isNotEmpty && !changed) {
      final kept = (await compute(existingPathsOnDisk, [
        for (final t in cached) t.path,
      ])).toSet();
      if (kept.length != cached.length) {
        tracks = [
          for (final t in cached)
            if (kept.contains(t.path)) t,
        ];
        missingRemoved = cached.length - tracks.length;
        await _writeCache(tracks);
      }
    }

    if (cached.isNotEmpty) {
      final filtered = await _rebuildFiltered(tracks, state);
      if (mounted) {
        state = state.copyWith(
          folders: saved,
          tracks: tracks,
          cachedFiltered: filtered,
          status: LibraryStatus.done,
          missingRemoved: missingRemoved,
        );
      }
    } else if (mounted) {
      state = state.copyWith(folders: saved, status: LibraryStatus.scanning);
    }

    if (!changed && cached.isNotEmpty) return;

    _scanAll(saved, background: cached.isNotEmpty);
  }

  Future<bool> _foldersChanged(List<String> folders) async {
    final stored = await _loadMtimeSnapshot();
    if (stored.isEmpty) return true;
    final current = await compute(_collectDirMtimes, folders);
    if (current.length != stored.length) return true;
    for (final entry in current.entries) {
      if (stored[entry.key] != entry.value) return true;
    }
    return false;
  }

  Future<void> _saveFolders(List<String> folders) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kFoldersKey, folders);
  }

  Future<void> addFolder(String folderPath) => addFolders([folderPath]);

  Future<void> addFolders(List<String> paths) async {
    final updated = [...state.folders];
    for (final path in paths) {
      if (!updated.contains(path)) updated.add(path);
    }
    if (updated.length == state.folders.length) return;
    state = state.copyWith(folders: updated, status: LibraryStatus.scanning);
    await _saveFolders(updated);
    await IosFolderAccess.startAll(paths);
    await _scanAll(updated);
  }

  Future<void> removeFolder(String folderPath) async {
    if (await IosFolderAccess.isDocumentsFolder(folderPath)) return;
    await IosFolderAccess.stop(folderPath);
    final updated = state.folders.where((f) => f != folderPath).toList();
    state = state.copyWith(folders: updated, status: LibraryStatus.scanning);
    await _saveFolders(updated);
    if (updated.isEmpty) {
      await _deletePersistedState();
      state = state.copyWith(
        tracks: [],
        cachedFiltered: [],
        status: LibraryStatus.idle,
      );
      return;
    }
    await _scanAll(updated);
  }

  Future<void> rescanAll() async {
    if (state.folders.isEmpty) return;
    state = state.copyWith(status: LibraryStatus.scanning);
    await _scanAll(state.folders);
  }

  Future<void> _scanAll(List<String> folders, {bool background = false}) async {
    if (mounted) state = state.copyWith(scanDone: 0, scanTotal: 0);
    await PluginRegistry.instance.dispatchLibraryScan(
      const LibraryScanEvent(phase: LibraryScanPhase.started),
    );
    try {
      final results = await Future.wait(
        folders.map((f) async {
          try {
            return await backend.scanDirectory(path: f);
          } catch (e) {
            Logger.errorFrontend('Library scan failed for $f: $e');
            return <String>[];
          }
        }),
      );
      final seen = <String>{};
      final allPaths = results
          .expand((paths) => paths)
          .where((p) => seen.add(p))
          .toList();

      // Reuse metadata for files whose size and mtime did not change, so a
      // rescan after adding a few files stays fast.
      final stats = await _loadFileStats();
      final cachedByPath = {for (final t in state.tracks) t.path: t};
      var lastReported = 0;
      final (tracks, newStats) = await _readTracks(
        allPaths,
        cached: cachedByPath,
        stats: stats,
        onProgress: (done, total) {
          // Rebuilding the UI for every 8 files is what made big scans
          // unusable; a few updates per thousand files is plenty.
          if (!mounted || (done != total && done - lastReported < 500)) return;
          lastReported = done;
          state = state.copyWith(scanDone: done, scanTotal: total);
        },
      );

      final snapshot = await compute(_collectDirMtimes, folders);
      await Future.wait([
        _writeCache(tracks),
        _writeMtimeSnapshot(snapshot),
        _writeFileStats(newStats),
      ]);

      final filtered = await _rebuildFiltered(tracks, state);
      if (mounted) {
        state = state.copyWith(
          tracks: tracks,
          cachedFiltered: filtered,
          status: LibraryStatus.done,
          scanDone: 0,
          scanTotal: 0,
        );
      }
      await PluginRegistry.instance.dispatchLibraryScan(
        LibraryScanEvent(
          phase: LibraryScanPhase.complete,
          count: tracks.length,
        ),
      );
    } catch (e) {
      if (mounted && !background) {
        state = state.copyWith(
          status: LibraryStatus.error,
          errorMessage: e.toString(),
        );
      }
    }
  }

  Future<void> replaceTrack(Track track) async {
    final tracks = [
      for (final t in state.tracks) t.path == track.path ? track : t,
    ];
    state = state.copyWith(tracks: tracks);
    await _applyFilter();
    await _writeCache(tracks);
  }

  Future<void> _applyFilter() async {
    final filtered = await _rebuildFiltered(state.tracks, state);
    if (mounted) state = state.copyWith(cachedFiltered: filtered);
  }

  static Future<List<Track>> _rebuildFiltered(
    List<Track> tracks,
    LibraryState s,
  ) {
    return compute(
      _computeFiltered,
      _FilterParams(
        tracks,
        s.filter,
        s.formatFilter,
        s.bitDepthFilter,
        s.query,
        s.sortField,
        s.sortOrder,
      ),
    );
  }

  Timer? _queryDebounce;

  void setQuery(String query) {
    if (state.query == query) return;
    state = state.copyWith(query: query);
    // Filtering copies the whole library to an isolate; don't do that for
    // every keystroke on a 40k+ track library.
    _queryDebounce?.cancel();
    _queryDebounce = Timer(const Duration(milliseconds: 180), _applyFilter);
  }

  void setSortField(SortField f) {
    state = state.copyWith(sortField: f);
    _applyFilter();
  }

  void setSortOrder(SortOrder o) {
    state = state.copyWith(sortOrder: o);
    _applyFilter();
  }

  void toggleSortOrder() {
    state = state.copyWith(
      sortOrder: state.sortOrder == SortOrder.ascending
          ? SortOrder.descending
          : SortOrder.ascending,
    );
    _applyFilter();
  }

  void setFilter(LibraryFilter f) {
    state = state.copyWith(filter: f);
    _applyFilter();
  }

  void setFormatFilter(String format) {
    final next = state.formatFilter == format ? null : format;
    state = state.copyWith(formatFilter: next, clearFormatFilter: next == null);
    _applyFilter();
  }

  void setBitDepthFilter(BitDepthFilter f) {
    final next = state.bitDepthFilter == f ? BitDepthFilter.any : f;
    state = state.copyWith(bitDepthFilter: next);
    _applyFilter();
  }

  void clearAll() {
    _saveFolders([]);
    _deletePersistedState();
    state = const LibraryState();
  }

  Future<void> restoreFolders(List<String> folders) async {
    final updated = [
      for (final f in folders)
        if (f.trim().isNotEmpty) f.trim(),
    ];
    await _saveFolders(updated);
    if (updated.isEmpty) {
      await _deletePersistedState();
      if (mounted) state = const LibraryState();
      return;
    }
    if (mounted) {
      state = state.copyWith(
        folders: updated,
        status: LibraryStatus.scanning,
        missingRemoved: 0,
      );
    }
    await _scanAll(updated);
  }
}

Map<String, List<int>> _statFiles(List<String> paths) {
  final out = <String, List<int>>{};
  for (final path in paths) {
    try {
      final st = File(path).statSync();
      out[path] = [st.modified.millisecondsSinceEpoch, st.size];
    } catch (_) {}
  }
  return out;
}

Future<(List<Track>, Map<String, List<int>>)> _readTracks(
  List<String> paths, {
  Map<String, Track> cached = const {},
  Map<String, List<int>> stats = const {},
  void Function(int done, int total)? onProgress,
}) async {
  final tracks = <Track>[];
  final newStats = <String, List<int>>{};
  // One isolate batch instead of 40k+ async stat round trips on the UI
  // isolate, which alone made a large scan several seconds slower.
  final signatures = paths.isEmpty
      ? <String, List<int>>{}
      : await compute(_statFiles, paths);
  for (var i = 0; i < paths.length; i += _kMetaConcurrency) {
    final end = i + _kMetaConcurrency > paths.length
        ? paths.length
        : i + _kMetaConcurrency;
    final chunk = await Future.wait(
      paths.sublist(i, end).map((path) async {
        try {
          final sig = signatures[path];
          if (sig != null) newStats[path] = sig;
          final old = stats[path];
          final hit = cached[path];
          if (hit != null &&
              old != null &&
              sig != null &&
              old.length == 2 &&
              old[0] == sig[0] &&
              old[1] == sig[1]) {
            return hit;
          }
          return trackFromInfo(await backend.readMetadata(path: path));
        } catch (_) {
          return null;
        }
      }),
    );
    tracks.addAll(chunk.whereType<Track>());
    onProgress?.call(end, paths.length);
  }
  return (tracks, newStats);
}

final libraryProvider = StateNotifierProvider<LibraryNotifier, LibraryState>(
  (ref) => LibraryNotifier(),
);

/// Path to track lookup, rebuilt only when the library tracks change.
final libraryTrackByPathProvider = Provider<Map<String, Track>>((ref) {
  final tracks = ref.watch(libraryProvider.select((s) => s.tracks));
  return {for (final t in tracks) t.path: t};
});

/// Aggregates over the whole library, computed once per track list change
/// instead of on every widget rebuild.
class LibrarySummary {
  final int totalTracks;
  final Duration totalDuration;
  final int losslessCount;
  final List<String> formats;
  final bool hasCdDepth;
  final bool hasHiDepth;

  const LibrarySummary({
    this.totalTracks = 0,
    this.totalDuration = Duration.zero,
    this.losslessCount = 0,
    this.formats = const [],
    this.hasCdDepth = false,
    this.hasHiDepth = false,
  });
}

LibrarySummary _summarizeLibrary(List<Track> tracks) {
  var duration = Duration.zero;
  var lossless = 0;
  final formats = <String>{};
  var cd = false;
  var hi = false;
  for (final t in tracks) {
    duration += t.duration;
    if (AudioFormat.fromExtension(t.format).isLossless) lossless++;
    final f = t.format.trim();
    if (f.isNotEmpty) formats.add(f.toUpperCase());
    final bd = t.bitDepth;
    if (bd == 16) cd = true;
    if (bd != null && bd >= 24) hi = true;
  }
  final sorted = formats.toList()..sort();
  return LibrarySummary(
    totalTracks: tracks.length,
    totalDuration: duration,
    losslessCount: lossless,
    formats: sorted,
    hasCdDepth: cd,
    hasHiDepth: hi,
  );
}

final librarySummaryProvider = Provider<LibrarySummary>((ref) {
  final tracks = ref.watch(libraryProvider.select((s) => s.tracks));
  return _summarizeLibrary(tracks);
});
