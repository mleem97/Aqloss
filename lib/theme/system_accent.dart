import 'dart:io';

import 'package:flutter/material.dart';

/// Reads the accent colour of the current desktop, on every platform where
/// the OS exposes one. Returns null when the platform has no accent or it
/// cannot be read.
Future<Color?> readSystemAccent() async {
  try {
    if (Platform.isLinux) return await _linuxAccent();
    if (Platform.isWindows) return await _windowsAccent();
    if (Platform.isMacOS) return await _macosAccent();
  } catch (_) {}
  return null;
}

// --- Pure parsers (unit tested) -------------------------------------------

/// KDE keeps the accent in kdeglobals, either as `AccentColor` or as the
/// selection colour of the active colour scheme.
Color? parseKdeAccent(String contents) {
  final values = <String, String>{};
  String section = '';
  for (final raw in contents.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1);
      continue;
    }
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    values['$section/${line.substring(0, eq)}'] = line.substring(eq + 1);
  }
  return _parseRgb(values['General/AccentColor']) ??
      _parseRgb(values['Colors:Selection/BackgroundNormal']);
}

Color? _parseRgb(String? value) {
  if (value == null) return null;
  final parts = [for (final p in value.split(',')) int.tryParse(p.trim())];
  if (parts.length < 3 || parts.take(3).any((p) => p == null)) return null;
  return Color.fromARGB(
    255,
    parts[0]!.clamp(0, 255),
    parts[1]!.clamp(0, 255),
    parts[2]!.clamp(0, 255),
  );
}

const gnomeAccentColors = <String, Color>{
  'blue': Color(0xFF3584E4),
  'teal': Color(0xFF2190A4),
  'green': Color(0xFF3A944A),
  'yellow': Color(0xFFC88800),
  'orange': Color(0xFFED5B00),
  'red': Color(0xFFE62D42),
  'pink': Color(0xFFD56199),
  'purple': Color(0xFF9141AC),
  'slate': Color(0xFF6F8396),
};

Color? parseGnomeAccent(String value) {
  final name = value.replaceAll("'", '').trim().toLowerCase();
  return gnomeAccentColors[name];
}

/// Windows stores the accent as a DWORD in ABGR order.
Color? parseWindowsAccent(int value) {
  final packed = value & 0xFFFFFFFF;
  return Color.fromARGB(
    255,
    packed & 0xFF,
    (packed >> 8) & 0xFF,
    (packed >> 16) & 0xFF,
  );
}

/// macOS stores AppleHighlightColor as "R G B Name" floats.
Color? parseAppleHighlight(String value) {
  final parts = value.trim().split(RegExp(r'\s+'));
  if (parts.length < 3) return null;
  final channels = [
    for (final p in parts.take(3)) (double.tryParse(p) ?? -1) * 255,
  ];
  if (channels.any((c) => c < 0)) return null;
  return Color.fromARGB(
    255,
    channels[0].round().clamp(0, 255),
    channels[1].round().clamp(0, 255),
    channels[2].round().clamp(0, 255),
  );
}

// --- Platform readers -----------------------------------------------------

Future<Color?> _linuxAccent() async {
  final desktop = (Platform.environment['XDG_CURRENT_DESKTOP'] ?? '')
      .toLowerCase();
  final home = Platform.environment['HOME'] ?? '';
  final kdeglobals = File('$home/.config/kdeglobals');

  Future<Color?> kde() async => kdeglobals.existsSync()
      ? parseKdeAccent(await kdeglobals.readAsString())
      : null;

  Future<Color?> gnome() async {
    final result = await Process.run('gsettings', [
      'get',
      'org.gnome.desktop.interface',
      'accent-color',
    ]).timeout(const Duration(seconds: 2));
    if (result.exitCode != 0) return null;
    return parseGnomeAccent('${result.stdout}');
  }

  if (desktop.contains('kde')) return await kde() ?? await gnome();
  if (desktop.contains('gnome')) return await gnome() ?? await kde();
  return await gnome() ?? await kde();
}

Future<Color?> _windowsAccent() async {
  final result = await Process.run('reg', [
    'query',
    r'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent',
    '/v',
    'AccentColorMenu',
  ]).timeout(const Duration(seconds: 2));
  if (result.exitCode != 0) return null;
  final match = RegExp(r'0x([0-9a-fA-F]+)').firstMatch('${result.stdout}');
  if (match == null) return null;
  return parseWindowsAccent(int.parse(match.group(1)!, radix: 16));
}

Future<Color?> _macosAccent() async {
  final result = await Process.run('defaults', [
    'read',
    '-g',
    'AppleHighlightColor',
  ]).timeout(const Duration(seconds: 2));
  if (result.exitCode != 0) return null;
  return parseAppleHighlight('${result.stdout}');
}
