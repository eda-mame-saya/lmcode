import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/core/theme/app_theme_presets.dart';
import 'package:lmcode/theme.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('orange 標準配色は従来の light／dark と一致する', () {
    expect(
      AppThemePalettes.build(
        preset: AppThemePreset.orange,
        brightness: Brightness.light,
        highContrast: false,
      ),
      same(AppColors.light),
    );
    expect(
      AppThemePalettes.build(
        preset: AppThemePreset.orange,
        brightness: Brightness.dark,
        highContrast: false,
      ),
      same(AppColors.dark),
    );
  });

  for (final preset in AppThemePreset.values) {
    for (final brightness in Brightness.values) {
      for (final hc in [false, true]) {
        test('${preset.id}/${brightness.name}/hc=$hc の可読性', () {
          final c = AppThemePalettes.build(
            preset: preset,
            brightness: brightness,
            highContrast: hc,
          );
          // 既定オレンジ（標準配色）は従来色を踏襲するため対象外。
          if (hc || preset != AppThemePreset.orange) {
            expect(
              _contrast(c.primary, c.onPrimary),
              greaterThanOrEqualTo(4.5),
            );
          }
          if (hc) {
            expect(
              _contrast(c.pageBackground, c.contentForeground),
              greaterThanOrEqualTo(7),
            );
            expect(
              _contrast(c.primary, c.pageBackground),
              greaterThanOrEqualTo(7),
            );
            expect(
              _contrast(c.diffAddBackground, c.diffAddForeground),
              greaterThanOrEqualTo(7),
            );
            expect(
              _contrast(c.diffRemoveBackground, c.diffRemoveForeground),
              greaterThanOrEqualTo(7),
            );
          }
        });
      }
    }
  }
}
