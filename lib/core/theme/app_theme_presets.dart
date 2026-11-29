import 'package:flutter/material.dart';

import '../../theme.dart';

/// 配色の系統（ライト／ダーク／ハイコントラストの各配色の元になる色相）。
enum AppThemePreset {
  orange(id: 'orange', label: 'オレンジ（既定）'),
  blue(id: 'blue', label: 'ブルー'),
  red(id: 'red', label: 'レッド'),
  green(id: 'green', label: 'グリーン'),
  mono(id: 'mono', label: 'モノクロ');

  const AppThemePreset({required this.id, required this.label});

  final String id;
  final String label;

  static AppThemePreset byId(String? id) {
    for (final preset in values) {
      if (preset.id == id) return preset;
    }
    return AppThemePreset.orange;
  }

  /// 設定 UI のプレビュー用代表色。
  Color previewColor({
    required Brightness brightness,
    required bool highContrast,
  }) => AppThemePalettes.build(
    preset: this,
    brightness: brightness,
    highContrast: highContrast,
  ).primary;
}

/// 系統ごとのアクセント色（標準／ハイコントラスト × ライト／ダーク）。
class _Accent {
  const _Accent({
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.page,
  });

  /// プライマリ。
  final Color primary;

  /// プライマリ上の文字。
  final Color onPrimary;

  /// AppBar 等の薄い地。
  final Color secondary;

  /// ページ背景（標準配色のみ使用。ハイコントラストは純白／純黒）。
  final Color page;
}

/// [AppThemePreset]×明暗×ハイコントラストから [AppColors] を組み立てる。
abstract final class AppThemePalettes {
  static AppColors build({
    required AppThemePreset preset,
    required Brightness brightness,
    required bool highContrast,
  }) {
    final dark = brightness == Brightness.dark;
    final base = dark ? AppColors.dark : AppColors.light;
    final accent = _accent(preset, dark: dark, highContrast: highContrast);

    final soft = accent.secondary.withAlpha(dark ? 0x66 : 0x8C);

    if (!highContrast) {
      if (preset == AppThemePreset.orange) return base;
      return base.copyWith(
        primary: accent.primary,
        onPrimary: accent.onPrimary,
        secondary: accent.secondary,
        pageBackground: accent.page,
        panelAccentSoft: soft,
      );
    }
    return dark
        ? _highContrastDark(base, accent, soft)
        : _highContrastLight(base, accent, soft);
  }

  static AppColors _highContrastLight(
    AppColors base,
    _Accent accent,
    Color soft,
  ) {
    const black = Color(0xFF000000);
    const white = Color(0xFFFFFFFF);
    return base.copyWith(
      primary: accent.primary,
      onPrimary: accent.onPrimary,
      secondary: accent.secondary,
      pageBackground: white,
      dialogBarrier: const Color(0xB3000000),
      dialogSurface: white,
      dialogCancel: const Color(0xFF424242),
      destructive: const Color(0xFF9B0000),
      editorBackground: white,
      editorGutterBackground: const Color(0xFFEDEDED),
      editorTabBarBackground: const Color(0xFFE0E0E0),
      minimapBackground: const Color(0xFFEDEDED),
      terminalBackground: black,
      previewBackground: white,
      previewForeground: black,
      codeBlockBackground: const Color(0xFFEBEBEB),
      subtleBorder: black,
      blockquoteBorder: black,
      ruleBorder: black,
      chatUserBubble: white,
      contentForeground: black,
      contentMuted: const Color(0xFF303030),
      contentFaint: const Color(0xFF595959),
      diffAddBackground: const Color(0xFFD7F5DA),
      diffAddForeground: const Color(0xFF003300),
      diffRemoveBackground: const Color(0xFFFFD9D9),
      diffRemoveForeground: const Color(0xFF6B0000),
      statusRunning: const Color(0xFF006400),
      panelAccentSoft: soft,
    );
  }

  static AppColors _highContrastDark(
    AppColors base,
    _Accent accent,
    Color soft,
  ) {
    const black = Color(0xFF000000);
    const white = Color(0xFFFFFFFF);
    return base.copyWith(
      primary: accent.primary,
      onPrimary: accent.onPrimary,
      secondary: accent.secondary,
      pageBackground: black,
      dialogBarrier: const Color(0xB3000000),
      dialogSurface: black,
      dialogCancel: const Color(0xFFBDBDBD),
      destructive: const Color(0xFFFF6B6B),
      editorBackground: black,
      editorGutterBackground: const Color(0xFF0D0D0D),
      editorTabBarBackground: const Color(0xFF1A1A1A),
      minimapBackground: const Color(0xFF0D0D0D),
      terminalBackground: black,
      previewBackground: black,
      previewForeground: white,
      codeBlockBackground: const Color(0xFF1A1A1A),
      subtleBorder: white,
      blockquoteBorder: white,
      ruleBorder: white,
      chatUserBubble: const Color(0xFF1A1A1A),
      contentForeground: white,
      contentMuted: const Color(0xFFE0E0E0),
      contentFaint: const Color(0xFFBDBDBD),
      diffAddBackground: const Color(0xFF002B00),
      diffAddForeground: const Color(0xFF8CFF8C),
      diffRemoveBackground: const Color(0xFF330000),
      diffRemoveForeground: const Color(0xFFFF9C9C),
      statusRunning: const Color(0xFF69F0AE),
      panelAccentSoft: soft,
    );
  }

  static _Accent _accent(
    AppThemePreset preset, {
    required bool dark,
    required bool highContrast,
  }) {
    final table = switch (preset) {
      AppThemePreset.orange => _orange,
      AppThemePreset.blue => _blue,
      AppThemePreset.red => _red,
      AppThemePreset.green => _green,
      AppThemePreset.mono => _mono,
    };
    final index = (highContrast ? 2 : 0) + (dark ? 1 : 0);
    return table[index];
  }

  // 並び: [標準ライト, 標準ダーク, HCライト, HCダーク]
  static const _white = Color(0xFFFFFFFF);
  static const _black = Color(0xFF000000);

  static const _orange = <_Accent>[
    _Accent(
      primary: Color(0xFFE65100),
      onPrimary: _white,
      secondary: Color(0xFFFFF3E0),
      page: Color(0xFFFFFAF7),
    ),
    _Accent(
      primary: Color(0xFFE65100),
      onPrimary: _white,
      secondary: Color(0xFF3A2210),
      page: Color(0xFF121212),
    ),
    _Accent(
      primary: Color(0xFF8C2F00),
      onPrimary: _white,
      secondary: Color(0xFFFFE0CC),
      page: _white,
    ),
    _Accent(
      primary: Color(0xFFFFB74D),
      onPrimary: _black,
      secondary: Color(0xFF4A2300),
      page: _black,
    ),
  ];

  static const _blue = <_Accent>[
    _Accent(
      primary: Color(0xFF1565C0),
      onPrimary: _white,
      secondary: Color(0xFFE3F2FD),
      page: Color(0xFFF7FAFF),
    ),
    _Accent(
      primary: Color(0xFF1976D2),
      onPrimary: _white,
      secondary: Color(0xFF102A43),
      page: Color(0xFF10151B),
    ),
    _Accent(
      primary: Color(0xFF003C8F),
      onPrimary: _white,
      secondary: Color(0xFFD0E3FF),
      page: _white,
    ),
    _Accent(
      primary: Color(0xFF82B1FF),
      onPrimary: _black,
      secondary: Color(0xFF0A2447),
      page: _black,
    ),
  ];

  static const _red = <_Accent>[
    _Accent(
      primary: Color(0xFFC62828),
      onPrimary: _white,
      secondary: Color(0xFFFFEBEE),
      page: Color(0xFFFFF8F8),
    ),
    _Accent(
      primary: Color(0xFFD32F2F),
      onPrimary: _white,
      secondary: Color(0xFF3A1414),
      page: Color(0xFF171111),
    ),
    _Accent(
      primary: Color(0xFF8E0000),
      onPrimary: _white,
      secondary: Color(0xFFFFD6D6),
      page: _white,
    ),
    _Accent(
      primary: Color(0xFFFF8A80),
      onPrimary: _black,
      secondary: Color(0xFF4A0A0A),
      page: _black,
    ),
  ];

  static const _green = <_Accent>[
    _Accent(
      primary: Color(0xFF2E7D32),
      onPrimary: _white,
      secondary: Color(0xFFE8F5E9),
      page: Color(0xFFF7FBF7),
    ),
    _Accent(
      primary: Color(0xFF2E7D32),
      onPrimary: _white,
      secondary: Color(0xFF123018),
      page: Color(0xFF101612),
    ),
    _Accent(
      primary: Color(0xFF1B5E20),
      onPrimary: _white,
      secondary: Color(0xFFD3F0D5),
      page: _white,
    ),
    _Accent(
      primary: Color(0xFF69F0AE),
      onPrimary: _black,
      secondary: Color(0xFF0A3A12),
      page: _black,
    ),
  ];

  static const _mono = <_Accent>[
    _Accent(
      primary: Color(0xFF212121),
      onPrimary: _white,
      secondary: Color(0xFFEEEEEE),
      page: Color(0xFFFAFAFA),
    ),
    _Accent(
      primary: Color(0xFFE0E0E0),
      onPrimary: Color(0xFF121212),
      secondary: Color(0xFF2A2A2A),
      page: Color(0xFF121212),
    ),
    _Accent(
      primary: _black,
      onPrimary: _white,
      secondary: Color(0xFFE0E0E0),
      page: _white,
    ),
    _Accent(
      primary: _white,
      onPrimary: _black,
      secondary: Color(0xFF262626),
      page: _black,
    ),
  ];
}
