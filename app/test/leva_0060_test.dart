import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poteplay/settings.dart';
import 'package:poteplay/system_colors.dart';

void main() {
  test('cor do sistema gera variante escura e clara com contraste', () {
    const lightSystemBg = Color(0xFFF3E8EE); // sistema claro (print dele)
    final dark = SystemColors.variantFor(lightSystemBg, Brightness.dark);
    final light = SystemColors.variantFor(lightSystemBg, Brightness.light);
    expect(dark.computeLuminance(), lessThan(0.05));
    expect(light.computeLuminance(), greaterThan(0.75));
    // Matiz preservada (rosa continua rosa, não vira cinza/preto puro).
    final hueDiff =
        (HSLColor.fromColor(dark).hue - HSLColor.fromColor(lightSystemBg).hue)
            .abs();
    expect(hueDiff, lessThan(2));
  });

  test('tema escuro com Sistema claro mantém texto legível', () {
    SystemColors.instance.seed.value = const Color(0xFFF2A7C3);
    SystemColors.instance.background.value = const Color(0xFFF3E8EE);
    addTearDown(() {
      SystemColors.instance.seed.value = null;
      SystemColors.instance.background.value = null;
    });
    final settings = AppSettings()..paletteId = 'sistema';
    final theme = settings.theme(Brightness.dark);
    expect(theme.scaffoldBackgroundColor.computeLuminance(), lessThan(0.05));
    expect(theme.colorScheme.onSurface.computeLuminance(), greaterThan(0.5));
    final lightTheme = settings.theme(Brightness.light);
    expect(
      lightTheme.scaffoldBackgroundColor.computeLuminance(),
      greaterThan(0.75),
    );
    expect(lightTheme.colorScheme.onSurface.computeLuminance(), lessThan(0.1));
  });
}
