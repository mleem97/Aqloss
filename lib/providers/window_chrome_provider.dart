import 'dart:io';

import 'package:aqloss/providers/settings_provider.dart' show WindowChrome;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';

const _channel = MethodChannel('xyz.nokarin.aqloss/window_chrome');

// Linux tiled/maximized: no CSD inset
final windowFlushProvider = StateProvider<bool>((ref) => false);

/// The window frame the running window was created with. Changing the setting
/// only takes effect after a restart, so the UI keeps using this value.
final appliedWindowChromeProvider = StateProvider<WindowChrome>(
  (ref) => WindowChrome.custom,
);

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

/// The frame the GTK window was actually created with. The runner reads its
/// saved flag before Flutter starts, so this can differ from the preference
/// for one session (for example right after a mode change).
Future<WindowChrome?> actualWindowChrome() async {
  if (!Platform.isLinux) return null;
  try {
    final decorated = await _channel.invokeMethod<bool>('getDecorated');
    if (decorated != null) {
      return decorated ? WindowChrome.native : WindowChrome.custom;
    }
  } catch (_) {}
  return null;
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


