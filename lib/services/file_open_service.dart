import 'dart:async';
import 'dart:io' show File;

import 'package:aqloss/l10n/l10n.dart';
import 'package:aqloss/models/track.dart';
import 'package:aqloss/plugins/plugin_io_service.dart';
import 'package:aqloss/providers/player_provider.dart';
import 'package:aqloss/providers/plugin_provider.dart';
import 'package:aqloss/services/playlist_io_service.dart';
import 'package:aqloss/src/rust/api.dart' as backend;
import 'package:aqloss/util/logger.dart';
import 'package:aqloss/util/track_info_mapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef _FileOpenCallback =
    Future<void> Function(String path, BuildContext context);

class FileOpenService {
  FileOpenService._();
  static final FileOpenService instance = FileOpenService._();
  static const _channel = MethodChannel('xyz.nokarin.aqloss/file_open');
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  _FileOpenCallback? onPlaylist;

  final List<String> _pendingAudio = [];
  Timer? _audioTimer;

  void init() {
    _channel.setMethodCallHandler(_handle);
    // The GTK runner queues files until the Dart side can take them.
    _channel.invokeMethod<void>('ready').catchError((_) {});
    Logger.debugFrontend('[file_open] channel ready');
  }

  Future<void> _handle(MethodCall call) async {
    if (call.method != 'openFile') return;
    final path = call.arguments as String?;
    if (path == null || path.isEmpty) return;

    Logger.debugFrontend('[file_open] received: $path');

    final ext = path.split('.').last.toLowerCase();
    switch (ext) {
      case 'aqp':
      case 'aqx':
        final ctx = navigatorKey.currentContext;
        if (ctx == null) {
          Logger.warnPlayerProvider('[file_open] no context - dropping: $path');
          return;
        }
        if (ext == 'aqp') {
          await _handlePlaylist(path, ctx);
        } else {
          await _handlePlugin(path, ctx);
        }
      default:
        // Several files can arrive at once from the file manager or CLI.
        _queueAudio(path);
    }
  }

  void _queueAudio(String path) {
    _pendingAudio.add(path);
    _audioTimer?.cancel();
    _audioTimer = Timer(const Duration(milliseconds: 200), _flushAudio);
  }

  Future<void> _flushAudio() async {
    final paths = List<String>.from(_pendingAudio);
    _pendingAudio.clear();
    if (paths.isEmpty) return;

    final ctx = navigatorKey.currentContext;
    if (ctx == null) {
      Logger.warnPlayerProvider('[file_open] no context - dropping: $paths');
      return;
    }
    final container = ProviderScope.containerOf(ctx, listen: false);

    final tracks = <Track>[];
    for (final path in paths) {
      try {
        tracks.add(trackFromInfo(await backend.readMetadata(path: path)));
      } catch (e) {
        Logger.errorPlayerProvider('[file_open] cannot read $path: $e');
      }
    }

    if (tracks.isEmpty) {
      if (ctx.mounted) _showToast(ctx, tr('file_open.failed'));
      return;
    }

    try {
      await container
          .read(playerProvider.notifier)
          .loadWithQueue(tracks.first, tracks);
    } catch (e) {
      Logger.errorPlayerProvider('[file_open] playback failed: $e');
      if (ctx.mounted) _showToast(ctx, tr('file_open.failed'));
    }
  }

  Future<void> _handlePlaylist(String path, BuildContext context) async {
    final cb = onPlaylist;
    if (cb != null) {
      await cb(path, context);
      return;
    }

    // Fallback
    try {
      final result = await PlaylistIOService.importFromPath(path);
      if (!context.mounted) return;
      if (result.success && result.playlist != null) {
        _showToast(context, 'Playlist "${result.playlist!.name}" imported.');
      } else if (result.error != null) {
        _showToast(context, result.error!);
      }
    } catch (e) {
      Logger.errorPlayerProvider('[file_open] playlist import failed: $e');
    }
  }

  Future<void> _handlePlugin(String path, BuildContext context) async {
    try {
      final bytes = await File(path).readAsBytes();
      final result = await PluginIOService.importFromBytes(bytes);
      if (context.mounted) {
        if (result.success) {
          ProviderScope.containerOf(
            context,
            listen: false,
          ).read(pluginProvider.notifier).refresh();
        }
        if (!result.cancelled) {
          _showToast(context, result.userMessage);
        }
      }
    } catch (e) {
      Logger.errorPlayerProvider('[file_open] plugin import failed: $e');
    }
  }

  void _showToast(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
