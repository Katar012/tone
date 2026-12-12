import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tone/design_system/theme/tone_theme.dart';

void main() {
  test('keeps the accent restrained and shared across themes', () {
    final dark = toneTheme(Brightness.dark);
    final light = toneTheme(Brightness.light);

    expect(dark.colorScheme.primary, ToneColors.brandYellow);
    expect(light.colorScheme.primary, ToneColors.brandYellow);
    expect(
      dark.extension<ToneColors>()!.secondaryBackground,
      isNot(dark.scaffoldBackgroundColor),
    );
    expect(
      light.extension<ToneColors>()!.secondaryBackground,
      isNot(light.scaffoldBackgroundColor),
    );
  });
}
