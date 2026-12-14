import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// The music the operating system already knows about (Android MediaStore).
class SystemMusicLibrary {
  static const _channel = MethodChannel('xyz.nokarin.aqloss/media_library');

  static bool get isSupported => Platform.isAndroid;

  /// Folders containing system music, with their track counts.
  static Future<List<({String path, int tracks})>?> audioDirectories() async {
    if (!isSupported) return const [];
    final status = await Permission.audio.request();
    if (!status.isGranted) return null;
    final raw = await _channel.invokeMethod<List<dynamic>>('audioDirectories');
    return [
      for (final entry in raw ?? const <dynamic>[])
        if (entry is Map)
          (
            path: '${entry['path']}',
            tracks: (entry['tracks'] as num?)?.toInt() ?? 0,
          ),
    ];
  }
}
