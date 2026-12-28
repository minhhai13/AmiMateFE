import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/feel/feel.dart';
import 'core/feel/feel_settings.dart';
import 'core/theme/theme_mode_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_fontLicenses);

  final container = ProviderContainer();
  var themeMode = ThemeMode.system;
  FeelSettings feel = (sound: true, haptics: true);
  try {
    themeMode = await container
        .read(themeModeStorageProvider)
        .read()
        .timeout(const Duration(seconds: 1));
    feel = await container
        .read(feelSettingsStorageProvider)
        .read()
        .timeout(const Duration(seconds: 1));
  } on Exception {
    // Không đọc được lựa chọn cũ thì dùng mặc định, không được chặn việc mở app.
  }
  container.dispose();
  Feel.output = DeviceFeelOutput();

  runApp(
    ProviderScope(
      overrides: [
        initialThemeModeProvider.overrideWithValue(themeMode),
        initialFeelSettingsProvider.overrideWithValue(feel),
      ],
      child: const AmiMateApp(),
    ),
  );
}

Stream<LicenseEntry> _fontLicenses() async* {
  for (final font in const ['SpaceGrotesk', 'SpaceMono']) {
    yield LicenseEntryWithLineBreaks([
      font,
    ], await rootBundle.loadString('assets/fonts/$font-OFL.txt'));
  }
}
