import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars; screens pad for them.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // The fonts' licence (SIL OFL) goes with the app.
  LicenseRegistry.addLicense(() async* {
    for (final font in ['SpaceGrotesk', 'Inter']) {
      yield LicenseEntryWithLineBreaks([
        font,
      ], await rootBundle.loadString('assets/fonts/$font-OFL.txt'));
    }
  });
  runApp(const ProviderScope(child: ExsyApp()));
}
