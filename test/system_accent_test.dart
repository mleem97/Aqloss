import 'package:aqloss/theme/aqloss_tokens.dart';
import 'package:aqloss/theme/color_schemes.dart';
import 'package:aqloss/theme/system_accent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses the KDE accent from kdeglobals', () {
    const kde =
        '[General]\naccentColorFromWallpaper=false\nAccentColor=0,103,192\n'
        '[Colors:Selection]\nBackgroundNormal=1,2,3\n';
    expect(parseKdeAccent(kde), const Color(0xFF0067C0));
  });

  test('falls back to the KDE selection colour', () {
    const kde = '[Colors:Selection]\nBackgroundNormal=10,20,30\n';
    expect(parseKdeAccent(kde), const Color(0xFF0A141E));
  });

  test('parses GNOME accent names', () {
    expect(parseGnomeAccent("'purple'\n"), const Color(0xFF9141AC));
    expect(parseGnomeAccent('none'), isNull);
  });

  test('parses the Windows ABGR accent', () {
    expect(parseWindowsAccent(0xC08040), const Color(0xFF4080C0));
  });

  test('parses the macOS highlight colour', () {
    expect(parseAppleHighlight('0.0 0.5 1.0 Blue'), const Color(0xFF0080FF));
    expect(parseAppleHighlight('nonsense'), isNull);
  });

  test('schemes provide dark and light tokens', () {
    for (final scheme in kAqlossSchemes) {
      final dark = scheme.tokensFor(Brightness.dark);
      final light = scheme.tokensFor(Brightness.light);
      expect(dark.surface, isNot(light.surface));
      expect(dark.primary, isNot(Colors.transparent));
      expect(light.primary, isNot(Colors.transparent));
    }
    expect(kAqlossSchemes.first.tokensFor(Brightness.dark), AqlossTokens.dark);
    expect(
      kAqlossSchemes.first.tokensFor(Brightness.light),
      AqlossTokens.light,
    );
  });

  test('unknown scheme ids fall back to the default', () {
    expect(schemeFor('does-not-exist').id, 'aqloss');
    expect(schemeFor('nord').name, 'Nord');
  });
}
