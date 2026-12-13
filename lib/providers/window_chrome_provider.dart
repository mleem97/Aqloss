import 'dart:io';

import 'package:aqloss/providers/settings_provider.dart' show WindowChrome;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:window_manager/window_manager.dart';

const _channel = MethodChannel('xyz.nokarin.aqloss/window_chrome');

// Linux tiled/maximized: no CSD inset
final windowFlushProvider = StateProvider<bool>((ref) => false);

void bindWindowChromeChannel(void Function(bool flush) onFlush) {
  if (!Platform.isLinux) return;
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'setFlush') {
      onFlush(call.arguments == true);
    }
  });
  _channel
      .invokeMethod<bool>('getFlush')
      .then((value) {
        if (value != null) onFlush(value);
      })
      .catchError((_) {});
}

File? _chromeFlagFile() {
  if (!Platform.isLinux) return null;
  final env = Platform.environment;
  final dataHome = env['XDG_DATA_HOME']?.trim();
  final base = dataHome != null && dataHome.isNotEmpty
      ? dataHome
      : '${env['HOME'] ?? ''}/.local/share';
  if (base.isEmpty) return null;
  return File('$base/xyz.nokarin.aqloss/window_chrome');
}

/// Persists the mode for the GTK runner, which reads it before Flutter starts.
Future<void> writeWindowChromePref(WindowChrome chrome) async {
  final file = _chromeFlagFile();
  if (file == null) return;
  try {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      chrome == WindowChrome.native ? 'native' : 'custom',
    );
  } catch (_) {
    // A read-only data dir just means the next launch starts with the old mode.
  }
}

/// Applies the mode to the live window (Linux only).
Future<void> applyWindowChrome(WindowChrome chrome) async {
  if (!Platform.isLinux) return;
  await writeWindowChromePref(chrome);
  final native = chrome == WindowChrome.native;
  try {
    await _channel.invokeMethod('setDecorated', native);
  } catch (_) {}
  try {
    await windowManager.setTitleBarStyle(
      native ? TitleBarStyle.normal : TitleBarStyle.hidden,
    );
  } catch (_) {}
}
