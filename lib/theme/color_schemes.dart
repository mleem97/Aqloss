import 'package:aqloss/theme/aqloss_tokens.dart';
import 'package:flutter/material.dart';

/// Named colour scheme, like the schemes terminal emulators ship.
class AqlossScheme {
  final String id;
  final String name;
  final Color accent;
  final Color darkBackground;
  final Color lightBackground;

  const AqlossScheme({
    required this.id,
    required this.name,
    required this.accent,
    required this.darkBackground,
    required this.lightBackground,
  });

  bool get isDefault => id == 'aqloss';

  AqlossTokens tokensFor(Brightness brightness) {
    if (isDefault) {
      return brightness == Brightness.dark
          ? AqlossTokens.dark
          : AqlossTokens.light;
    }
    if (brightness == Brightness.dark) {
      return AqlossTokens.dark.copyWith(
        surface: darkBackground,
        surfaceVariant: Color.lerp(darkBackground, Colors.white, 0.045),
        card: Color.lerp(darkBackground, Colors.white, 0.08),
        border: Colors.white.withValues(alpha: 0.09),
        indicator: accent.withValues(alpha: 0.16),
        primary: accent,
      );
    }
    return AqlossTokens.light.copyWith(
      surface: lightBackground,
      surfaceVariant: Color.lerp(lightBackground, Colors.black, 0.05),
      card: Colors.white,
      border: Colors.black.withValues(alpha: 0.08),
      indicator: accent.withValues(alpha: 0.14),
      primary: _darken(accent),
    );
  }
}

Color _darken(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness((hsl.lightness * 0.72).clamp(0.0, 1.0))
      .withSaturation((hsl.saturation * 0.95).clamp(0.0, 1.0))
      .toColor();
}

const kAqlossSchemes = <AqlossScheme>[
  AqlossScheme(
    id: 'aqloss',
    name: 'Aqloss',
    accent: Color(0xFF8AB4FF),
    darkBackground: Color(0xFF060608),
    lightBackground: Color(0xFFF2F2F4),
  ),
  AqlossScheme(
    id: 'nord',
    name: 'Nord',
    accent: Color(0xFF88C0D0),
    darkBackground: Color(0xFF2E3440),
    lightBackground: Color(0xFFECEFF4),
  ),
  AqlossScheme(
    id: 'dracula',
    name: 'Dracula',
    accent: Color(0xFFBD93F9),
    darkBackground: Color(0xFF282A36),
    lightBackground: Color(0xFFF8F8F2),
  ),
  AqlossScheme(
    id: 'gruvbox',
    name: 'Gruvbox',
    accent: Color(0xFFFABD2F),
    darkBackground: Color(0xFF282828),
    lightBackground: Color(0xFFFBF1C7),
  ),
  AqlossScheme(
    id: 'catppuccin',
    name: 'Catppuccin',
    accent: Color(0xFFCBA6F7),
    darkBackground: Color(0xFF1E1E2E),
    lightBackground: Color(0xFFEFF1F5),
  ),
  AqlossScheme(
    id: 'tokyonight',
    name: 'Tokyo Night',
    accent: Color(0xFF7AA2F7),
    darkBackground: Color(0xFF1A1B26),
    lightBackground: Color(0xFFD5D6DB),
  ),
  AqlossScheme(
    id: 'onedark',
    name: 'One Dark',
    accent: Color(0xFF61AFEF),
    darkBackground: Color(0xFF282C34),
    lightBackground: Color(0xFFF2F3F5),
  ),
  AqlossScheme(
    id: 'solarized',
    name: 'Solarized',
    accent: Color(0xFF268BD2),
    darkBackground: Color(0xFF002B36),
    lightBackground: Color(0xFFFDF6E3),
  ),
  AqlossScheme(
    id: 'monokai',
    name: 'Monokai',
    accent: Color(0xFFF92672),
    darkBackground: Color(0xFF272822),
    lightBackground: Color(0xFFF8F8F2),
  ),
  AqlossScheme(
    id: 'ubuntu',
    name: 'Ubuntu',
    accent: Color(0xFFE95420),
    darkBackground: Color(0xFF2C001E),
    lightBackground: Color(0xFFF7F4F6),
  ),
];

AqlossScheme schemeFor(String id) => kAqlossSchemes.firstWhere(
  (scheme) => scheme.id == id,
  orElse: () => kAqlossSchemes.first,
);
